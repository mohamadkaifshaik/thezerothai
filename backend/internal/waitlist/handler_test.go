package waitlist

import (
	"encoding/json"
	"errors"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"
)

const site = "https://dzeroth.com"

type countLimiter struct{ left int }

func (c *countLimiter) Allow(string) (bool, time.Duration) {
	if c.left <= 0 {
		return false, 30 * time.Second
	}
	c.left--
	return true, 0
}

func newTestHandler(store Store, perIP Limiter) *Handler {
	return NewHandler(HandlerDeps{
		Store:          store,
		AllowedOrigins: []string{site, "https://www.dzeroth.com/"},
		ClientKey:      func(*http.Request) (string, bool) { return "203.0.113.7", true },
		PerIP:          perIP,
		Log:            slog.New(slog.NewTextHandler(io.Discard, nil)),
		Now:            func() time.Time { return time.Date(2026, 12, 11, 10, 0, 0, 0, time.UTC) },
	})
}

func post(h http.Handler, body string, mutate ...func(*http.Request)) (*httptest.ResponseRecorder, response) {
	r := httptest.NewRequest(http.MethodPost, "/waitlist", strings.NewReader(body))
	r.Header.Set("Content-Type", "application/json")
	r.Header.Set("Origin", site)
	for _, m := range mutate {
		m(r)
	}
	w := httptest.NewRecorder()
	h.ServeHTTP(w, r)
	var resp response
	_ = json.Unmarshal(w.Body.Bytes(), &resp)
	return w, resp
}

func TestHandler_SignupThenDuplicate(t *testing.T) {
	m := NewMemoryStore()
	h := newTestHandler(m, nil)
	w, resp := post(h, `{"email":"New@Example.com","platform":"android","source":"hero_play"}`)
	if w.Code != http.StatusOK || resp.Status != codeSubscribed || resp.Platform != "android" {
		t.Fatalf("first = %d %+v", w.Code, resp)
	}
	if w.Header().Get("Cache-Control") != "no-store" {
		t.Error("missing Cache-Control: no-store")
	}
	e, ok := m.Get("new@example.com")
	if !ok || e.Email != "new@example.com" || e.Source != "hero_play" || e.Status != StatusSubscribed {
		t.Fatalf("stored = %+v", e)
	}
	w, resp = post(h, `{"email":"new@example.com","platform":"ios"}`)
	if w.Code != http.StatusOK || resp.Status != codeSubscribed || resp.Platform != "ios" {
		t.Fatalf("duplicate = %d %+v", w.Code, resp)
	}
	if e, _ = m.Get("new@example.com"); e.Platform != Both {
		t.Fatalf("stored platform = %q after a second signup for the other store, want both", e.Platform)
	}
}

// Anyone can type anyone's address into the form, so the answer must not say whether it is on the list, or for which
// store: a new address, a listed one and a bot's all get the same bytes.
func TestHandler_AnswerDoesNotSayWhoIsOnTheList(t *testing.T) {
	m := NewMemoryStore()
	h := newTestHandler(m, nil)
	if w, _ := post(h, `{"email":"listed@example.com","platform":"both"}`); w.Code != http.StatusOK {
		t.Fatalf("signup = %d", w.Code)
	}
	fresh, _ := post(h, `{"email":"fresh@example.com","platform":"ios"}`)
	for name, body := range map[string]string{
		"an address on the list": `{"email":"listed@example.com","platform":"ios"}`,
		"a bot":                  `{"email":"bot@example.com","platform":"ios","website":"x"}`,
	} {
		if w, _ := post(h, body); w.Code != fresh.Code || w.Body.String() != fresh.Body.String() {
			t.Errorf("%s: %d %s, want the answer of a new address: %d %s", name, w.Code, w.Body, fresh.Code, fresh.Body)
		}
	}
	if _, ok := m.Get("bot@example.com"); ok {
		t.Error("a honeypot signup was stored")
	}
}

func TestHandler_Rejections(t *testing.T) {
	m := NewMemoryStore()
	h := newTestHandler(m, nil)
	cases := []struct {
		name   string
		body   string
		mutate func(*http.Request)
		code   int
		status string
	}{
		{"bad email", `{"email":"nope","platform":"ios"}`, nil, 400, codeInvalidEmail},
		{"bad platform", `{"email":"a@example.com","platform":"web"}`, nil, 400, codeInvalidPlatform},
		{"not json", `email=a@example.com`, nil, 400, codeBadRequest},
		{"unknown field", `{"email":"a@example.com","platform":"ios","city":"x"}`, nil, 400, codeBadRequest},
		{"oversized", `{"email":"a@example.com","platform":"ios","source":"` + strings.Repeat("x", 4096) + `"}`, nil, 400, codeBadRequest},
		{"wrong content type", `{}`, func(r *http.Request) { r.Header.Set("Content-Type", "text/plain") }, 415, codeBadRequest},
		{"foreign origin", `{"email":"a@example.com","platform":"ios"}`, func(r *http.Request) { r.Header.Set("Origin", "https://evil.example") }, 403, codeForbidden},
		{"no origin or referer", `{"email":"a@example.com","platform":"ios"}`, func(r *http.Request) { r.Header.Del("Origin") }, 403, codeForbidden},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			var muts []func(*http.Request)
			if c.mutate != nil {
				muts = append(muts, c.mutate)
			}
			w, resp := post(h, c.body, muts...)
			if w.Code != c.code || resp.Status != c.status {
				t.Fatalf("= %d %+v; want %d %s", w.Code, resp, c.code, c.status)
			}
		})
	}
	if c, _ := m.Counts(t.Context()); c[Android]+c[IOS]+c[Both] != 0 {
		t.Fatalf("rejected requests stored entries: %v", c)
	}
}

func TestHandler_RefererFallbackAndWWW(t *testing.T) {
	h := newTestHandler(NewMemoryStore(), nil)
	w, _ := post(h, `{"email":"a@example.com","platform":"ios"}`, func(r *http.Request) {
		r.Header.Del("Origin")
		r.Header.Set("Referer", "https://www.dzeroth.com/#waitlist")
	})
	if w.Code != http.StatusOK {
		t.Fatalf("referer fallback = %d", w.Code)
	}
}

func TestHandler_MethodAndPath(t *testing.T) {
	h := newTestHandler(NewMemoryStore(), nil)
	w := httptest.NewRecorder()
	h.ServeHTTP(w, httptest.NewRequest(http.MethodGet, "/waitlist", nil))
	if w.Code != http.StatusMethodNotAllowed || w.Header().Get("Allow") != "POST" {
		t.Fatalf("GET = %d", w.Code)
	}
	w = httptest.NewRecorder()
	h.ServeHTTP(w, httptest.NewRequest(http.MethodPost, "/waitlist/x", nil))
	if w.Code != http.StatusNotFound {
		t.Fatalf("subpath = %d", w.Code)
	}
}

func TestHandler_HoneypotStoresNothing(t *testing.T) {
	m := NewMemoryStore()
	h := newTestHandler(m, nil)
	w, resp := post(h, `{"email":"bot@example.com","platform":"android","website":"http://spam"}`)
	if w.Code != http.StatusOK || resp.Status != codeSubscribed {
		t.Fatalf("honeypot = %d %+v; want a success-shaped answer", w.Code, resp)
	}
	if _, ok := m.Get("bot@example.com"); ok {
		t.Fatal("honeypot submission was stored")
	}
}

func TestHandler_RateLimited(t *testing.T) {
	h := newTestHandler(NewMemoryStore(), &countLimiter{left: 2})
	for i := 0; i < 2; i++ {
		if w, _ := post(h, `{"email":"a@example.com","platform":"ios"}`); w.Code >= 400 {
			t.Fatalf("request %d = %d", i, w.Code)
		}
	}
	w, resp := post(h, `{"email":"a@example.com","platform":"ios"}`)
	if w.Code != http.StatusTooManyRequests || resp.Status != codeRateLimited || w.Header().Get("Retry-After") != "31" {
		t.Fatalf("third = %d %+v retry=%q", w.Code, resp, w.Header().Get("Retry-After"))
	}
}

func TestHandler_StoreFailure(t *testing.T) {
	m := NewMemoryStore()
	m.Err = errors.New("firestore down")
	w, resp := post(newTestHandler(m, nil), `{"email":"a@example.com","platform":"both"}`)
	if w.Code != http.StatusServiceUnavailable || resp.Status != codeUnavailable {
		t.Fatalf("= %d %+v", w.Code, resp)
	}
	if strings.Contains(w.Body.String(), "firestore") {
		t.Fatal("internal error leaked to the client")
	}
}

// Without scripts the form of the landing page posts itself: the answer is a page a person can read.
func TestHandler_PlainFormGetsAPage(t *testing.T) {
	store := NewMemoryStore()
	h := newTestHandler(store, nil)
	post := func(form string) *httptest.ResponseRecorder {
		req := httptest.NewRequest(http.MethodPost, "/waitlist", strings.NewReader(form))
		req.Header.Set("Content-Type", "application/x-www-form-urlencoded")
		req.Header.Set("Origin", "https://dzeroth.com")
		rec := httptest.NewRecorder()
		h.ServeHTTP(rec, req)
		return rec
	}
	rec := post("email=a%40example.com&platform=android&website=&source=download")
	if rec.Code != http.StatusOK || !strings.HasPrefix(rec.Header().Get("Content-Type"), "text/html") || !strings.Contains(rec.Body.String(), "on the list") {
		t.Fatalf("signup: %d %q %s", rec.Code, rec.Header().Get("Content-Type"), rec.Body)
	}
	if n, err := store.Pending(t.Context(), Android); err != nil || len(n) != 1 {
		t.Fatalf("stored %v, %v", n, err)
	}
	if rec = post("email=nope&platform=android"); rec.Code != http.StatusBadRequest || !strings.Contains(rec.Body.String(), "email") || strings.Contains(rec.Body.String(), "nope") {
		t.Fatalf("bad email: %d %s", rec.Code, rec.Body)
	}
}
