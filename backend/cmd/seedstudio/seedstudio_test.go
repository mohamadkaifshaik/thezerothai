package main

import (
	"bytes"
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"
)

func TestExcelTemplateRoundTripAndValidation(t *testing.T) {
	raw, err := GenerateTemplateWorkbook()
	if err != nil {
		t.Fatalf("GenerateTemplateWorkbook: %v", err)
	}
	wb, err := ParseWorkbook(bytes.NewReader(raw))
	if err != nil {
		t.Fatalf("ParseWorkbook: %v", err)
	}
	if len(wb.Accounts) != 20 {
		t.Fatalf("expected 20 starter accounts, got %d", len(wb.Accounts))
	}
	if len(wb.Communities) != 5 {
		t.Fatalf("expected 5 starter communities, got %d", len(wb.Communities))
	}
	if len(wb.Lists) != 2 {
		t.Fatalf("expected 2 starter lists, got %d", len(wb.Lists))
	}
	if len(wb.Posts) != 4 {
		t.Fatalf("expected 4 starter posts, got %d", len(wb.Posts))
	}
	if len(wb.Articles) != 1 {
		t.Fatalf("expected 1 starter article, got %d", len(wb.Articles))
	}
	if len(wb.Interactions) != 4 {
		t.Fatalf("expected 4 starter interactions, got %d", len(wb.Interactions))
	}

	issues := ValidateWorkbook(wb, "")
	for _, iss := range issues {
		if iss.Severity == "error" {
			t.Errorf("unexpected template validation error: %+v", iss)
		}
	}

	// Write-back round trip.
	wb.Accounts[0].UID = "uid-test-01"
	wb.Accounts[0].Status = "active"
	wb.Posts[0].PostID = "1234567890123456789"
	wb.Posts[0].Status = "published"

	updated, err := WriteBackWorkbook(raw, wb)
	if err != nil {
		t.Fatalf("WriteBackWorkbook: %v", err)
	}
	wb2, err := ParseWorkbook(bytes.NewReader(updated))
	if err != nil {
		t.Fatalf("ParseWorkbook after write-back: %v", err)
	}
	if wb2.Accounts[0].UID != "uid-test-01" || wb2.Accounts[0].Status != "active" {
		t.Fatalf("write-back account mismatch: %+v", wb2.Accounts[0])
	}
	if wb2.Posts[0].PostID != "1234567890123456789" || wb2.Posts[0].Status != "published" {
		t.Fatalf("write-back post mismatch: %+v", wb2.Posts[0])
	}
}

func TestValidateWorkbookCatchesErrors(t *testing.T) {
	wb := &Workbook{
		Accounts: []AccountRow{
			{RowNum: 2, AccountKey: "acc1", Email: "bad-email", Handle: "x", DisplayName: ""},
		},
		Posts: []PostRow{
			{RowNum: 2, RowID: "p1", AccountKey: "missing", PostType: "poll", Text: strings.Repeat("a", 285), PollChoices: []string{"only one"}},
		},
	}
	issues := ValidateWorkbook(wb, "")
	if len(issues) < 5 {
		t.Fatalf("expected at least 5 validation errors, got %d: %+v", len(issues), issues)
	}
}

func TestMarkdownToArticleBodyJSON(t *testing.T) {
	md := "# Main Title\n\nHello **world** and *friends* with `code` and [link](https://dzeroth.com).\n\n## Section\n\n- First item\n1. Second item\n\n> A crisp quote\n\n---\n\n![Cover alt](local.jpg \"Caption here\")\n"
	bodyJSON, err := MarkdownToArticleBodyJSON(md, func(src string) (string, error) {
		if src != "local.jpg" {
			t.Fatalf("unexpected image src %q", src)
		}
		return "media_1234567890abcdef", nil
	})
	if err != nil {
		t.Fatalf("MarkdownToArticleBodyJSON: %v", err)
	}

	var blocks []articleBlock
	if err := json.Unmarshal([]byte(bodyJSON), &blocks); err != nil {
		t.Fatalf("unmarshal blocks: %v", err)
	}
	if len(blocks) != 8 {
		t.Fatalf("expected 8 blocks, got %d: %s", len(blocks), bodyJSON)
	}
	if blocks[0].Kind != "heading1" || blocks[1].Kind != "paragraph" || blocks[7].Kind != "image" {
		t.Fatalf("unexpected block kinds: %+v", blocks)
	}
	if blocks[7].MediaID != "media_1234567890abcdef" || blocks[7].Caption != "Caption here" {
		t.Fatalf("unexpected image block: %+v", blocks[7])
	}
}

func TestDripQueueAndDedupe(t *testing.T) {
	q, err := OpenDripQueue(t.TempDir())
	if err != nil {
		t.Fatalf("OpenDripQueue: %v", err)
	}
	called := 0
	q.SetExecutor(func(ctx context.Context, item *QueueItem) (string, error) {
		called++
		return "post_999", nil
	})

	due := time.Now().UTC().Add(-1 * time.Minute)
	it1, err := q.Enqueue(QueueItem{Env: EnvEmulator, Kind: "post", AccountKey: "acc01", SourceRowID: "row1", Summary: "hi", DueAt: due})
	if err != nil {
		t.Fatalf("Enqueue: %v", err)
	}
	it2, err := q.Enqueue(QueueItem{Env: EnvEmulator, Kind: "post", AccountKey: "acc01", SourceRowID: "row1", Summary: "hi", DueAt: due})
	if err != nil {
		t.Fatalf("Enqueue dup: %v", err)
	}
	if it1.ID != it2.ID {
		t.Fatalf("expected deduplication, got %s vs %s", it1.ID, it2.ID)
	}

	// Paused queue does not process.
	_ = q.SetPaused(true)
	if n := q.ProcessDue(context.Background(), EnvEmulator, nil); n != 0 {
		t.Fatalf("expected 0 processed while paused, got %d", n)
	}
	_ = q.SetPaused(false)
	if n := q.ProcessDue(context.Background(), EnvEmulator, nil); n != 1 || called != 1 {
		t.Fatalf("expected 1 processed, got n=%d called=%d", n, called)
	}
}

func TestVaultAllowlistAndProdGate(t *testing.T) {
	dir := t.TempDir()
	v, err := OpenVault(dir)
	if err != nil {
		t.Fatalf("OpenVault: %v", err)
	}
	_ = v.UpsertAccount(EnvDev, VaultAccount{AccountKey: "acc01", Email: "a@b.c", UID: "uid1", Handle: "a1"})
	_ = v.UpsertAccount(EnvDev, VaultAccount{AccountKey: "acc02", Email: "b@b.c", UID: "uid2", Handle: "a2"})

	snippet := v.DevAllowlistSnippet(EnvDev)
	if !strings.Contains(snippet, `suggested_user_ids = "uid1,uid2"`) || !strings.Contains(snippet, `community_creators = "uid1,uid2"`) {
		t.Fatalf("unexpected allowlist snippet:\n%s", snippet)
	}

	if !isLoopbackAddr("127.0.0.1:4100") || !isLoopbackAddr("localhost:4100") || isLoopbackAddr("0.0.0.0:4100") {
		t.Fatalf("loopback guard check failed")
	}

	// Prod write gate blocks until project ID is confirmed.
	q, _ := OpenDripQueue(dir)
	auth := NewAuthManager(v)
	runner := NewRunner(v, auth, q)
	srv := NewServer(v, auth, q, runner)
	_ = v.SetEnv(EnvProd, nil, "")

	req := httptest.NewRequest(http.MethodPost, "/api/compose/post", strings.NewReader(`{"accountKey":"acc01","text":"hi"}`))
	req.Host = "127.0.0.1:4100"
	req.Header.Set(sessionTokenHeader, srv.SessionToken())
	rec := httptest.NewRecorder()
	srv.Handler().ServeHTTP(rec, req)
	if rec.Code != http.StatusForbidden {
		t.Fatalf("expected 403 when prod is locked, got %d: %s", rec.Code, rec.Body.String())
	}
}

func TestLocalOnlyRejectsOtherHostsAndCrossSiteWrites(t *testing.T) {
	dir := t.TempDir()
	v, err := OpenVault(dir)
	if err != nil {
		t.Fatalf("OpenVault: %v", err)
	}
	q, err := OpenDripQueue(dir)
	if err != nil {
		t.Fatalf("OpenDripQueue: %v", err)
	}
	auth := NewAuthManager(v)
	srv := NewServer(v, auth, q, NewRunner(v, auth, q))
	h := srv.Handler()
	tok := srv.SessionToken()

	for _, host := range []string{"127.0.0.1:4100", "localhost:4100", "[::1]:4100", "localhost"} {
		req := httptest.NewRequest(http.MethodGet, "/api/state", nil)
		req.Host = host
		req.Header.Set(sessionTokenHeader, tok)
		rec := httptest.NewRecorder()
		h.ServeHTTP(rec, req)
		if rec.Code != http.StatusOK {
			t.Fatalf("GET /api/state with Host %q: expected 200, got %d", host, rec.Code)
		}
	}

	// DNS rebinding: a page on another domain resolving to 127.0.0.1 sends its own Host name.
	for _, host := range []string{"attacker.example:4100", "attacker.example", "10.0.0.5:4100"} {
		req := httptest.NewRequest(http.MethodGet, "/api/state", nil)
		req.Host = host
		req.Header.Set(sessionTokenHeader, tok)
		rec := httptest.NewRecorder()
		h.ServeHTTP(rec, req)
		if rec.Code != http.StatusForbidden {
			t.Fatalf("GET /api/state with Host %q: expected 403, got %d", host, rec.Code)
		}
	}

	// CSRF: another site's page posting to localhost is refused before it can change the environment.
	req := httptest.NewRequest(http.MethodPost, "/api/env", strings.NewReader(`{"activeEnv":"prod"}`))
	req.Host = "127.0.0.1:4100"
	req.Header.Set("Content-Type", "text/plain")
	req.Header.Set("Sec-Fetch-Site", "cross-site")
	req.Header.Set("Origin", "https://attacker.example")
	req.Header.Set(sessionTokenHeader, tok)
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, req)
	if rec.Code != http.StatusForbidden {
		t.Fatalf("cross-site POST /api/env: expected 403, got %d", rec.Code)
	}
	if got := v.ActiveEnv(); got != EnvEmulator {
		t.Fatalf("cross-site POST changed the active env to %q", got)
	}

	// The dashboard's own same-origin request still works.
	req = httptest.NewRequest(http.MethodPost, "/api/env", strings.NewReader(`{"activeEnv":"dev"}`))
	req.Host = "127.0.0.1:4100"
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Sec-Fetch-Site", "same-origin")
	req.Header.Set("Origin", "http://127.0.0.1:4100")
	req.Header.Set(sessionTokenHeader, tok)
	rec = httptest.NewRecorder()
	h.ServeHTTP(rec, req)
	if rec.Code != http.StatusOK {
		t.Fatalf("same-origin POST /api/env: expected 200, got %d: %s", rec.Code, rec.Body.String())
	}
	if got := v.ActiveEnv(); got != EnvDev {
		t.Fatalf("expected active env dev after same-origin POST, got %q", got)
	}
}
