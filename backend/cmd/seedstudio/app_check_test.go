package main

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"sync/atomic"
	"testing"
	"time"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	postsv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/posts/v1"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/posts/v1/postsv1connect"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
)

func TestSignInWithPasswordSendsAppCheckAndRetriesOnceOnRejection(t *testing.T) {
	v, err := OpenVault(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	if err := v.UpsertAccount(EnvProd, VaultAccount{
		AccountKey: "acc01",
		Email:      "founder@example.com",
		Password:   "super-secret-pw",
		UID:        "u-prod-1",
	}); err != nil {
		t.Fatal(err)
	}

	var exchangeCalls atomic.Int32
	acSrv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		n := exchangeCalls.Add(1)
		var body struct {
			DebugToken string `json:"debugToken"`
		}
		_ = json.NewDecoder(r.Body).Decode(&body)
		if body.DebugToken != "debug-uuid-1234" {
			http.Error(w, `{"error":{"message":"invalid debug token"}}`, http.StatusForbidden)
			return
		}
		w.Header().Set("Content-Type", "application/json")
		_, _ = fmt.Fprintf(w, `{"token":"ac-tok-%d","ttl":"3600s"}`, n)
	}))
	defer acSrv.Close()

	var signInCalls atomic.Int32
	var seenHeaders []string
	idSrv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		signInCalls.Add(1)
		tok := r.Header.Get(authn.AppCheckHeader)
		seenHeaders = append(seenHeaders, tok)
		if tok != "ac-tok-2" {
			w.WriteHeader(http.StatusUnauthorized)
			_, _ = w.Write([]byte(`{"error":{"code":401,"message":"FIREBASE_APP_CHECK_TOKEN_INVALID"}}`))
			return
		}
		w.Header().Set("Content-Type", "application/json")
		_, _ = w.Write([]byte(`{"idToken":"fresh-id-token","expiresIn":"3600","localId":"u-prod-1"}`))
	}))
	defer idSrv.Close()

	auth := NewAuthManager(v)
	auth.appCheckBaseURL = acSrv.URL
	auth.identityToolkitBaseURL = idSrv.URL

	prof := EnvProfile{
		Name:               EnvProd,
		ProjectID:          "dzeroth-prod",
		WebAPIKey:          "AIzaTestKey",
		AppCheckAppID:      "1:123:web:abc",
		AppCheckDebugToken: "debug-uuid-1234",
	}

	// First sign-in sends ac-tok-1 -> rejected as FIREBASE_APP_CHECK_TOKEN_INVALID -> refreshes to ac-tok-2 -> succeeds!
	tok, _, err := auth.GetIDToken(context.Background(), prof, "acc01")
	if err != nil {
		t.Fatalf("GetIDToken with App Check refresh: %v", err)
	}
	if tok != "fresh-id-token" {
		t.Fatalf("got ID token %q, want fresh-id-token", tok)
	}
	if exchangeCalls.Load() != 2 || signInCalls.Load() != 2 {
		t.Fatalf("calls: exchange=%d signIn=%d, want 2 and 2", exchangeCalls.Load(), signInCalls.Load())
	}
	if len(seenHeaders) != 2 || seenHeaders[0] != "ac-tok-1" || seenHeaders[1] != "ac-tok-2" {
		t.Fatalf("seen X-Firebase-AppCheck headers = %v, want [ac-tok-1 ac-tok-2]", seenHeaders)
	}

	// Unconfigured App Check when Identity Toolkit enforces it returns an actionable error (NOT errPasswordChanged).
	_ = v.DropAccountToken(EnvProd, "acc01", tok)
	unconfiguredProf := EnvProfile{
		Name:      EnvProd,
		ProjectID: "dzeroth-prod",
		WebAPIKey: "AIzaTestKey",
	}
	_, _, err = auth.GetIDToken(context.Background(), unconfiguredProf, "acc01")
	if err == nil {
		t.Fatal("expected error when App Check is enforced and unconfigured")
	}
	if errors.Is(err, errPasswordChanged) {
		t.Fatalf("App Check rejection must not be reported as errPasswordChanged: %v", err)
	}
	if !strings.Contains(strings.ToLower(err.Error()), "app check") {
		t.Fatalf("expected actionable App Check message, got: %v", err)
	}
}

type fakeAppCheckPostAPI struct {
	postsv1connect.UnimplementedPostServiceHandler
	onCreate func(hdr http.Header) (*postsv1.CreatePostResponse, error)
}

func (f *fakeAppCheckPostAPI) CreatePost(_ context.Context, req *connect.Request[postsv1.CreatePostRequest]) (*connect.Response[postsv1.CreatePostResponse], error) {
	resp, err := f.onCreate(req.Header())
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(resp), nil
}

func TestClientForInterceptorRefreshesAppCheckWithoutDroppingIDToken(t *testing.T) {
	v, err := OpenVault(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	if err := v.UpsertAccount(EnvProd, VaultAccount{
		AccountKey:  "acc01",
		Email:       "founder@example.com",
		Password:    "super-secret-pw",
		UID:         "u-prod-1",
		IDToken:     "valid-cached-id-token",
		TokenExpiry: time.Now().Add(30 * time.Minute),
	}); err != nil {
		t.Fatal(err)
	}

	var exchangeCalls atomic.Int32
	acSrv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		n := exchangeCalls.Add(1)
		w.Header().Set("Content-Type", "application/json")
		_, _ = fmt.Fprintf(w, `{"token":"rpc-ac-%d","ttl":"3600s"}`, n)
	}))
	defer acSrv.Close()

	var rpcCalls atomic.Int32
	apiHandler := &fakeAppCheckPostAPI{
		onCreate: func(hdr http.Header) (*postsv1.CreatePostResponse, error) {
			rpcCalls.Add(1)
			if hdr.Get(authn.AppCheckHeader) != "rpc-ac-2" {
				return nil, apierr.ToConnect(apierr.New(
					connect.CodeUnauthenticated,
					commonv1.ErrorReason_ERROR_REASON_APP_CHECK_REQUIRED,
					"missing or invalid App Check token",
				))
			}
			return &postsv1.CreatePostResponse{
				Post: &postsv1.PostView{Post: &postsv1.Post{PostId: "1234567890123456789"}},
			}, nil
		},
	}
	mux := http.NewServeMux()
	pPath, pH := postsv1connect.NewPostServiceHandler(apiHandler)
	mux.Handle(pPath, pH)
	apiSrv := httptest.NewServer(mux)
	defer apiSrv.Close()

	auth := NewAuthManager(v)
	auth.appCheckBaseURL = acSrv.URL

	prof := EnvProfile{
		Name:               EnvProd,
		APIURL:             apiSrv.URL,
		ProjectID:          "dzeroth-prod",
		WebAPIKey:          "AIzaTestKey",
		AppCheckAppID:      "1:123:web:abc",
		AppCheckDebugToken: "debug-uuid-1234",
	}

	pc, err := auth.ClientFor(context.Background(), prof, "acc01")
	if err != nil {
		t.Fatalf("ClientFor: %v", err)
	}
	resp, err := pc.Posts.CreatePost(context.Background(), connect.NewRequest(&postsv1.CreatePostRequest{Text: "hello"}))
	if err != nil {
		t.Fatalf("CreatePost after App Check refresh: %v", err)
	}
	if resp.Msg.GetPost().GetPost().GetPostId() != "1234567890123456789" {
		t.Fatalf("unexpected post response: %+v", resp.Msg)
	}
	if exchangeCalls.Load() != 2 || rpcCalls.Load() != 2 {
		t.Fatalf("expected 2 exchange calls and 2 RPC calls (initial + 1 retry), got exchange=%d rpc=%d", exchangeCalls.Load(), rpcCalls.Load())
	}

	// Critically: the cached Firebase ID token was NOT dropped on ERROR_REASON_APP_CHECK_REQUIRED!
	acc, _ := v.GetAccount(EnvProd, "acc01")
	if acc.IDToken != "valid-cached-id-token" {
		t.Fatalf("IDToken was dropped on App Check error: got %q, want valid-cached-id-token", acc.IDToken)
	}

	// Contrast: a non-App-Check UNAUTHENTICATED still drops the ID token (password changed).
	apiHandler.onCreate = func(_ http.Header) (*postsv1.CreatePostResponse, error) {
		return nil, apierr.ToConnect(apierr.New(
			connect.CodeUnauthenticated,
			commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED,
			"invalid or expired sign-in",
		))
	}
	if _, err := pc.Posts.CreatePost(context.Background(), connect.NewRequest(&postsv1.CreatePostRequest{Text: "hello2"})); err == nil {
		t.Fatal("expected unauthenticated error")
	}
	acc, _ = v.GetAccount(EnvProd, "acc01")
	if acc.IDToken != "" {
		t.Fatalf("expected non-App-Check UNAUTHENTICATED to drop IDToken, still got %q", acc.IDToken)
	}
}

func TestAppCheckTestEndpointAndRunbook(t *testing.T) {
	srv, v, _, h := newTestServer(t)

	// 1. Unauthenticated call without session token is rejected with 401.
	rawHandler := srv.Handler()
	req := httptest.NewRequest(http.MethodPost, "/api/appcheck/test", strings.NewReader(`{}`))
	req.Host = "127.0.0.1:4199"
	req.Header.Set("Sec-Fetch-Site", "same-origin")
	rec := httptest.NewRecorder()
	rawHandler.ServeHTTP(rec, req)
	if rec.Code != http.StatusUnauthorized {
		t.Fatalf("unauthed /api/appcheck/test: got %d, want 401", rec.Code)
	}

	// 2. Emulator returns 400 explaining App Check is not used on emulators.
	if rec := postJSON(t, h, "/api/appcheck/test", `{}`); rec.Code != http.StatusBadRequest {
		t.Fatalf("emulator /api/appcheck/test: got %d %s, want 400", rec.Code, rec.Body.String())
	}

	// 3. Prod with missing App Check config returns clear 400 error.
	if err := v.SetEnv(EnvProd, nil, ""); err != nil {
		t.Fatal(err)
	}
	if rec := postJSON(t, h, "/api/appcheck/test", `{}`); rec.Code != http.StatusBadRequest || !strings.Contains(strings.ToLower(rec.Body.String()), "app check") {
		t.Fatalf("unconfigured prod /api/appcheck/test: got %d %s", rec.Code, rec.Body.String())
	}

	// 4. Configured prod succeeds against fake exchangeDebugToken endpoint and never leaks the debug token or JWT.
	acSrv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		_, _ = w.Write([]byte(`{"token":"secret-exchanged-jwt-xyz","ttl":"3600s"}`))
	}))
	defer acSrv.Close()
	srv.auth.appCheckBaseURL = acSrv.URL

	if err := v.SetEnv(EnvProd, &EnvProfile{
		Name:               EnvProd,
		APIURL:             "https://dzeroth.com/api",
		ProjectID:          "dzeroth-prod",
		WebAPIKey:          "AIzaProdKey",
		AppCheckAppID:      "1:999:web:prod",
		AppCheckDebugToken: "secret-debug-uuid-999",
		ClientHeader:       "web/1",
		PaceMillis:         500,
	}, ""); err != nil {
		t.Fatal(err)
	}
	rec = postJSON(t, h, "/api/appcheck/test", `{}`)
	if rec.Code != http.StatusOK {
		t.Fatalf("configured prod /api/appcheck/test: got %d %s", rec.Code, rec.Body.String())
	}
	body := rec.Body.String()
	if strings.Contains(body, "secret-debug-uuid-999") || strings.Contains(body, "secret-exchanged-jwt-xyz") {
		t.Fatalf("/api/appcheck/test leaked secret token in response: %s", body)
	}
	var out struct {
		OK        bool   `json:"ok"`
		Env       string `json:"env"`
		TTL       string `json:"ttl"`
		ExpiresAt string `json:"expiresAt"`
	}
	if err := json.Unmarshal(rec.Body.Bytes(), &out); err != nil {
		t.Fatal(err)
	}
	if !out.OK || out.Env != string(EnvProd) || out.TTL == "" || out.ExpiresAt == "" {
		t.Fatalf("unexpected test result: %+v", out)
	}

	// 5. Embedded UI has Test App Check button(s).
	htmlBytes, err := webAssets.ReadFile("web/index.html")
	if err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(string(htmlBytes), `id="btnTestAppCheck"`) {
		t.Fatal("web/index.html missing id=\"btnTestAppCheck\"")
	}

	// 6. Runbook docs/runbooks/seedstudio-app-check.md exists and documents registration, keychain, testing, and rotation.
	runbookPath := filepath.Join("..", "..", "..", "docs", "runbooks", "seedstudio-app-check.md")
	raw, err := os.ReadFile(runbookPath)
	if err != nil {
		t.Fatalf("read %s: %v", runbookPath, err)
	}
	doc := strings.ToLower(string(raw))
	for _, kw := range []string{"firebase console", "keychain", "test app check", "rotat", "app_check_mode", "auth_app_check_enforcement"} {
		if !strings.Contains(doc, kw) {
			t.Errorf("docs/runbooks/seedstudio-app-check.md missing %q", kw)
		}
	}
}
