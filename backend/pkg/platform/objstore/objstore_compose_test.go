package objstore

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"net/http"
	"net/http/httptest"
	"strconv"
	"strings"
	"sync"
	"testing"

	"cloud.google.com/go/storage"
	"google.golang.org/api/option"
)

// composeServer records the one compose request (path, query, JSON body) and answers status, or the composed object.
type composeServer struct {
	mu     sync.Mutex
	path   string
	query  map[string][]string
	body   composeBody
	status int
}

type composeBody struct {
	Destination struct {
		ContentType string `json:"contentType"`
	} `json:"destination"`
	SourceObjects []struct {
		Name                string `json:"name"`
		Generation          string `json:"generation"`
		ObjectPreconditions struct {
			IfGenerationMatch string `json:"ifGenerationMatch"`
		} `json:"objectPreconditions"`
	} `json:"sourceObjects"`
}

func (c *composeServer) ServeHTTP(rw http.ResponseWriter, r *http.Request) {
	raw, _ := io.ReadAll(r.Body)
	c.mu.Lock()
	c.path, c.query = r.URL.Path, r.URL.Query()
	_ = json.Unmarshal(raw, &c.body)
	status := c.status
	c.mu.Unlock()
	rw.Header().Set("Content-Type", "application/json")
	if status != http.StatusOK {
		rw.WriteHeader(status)
		_, _ = rw.Write([]byte(`{"error":{"code":` + strconv.Itoa(status) + `,"message":"stub"}}`))
		return
	}
	// crc32c "AAAAAQ==" is 1 (base64 of the big-endian uint32).
	_, _ = rw.Write([]byte(`{"name":"u/x/1.mp4","bucket":"up","size":"9437184","contentType":"video/mp4","crc32c":"AAAAAQ==","generation":"77"}`))
}

func newComposeStore(t *testing.T, status int) (*Store, *composeServer) {
	t.Helper()
	t.Setenv("STORAGE_EMULATOR_HOST", "")
	cs := &composeServer{status: status}
	srv := httptest.NewServer(cs)
	t.Cleanup(srv.Close)
	c, err := storage.NewClient(context.Background(), option.WithEndpoint(srv.URL+"/storage/v1/"), option.WithoutAuthentication())
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = c.Close() })
	return &Store{bucket: "up", client: c}, cs
}

func TestCompose_PinsEveryPartAndIsCreateOnly(t *testing.T) {
	s, cs := newComposeStore(t, http.StatusOK)
	a, err := s.Compose(context.Background(), "u/x/1.mp4", "video/mp4", []Part{{"u/x/1.mp4.p00", 11}, {"u/x/1.mp4.p01", 12}})
	if err != nil {
		t.Fatalf("Compose: %v", err)
	}
	if a.Size != 9437184 || a.CRC32C != 1 || a.Generation != 77 || a.ContentType != "video/mp4" {
		t.Fatalf("attrs = %+v", a)
	}
	if !strings.HasSuffix(cs.path, "/compose") {
		t.Fatalf("path = %s, want objects.compose", cs.path)
	}
	// The destination is create-only: a second compose cannot replace a verified video.
	if got := cs.query["ifGenerationMatch"]; len(got) != 1 || got[0] != "0" {
		t.Fatalf("query = %v: want ifGenerationMatch=0", cs.query)
	}
	if cs.body.Destination.ContentType != "video/mp4" || len(cs.body.SourceObjects) != 2 {
		t.Fatalf("body = %+v", cs.body)
	}
	for i, want := range []struct{ name, gen string }{{"u/x/1.mp4.p00", "11"}, {"u/x/1.mp4.p01", "12"}} {
		got := cs.body.SourceObjects[i]
		if got.Name != want.name || got.Generation != want.gen || got.ObjectPreconditions.IfGenerationMatch != want.gen {
			t.Fatalf("source %d = %+v, want %s pinned to %s", i, got, want.name, want.gen)
		}
	}
}

func TestCompose_ErrorMapping(t *testing.T) {
	for _, tc := range []struct {
		status int
		want   error
	}{{http.StatusPreconditionFailed, ErrGenerationChanged}, {http.StatusNotFound, ErrObjectNotFound}} {
		s, _ := newComposeStore(t, tc.status)
		_, err := s.Compose(context.Background(), "u/x/1.mp4", "video/mp4", []Part{{"u/x/1.mp4.p00", 11}})
		if !errors.Is(err, tc.want) {
			t.Fatalf("status %d: err = %v, want %v", tc.status, err, tc.want)
		}
	}
}

func TestCompose_RefusesUnpinnedOrTooManyParts(t *testing.T) {
	s, _ := newComposeStore(t, http.StatusOK)
	if _, err := s.Compose(context.Background(), "d", "video/mp4", []Part{{"p", 0}}); err == nil {
		t.Fatal("an unpinned part was composed")
	}
	if _, err := s.Compose(context.Background(), "d", "video/mp4", nil); err == nil {
		t.Fatal("zero parts were composed")
	}
	many := make([]Part, MaxComposeParts+1)
	for i := range many {
		many[i] = Part{"p", 1}
	}
	if _, err := s.Compose(context.Background(), "d", "video/mp4", many); err == nil {
		t.Fatal("more than 32 parts were composed")
	}
}
