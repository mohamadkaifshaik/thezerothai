package main

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"
)

func getJSON(t *testing.T, h http.Handler, path string) *httptest.ResponseRecorder {
	t.Helper()
	req := httptest.NewRequest(http.MethodGet, path, nil)
	req.Host = "127.0.0.1:4100"
	if ah, ok := h.(authedHandler); ok {
		req.Header.Set(sessionTokenHeader, ah.token)
	}
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, req)
	return rec
}

// After a restart prod is locked again, and the drip queue must not publish prod items until it is unlocked.
func TestQueueEnvWaitsForProdUnlock(t *testing.T) {
	srv, v, _, h := newTestServer(t)
	if got := srv.QueueEnv(); got != EnvEmulator {
		t.Fatalf("emulator: QueueEnv = %q", got)
	}
	if err := v.SetEnv(EnvProd, nil, ""); err != nil {
		t.Fatal(err)
	}
	if got := srv.QueueEnv(); got != "" {
		t.Fatalf("locked prod: QueueEnv = %q, want none", got)
	}
	if rec := postJSON(t, h, "/api/prod/confirm", `{"projectId":"dzeroth-prod"}`); rec.Code != http.StatusOK {
		t.Fatalf("confirm prod: %d %s", rec.Code, rec.Body.String())
	}
	if got := srv.QueueEnv(); got != EnvProd {
		t.Fatalf("unlocked prod: QueueEnv = %q", got)
	}
}

// A time just past the server's 2-minute minimum lead goes to the local queue, not SchedulePost, so network delay
// cannot push it under the minimum.
func TestNativeScheduleKeepsAMargin(t *testing.T) {
	_, v, q, _ := newTestServer(t)
	auth := NewAuthManager(v)
	r := NewRunner(v, auth, q)
	row := &PostRow{RowID: "p_margin", AccountKey: "acc01", PostType: "text", Text: "hi",
		ScheduledAt: time.Now().Add(150 * time.Second).UTC().Format(time.RFC3339)}
	status, _, err := r.syncPost(context.Background(), v.ActiveProfile(), row, "")
	if err != nil || status != "queued" {
		t.Fatalf("syncPost = %q, %v; want queued", status, err)
	}
}

func TestResetRefusesProdAndNeedsConfirmation(t *testing.T) {
	srv, v, q, h := newTestServer(t)
	_ = v.UpsertAccount(EnvEmulator, VaultAccount{AccountKey: "acc01", Email: "a@b.c"}) // never provisioned: no UID
	_ = v.SetCommunityID(EnvEmulator, "c1", "1234567890123456789")
	_ = v.SetPostID(EnvEmulator, "p1", "1234567890123456780")
	_ = v.UpsertAccount(EnvDev, VaultAccount{AccountKey: "dev01", Email: "d@b.c"})
	if _, err := q.Enqueue(QueueItem{Env: EnvEmulator, Kind: "post", SourceRowID: "p2", DueAt: time.Now().Add(time.Hour)}); err != nil {
		t.Fatal(err)
	}

	if rec := postJSON(t, h, "/api/reset", `{"confirm":"dev"}`); rec.Code != http.StatusBadRequest {
		t.Fatalf("wrong confirmation: expected 400, got %d", rec.Code)
	}
	rec := postJSON(t, h, "/api/reset", `{"confirm":"emulator"}`)
	if rec.Code != http.StatusAccepted {
		t.Fatalf("reset: %d %s", rec.Code, rec.Body.String())
	}
	waitForSync(t, srv) // the reset runs as a background job
	if job := srv.currentJob(); job == nil || job.kind != jobReset {
		t.Fatalf("job = %+v, want the reset", job)
	}
	if st := v.Stats(EnvEmulator); st["communities"] != 0 || st["posts"] != 0 || len(v.ListAccounts(EnvEmulator)) != 0 {
		t.Fatalf("emulator not cleared: %v", st)
	}
	if len(v.ListAccounts(EnvDev)) != 1 {
		t.Fatal("reset touched another environment")
	}
	if _, items := q.Snapshot(EnvEmulator); len(items) != 1 || items[0].Status != "cancelled" {
		t.Fatalf("pending item not cancelled: %+v", items)
	}

	_ = v.SetEnv(EnvProd, nil, "")
	if rec := postJSON(t, h, "/api/reset", `{"confirm":"prod"}`); rec.Code != http.StatusForbidden {
		t.Fatalf("prod reset: expected 403, got %d", rec.Code)
	}
	var prev struct {
		Allowed bool `json:"allowed"`
	}
	if err := json.Unmarshal(getJSON(t, h, "/api/reset/preview").Body.Bytes(), &prev); err != nil || prev.Allowed {
		t.Fatalf("prod preview should not allow a reset: %+v %v", prev, err)
	}
}

func TestExcelSyncRunsInTheBackground(t *testing.T) {
	srv, _, _, h := newTestServer(t)
	srv.mu.Lock()
	srv.lastWorkbook = &Workbook{Posts: []PostRow{{RowNum: 2, RowID: "p1", AccountKey: "acc01", PostType: "text", Text: "hi"}}}
	srv.mu.Unlock()

	if rec := postJSON(t, h, "/api/excel/sync", `{"posts":true,"dryRun":true}`); rec.Code != http.StatusAccepted {
		t.Fatalf("start: %d %s", rec.Code, rec.Body.String())
	}
	waitForSync(t, srv)

	var st struct {
		Running bool        `json:"running"`
		Events  []SyncEvent `json:"events"`
		Next    int         `json:"next"`
	}
	if err := json.Unmarshal(getJSON(t, h, "/api/excel/sync/status").Body.Bytes(), &st); err != nil {
		t.Fatal(err)
	}
	if st.Running || len(st.Events) != 1 || !strings.Contains(st.Events[0].Message, "would process") || st.Next != 1 {
		t.Fatalf("status = %+v", st)
	}
	// since= returns only newer events.
	if err := json.Unmarshal(getJSON(t, h, "/api/excel/sync/status?since=1").Body.Bytes(), &st); err != nil || len(st.Events) != 0 {
		t.Fatalf("since=1: %+v %v", st, err)
	}
}

// The dev snippet warns before each flag that has a prerequisite, so following it never turns one on too early.
func TestDevSnippetWarnsBeforeFlagsWithPrerequisites(t *testing.T) {
	v, err := OpenVault(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	_ = v.UpsertAccount(EnvDev, VaultAccount{AccountKey: "acc01", Email: "a@b.c", UID: "uid1"})
	s := v.DevAllowlistSnippet(EnvDev)
	for flag, note := range snippetFlagNotes {
		i, j := strings.Index(s, note), strings.Index(s, flag+` = "on"`)
		if i < 0 || j < 0 || i > j {
			t.Errorf("%s: note missing or after the flag:\n%s", flag, s)
		}
	}
	if !strings.Contains(s, "backfill-has-media") {
		t.Errorf("profile_tabs prerequisite missing:\n%s", s)
	}
}
