package objstore

// Signing on Cloud Run: IAM signBlob as the runtime service account, against stand-ins for the metadata server and the IAM
// Credentials API.

import (
	"context"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"net/url"
	"strings"
	"sync/atomic"
	"testing"
	"time"

	"cloud.google.com/go/storage"
	"google.golang.org/api/option"
)

const runtimeAccount = "runtime@demo-dzeroth.iam.gserviceaccount.com"

// newCloudRunStore is a Store as New builds it on Cloud Run, whose signBlob calls reach iam. lookups counts the requests
// for the service account's email.
func newCloudRunStore(t *testing.T, iam http.HandlerFunc) (s *Store, lookups *atomic.Int32) {
	t.Helper()
	t.Setenv("STORAGE_EMULATOR_HOST", "")
	t.Setenv("K_SERVICE", "api")
	lookups = new(atomic.Int32)
	meta := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path != "/computeMetadata/v1/instance/service-accounts/default/email" {
			http.NotFound(w, r)
			return
		}
		lookups.Add(1)
		w.Header().Set("Metadata-Flavor", "Google")
		_, _ = w.Write([]byte(runtimeAccount))
	}))
	t.Cleanup(meta.Close)
	t.Setenv("GCE_METADATA_HOST", strings.TrimPrefix(meta.URL, "http://"))
	srv := httptest.NewServer(iam)
	t.Cleanup(srv.Close)

	s, err := New("demo-dzeroth-media")
	if err != nil {
		t.Fatal(err)
	}
	if s.client, err = storage.NewClient(context.Background(), option.WithoutAuthentication()); err != nil {
		t.Fatal(err)
	}
	s.runtime.opts = []option.ClientOption{option.WithEndpoint(srv.URL), option.WithoutAuthentication()}
	return s, lookups
}

func answerSignature(w http.ResponseWriter, sig string) {
	w.Header().Set("Content-Type", "application/json")
	_ = json.NewEncoder(w).Encode(map[string]string{"signedBlob": base64.StdEncoding.EncodeToString([]byte(sig))})
}

func TestSignOnCloudRun_SignsAsTheRuntimeAccount(t *testing.T) {
	var signed atomic.Int32
	s, lookups := newCloudRunStore(t, func(w http.ResponseWriter, r *http.Request) {
		signed.Add(1)
		if r.URL.Path != "/v1/projects/-/serviceAccounts/"+runtimeAccount+":signBlob" {
			t.Errorf("signBlob path = %s", r.URL.Path)
		}
		answerSignature(w, "a signature")
	})
	for range 2 {
		raw, err := s.SignedMediaURL(context.Background(), "m/1234567890123456789.jpg", time.Hour)
		if err != nil {
			t.Fatal(err)
		}
		u, err := url.Parse(raw)
		if err != nil {
			t.Fatal(err)
		}
		if u.Host != "storage.googleapis.com" || u.Path != "/demo-dzeroth-media/m/1234567890123456789.jpg" {
			t.Errorf("URL = %s", raw)
		}
		q := u.Query()
		if !strings.HasPrefix(q.Get("X-Goog-Credential"), runtimeAccount+"/") {
			t.Errorf("credential = %q, want the runtime account", q.Get("X-Goog-Credential"))
		}
		if q.Get("X-Goog-Signature") != hex.EncodeToString([]byte("a signature")) {
			t.Errorf("signature = %q, want the one IAM answered", q.Get("X-Goog-Signature"))
		}
	}
	if signed.Load() != 2 || lookups.Load() != 1 {
		t.Errorf("%d signatures and %d email lookups, want 2 and 1", signed.Load(), lookups.Load())
	}
}

// An IAM call ends when its caller gives up. The storage SDK's own signer kept it, and a goroutine, running.
func TestSignOnCloudRun_IAMCallEndsWithTheCaller(t *testing.T) {
	ended := make(chan struct{})
	s, _ := newCloudRunStore(t, func(_ http.ResponseWriter, r *http.Request) {
		_ = r.Body.Close()
		<-r.Context().Done()
		close(ended)
	})
	ctx, cancel := context.WithTimeout(context.Background(), 200*time.Millisecond)
	defer cancel()
	if _, err := s.SignedMediaURL(ctx, "m/1234567890123456789.jpg", time.Hour); !errors.Is(err, context.DeadlineExceeded) {
		t.Fatalf("err = %v, want the caller's deadline", err)
	}
	select {
	case <-ended:
	case <-time.After(3 * time.Second):
		t.Fatal("the signBlob request is still running 3s after its caller gave up")
	}
}

func TestSignOnCloudRun_RetriesOnlyWhatCanSucceed(t *testing.T) {
	for _, tc := range []struct {
		status, wantCalls int
		wantErr           bool
	}{
		{http.StatusServiceUnavailable, 2, false},
		{http.StatusTooManyRequests, 2, false},
		{http.StatusForbidden, 1, true},
	} {
		t.Run(http.StatusText(tc.status), func(t *testing.T) {
			var calls atomic.Int32
			s, _ := newCloudRunStore(t, func(w http.ResponseWriter, _ *http.Request) {
				if calls.Add(1) == 1 {
					w.WriteHeader(tc.status)
					return
				}
				answerSignature(w, "ok")
			})
			_, err := s.SignedMediaURL(context.Background(), "m/1234567890123456789.jpg", time.Hour)
			if (err != nil) != tc.wantErr || int(calls.Load()) != tc.wantCalls {
				t.Errorf("err = %v after %d calls, want error %t after %d", err, calls.Load(), tc.wantErr, tc.wantCalls)
			}
		})
	}
}
