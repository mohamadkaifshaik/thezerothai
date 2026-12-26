package main

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"
)

type authedHandler struct {
	http.Handler
	token string
}

func newTestServer(t *testing.T) (*Server, *Vault, *DripQueue, http.Handler) {
	t.Helper()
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
	return srv, v, q, authedHandler{Handler: srv.Handler(), token: srv.SessionToken()}
}

func postJSON(t *testing.T, h http.Handler, path, body string) *httptest.ResponseRecorder {
	t.Helper()
	req := httptest.NewRequest(http.MethodPost, path, strings.NewReader(body))
	req.Host = "127.0.0.1:4100"
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Sec-Fetch-Site", "same-origin")
	if ah, ok := h.(authedHandler); ok {
		req.Header.Set(sessionTokenHeader, ah.token)
	}
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, req)
	return rec
}

func TestParseScheduleTimeReadsZonelessTimesAsLocal(t *testing.T) {
	saved := time.Local
	time.Local = time.FixedZone("IST", 5*3600+30*60)
	t.Cleanup(func() { time.Local = saved })

	for _, in := range []string{"2026-12-22 09:00", "2026-12-22 09:00:00", "2026-12-22T09:00"} {
		got, err := parseScheduleTime(in)
		if err != nil {
			t.Fatalf("parseScheduleTime(%q): %v", in, err)
		}
		if want := time.Date(2026, 12, 22, 3, 30, 0, 0, time.UTC); !got.Equal(want) {
			t.Fatalf("parseScheduleTime(%q) = %s, want %s (09:00 IST)", in, got, want)
		}
	}
	// An explicit zone still wins.
	got, err := parseScheduleTime("2026-12-22T09:00:00Z")
	if err != nil || !got.Equal(time.Date(2026, 12, 22, 9, 0, 0, 0, time.UTC)) {
		t.Fatalf("RFC3339 with Z: got %s, %v", got, err)
	}
}

func TestValidateWorkbookFlagsDuplicateRowIDsAndEmails(t *testing.T) {
	wb := &Workbook{
		Accounts: []AccountRow{
			{RowNum: 2, AccountKey: "acc01", Email: "a@x.io", Handle: "aaa", DisplayName: "A"},
			{RowNum: 3, AccountKey: "acc02", Email: "A@x.io", Handle: "bbb", DisplayName: "B"},
		},
		Posts: []PostRow{
			{RowNum: 2, RowID: "p1", AccountKey: "acc01", Text: "one"},
			{RowNum: 3, RowID: "p1", AccountKey: "acc01", Text: "two"},
		},
		Articles: []ArticleRow{
			{RowNum: 2, RowID: "p1", AccountKey: "acc01", Title: "T", BodyMarkdown: "x"},
		},
		Interactions: []InteractionRow{
			{RowNum: 2, RowID: "i1", ActorKey: "acc01", Action: "follow", TargetKeyOrID: "acc02"},
			{RowNum: 3, RowID: "i1", ActorKey: "acc02", Action: "follow", TargetKeyOrID: "acc01"},
		},
	}
	want := map[string]bool{
		sheetAccounts + "/email":      false,
		sheetPosts + "/row_id":        false,
		sheetArticles + "/row_id":     false,
		sheetInteractions + "/row_id": false,
	}
	for _, is := range ValidateWorkbook(wb, "") {
		k := is.Sheet + "/" + is.Field
		if _, ok := want[k]; ok && is.Severity == "error" && strings.Contains(is.Message, "duplicate") {
			want[k] = true
		}
	}
	for k, found := range want {
		if !found {
			t.Errorf("expected a duplicate error for %s", k)
		}
	}
}

func TestExcelSyncRefusesWorkbookWithValidationErrors(t *testing.T) {
	srv, _, _, h := newTestServer(t)
	srv.lastWorkbook = &Workbook{Posts: []PostRow{{RowNum: 2, RowID: "p1", AccountKey: "nobody"}}}
	srv.lastIssues = []ValidationIssue{{Sheet: sheetPosts, RowNum: 2, Field: "account_key", Severity: "error", Message: "unknown account_key nobody"}}

	if rec := postJSON(t, h, "/api/excel/sync", `{"posts":true}`); rec.Code != http.StatusBadRequest || !strings.Contains(rec.Body.String(), "validation error") {
		t.Fatalf("real sync with errors: expected 400, got %d: %s", rec.Code, rec.Body.String())
	}
	// A dry run still previews.
	if rec := postJSON(t, h, "/api/excel/sync", `{"posts":true,"dryRun":true}`); rec.Code != http.StatusAccepted {
		t.Fatalf("dry run with errors: expected 202, got %d: %s", rec.Code, rec.Body.String())
	}
	waitForSync(t, srv)
	// Warnings alone do not block.
	srv.mu.Lock()
	srv.lastIssues = []ValidationIssue{{Severity: "warning"}}
	srv.lastWorkbook = &Workbook{}
	srv.mu.Unlock()
	if rec := postJSON(t, h, "/api/excel/sync", `{"posts":true}`); rec.Code != http.StatusAccepted {
		t.Fatalf("real sync with warnings only: expected 202, got %d: %s", rec.Code, rec.Body.String())
	}
	waitForSync(t, srv)
}

// waitForSync waits for the background Excel sync to finish.
func waitForSync(t *testing.T, srv *Server) {
	t.Helper()
	deadline := time.Now().Add(10 * time.Second)
	for {
		job := srv.currentJob()
		if job == nil || !job.running() {
			return
		}
		if time.Now().After(deadline) {
			t.Fatal("sync job did not finish")
		}
		time.Sleep(10 * time.Millisecond)
	}
}

func TestQuickComposerSchedulesPostsAndArticlesWithMedia(t *testing.T) {
	_, _, q, h := newTestServer(t)
	soon := time.Now().Add(time.Hour).UTC().Format(time.RFC3339)

	rec := postJSON(t, h, "/api/compose/post",
		`{"accountKey":"acc01","postType":"text","text":"hi","mediaIds":["media_aaaaaaaaaaaaaaaa"],"scheduledAt":"`+soon+`","mode":"local_drip"}`)
	if rec.Code != http.StatusOK || !strings.Contains(rec.Body.String(), `"queued"`) {
		t.Fatalf("scheduled post with media: expected queued, got %d: %s", rec.Code, rec.Body.String())
	}
	rec = postJSON(t, h, "/api/compose/article",
		`{"accountKey":"acc01","title":"T","bodyMarkdown":"x","coverMediaId":"media_bbbbbbbbbbbbbbbb","scheduledAt":"`+soon+`"}`)
	if rec.Code != http.StatusOK || !strings.Contains(rec.Body.String(), `"queued"`) {
		t.Fatalf("scheduled article with cover: expected queued, got %d: %s", rec.Code, rec.Body.String())
	}

	_, items := q.Snapshot(EnvEmulator)
	if len(items) != 2 {
		t.Fatalf("expected 2 queued items, got %d", len(items))
	}
	for _, it := range items {
		switch it.Kind {
		case "post":
			if it.PostPayload == nil || len(it.PostPayload.MediaIDs) != 1 || it.PostPayload.MediaIDs[0] != "media_aaaaaaaaaaaaaaaa" {
				t.Fatalf("queued post lost its media: %+v", it.PostPayload)
			}
		case "article":
			if it.ArticleData == nil || it.ArticleData.CoverMediaID != "media_bbbbbbbbbbbbbbbb" {
				t.Fatalf("queued article lost its cover: %+v", it.ArticleData)
			}
		}
	}

	// Uploaded media is swept after 7 days unattached, so the local queue refuses to hold it that long.
	far := time.Now().Add(8 * 24 * time.Hour).UTC().Format(time.RFC3339)
	rec = postJSON(t, h, "/api/compose/post",
		`{"accountKey":"acc01","text":"hi","mediaIds":["media_cccccccccccccccc"],"scheduledAt":"`+far+`","mode":"local_drip"}`)
	if rec.Code != http.StatusBadRequest || !strings.Contains(rec.Body.String(), "6 days") {
		t.Fatalf("far-future post with uploaded media: expected 400, got %d: %s", rec.Code, rec.Body.String())
	}
}

func TestDripQueueRunsOnlyPendingItems(t *testing.T) {
	q, err := OpenDripQueue(t.TempDir())
	if err != nil {
		t.Fatalf("OpenDripQueue: %v", err)
	}
	called := 0
	q.SetExecutor(func(ctx context.Context, item *QueueItem) (string, error) {
		called++
		return "ok", nil
	})
	it, _ := q.Enqueue(QueueItem{Env: EnvEmulator, Kind: "post", SourceRowID: "r1", DueAt: time.Now().Add(-time.Minute)})

	if err := q.Cancel(it.ID); err != nil {
		t.Fatalf("Cancel pending: %v", err)
	}
	if _, err := q.RunNow(context.Background(), it.ID); !errors.Is(err, errNotPending) {
		t.Fatalf("RunNow on cancelled item: expected errNotPending, got %v", err)
	}
	if n := q.ProcessDue(context.Background(), EnvEmulator, nil); n != 0 || called != 0 {
		t.Fatalf("cancelled item ran: n=%d called=%d", n, called)
	}

	if err := q.Retry(it.ID); err != nil {
		t.Fatalf("Retry cancelled: %v", err)
	}
	if _, err := q.RunNow(context.Background(), it.ID); err != nil || called != 1 {
		t.Fatalf("RunNow pending: err=%v called=%d", err, called)
	}
	if _, err := q.RunNow(context.Background(), it.ID); !errors.Is(err, errNotPending) || called != 1 {
		t.Fatalf("RunNow on done item must not run again: err=%v called=%d", err, called)
	}
	if err := q.Cancel(it.ID); err == nil {
		t.Fatalf("Cancel on a done item must fail (it would let the row be enqueued and posted again)")
	}
	if err := q.Retry(it.ID); err == nil {
		t.Fatalf("Retry on a done item must fail")
	}
}

func TestDripQueueMarksInterruptedItemsFailedOnOpen(t *testing.T) {
	dir := t.TempDir()
	q, _ := OpenDripQueue(dir)
	it, _ := q.Enqueue(QueueItem{Env: EnvEmulator, Kind: "post", SourceRowID: "r1", DueAt: time.Now()})
	q.mu.Lock()
	q.data.Items[0].Status = "running"
	_ = q.saveLocked()
	q.mu.Unlock()

	q2, err := OpenDripQueue(dir)
	if err != nil {
		t.Fatalf("reopen: %v", err)
	}
	_, items := q2.Snapshot(EnvEmulator)
	if len(items) != 1 || items[0].ID != it.ID || items[0].Status != "failed" || items[0].LastError == "" {
		raw, _ := json.Marshal(items)
		t.Fatalf("expected the interrupted item to be failed with a reason, got %s", raw)
	}
	if err := q2.Retry(it.ID); err != nil {
		t.Fatalf("Retry interrupted item: %v", err)
	}
}
