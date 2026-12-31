package main

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"strings"
	"testing"
	"time"

	"connectrpc.com/connect"
	"github.com/xuri/excelize/v2"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	postsv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/posts/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
)

func TestParseWorkbookDefaultsBlankModeWithScheduledAtToAutoSchedule(t *testing.T) {
	f := excelize.NewFile()
	defer f.Close()
	_ = f.SetSheetName("Sheet1", sheetPosts)
	headers := []any{"row_id", "account_key", "post_type", "text", "scheduled_at", "mode"}
	rows := [][]any{
		headers,
		{"p_sched_blank", "acc01", "text", "future post", "2026-12-25T10:00:00Z", ""},
		{"p_now_blank", "acc01", "text", "immediate post", "", ""},
		{"p_explicit_now", "acc01", "text", "override now", "2026-12-25T10:00:00Z", "now"},
		{"p_explicit_drip", "acc01", "text", "force drip", "2026-12-25T10:00:00Z", "local_drip"},
	}
	for r, row := range rows {
		cell, _ := excelize.CoordinatesToCellName(1, r+1)
		_ = f.SetSheetRow(sheetPosts, cell, &row)
	}
	var buf bytes.Buffer
	if err := f.Write(&buf); err != nil {
		t.Fatal(err)
	}
	wb, err := ParseWorkbook(bytes.NewReader(buf.Bytes()))
	if err != nil {
		t.Fatalf("ParseWorkbook: %v", err)
	}
	if len(wb.Posts) != 4 {
		t.Fatalf("got %d posts, want 4", len(wb.Posts))
	}
	wantModes := []string{"auto_schedule", "now", "now", "local_drip"}
	for i, want := range wantModes {
		if wb.Posts[i].Mode != want {
			t.Errorf("row %s mode = %q, want %q", wb.Posts[i].RowID, wb.Posts[i].Mode, want)
		}
	}
}

func TestScheduledPostRoutingAndGracefulFallback(t *testing.T) {
	_, runner, v, q, api, _ := newContentTestEnv(t)
	prof := v.ActiveProfile()
	due := time.Now().Add(2 * time.Hour).UTC().Format(time.RFC3339)

	// 1. Root text / up to 20 photos / MP4 video use native SchedulePost.
	twentyPhotos := make([]string, 20)
	for i := range twentyPhotos {
		twentyPhotos[i] = "m_photo_0000000000" + string(rune('a'+i))
	}
	for _, tc := range []struct {
		name string
		row  PostRow
	}{
		{"root_text", PostRow{RowID: "nat_text", AccountKey: "acc01", PostType: "text", Text: "hello", ScheduledAt: due, Mode: "auto_schedule"}},
		{"twenty_photos", PostRow{RowID: "nat_20", AccountKey: "acc01", PostType: "media", Text: "20 pics", MediaIDs: twentyPhotos, ScheduledAt: due, Mode: "auto_schedule"}},
		{"mp4_video", PostRow{RowID: "nat_vid", AccountKey: "acc01", PostType: "video", Text: "clip", MediaIDs: []string{"m_vid_123456789012"}, ScheduledAt: due, Mode: "auto_schedule"}},
	} {
		t.Run(tc.name, func(t *testing.T) {
			before := api.schedulePostCalls.Load()
			row := tc.row
			status, _, err := runner.syncPost(context.Background(), prof, &row, "")
			if err != nil || status != "scheduled" {
				t.Fatalf("syncPost(%s): status=%q err=%v, want scheduled", tc.name, status, err)
			}
			if api.schedulePostCalls.Load() != before+1 {
				t.Fatalf("expected native SchedulePost call for %s", tc.name)
			}
		})
	}

	// 2. GIF file or HasGIF flag routes directly to local drip queue (never calls SchedulePost).
	before := api.schedulePostCalls.Load()
	gifRow := PostRow{
		RowID:       "gif_file_row",
		AccountKey:  "acc01",
		PostType:    "media", // even if post_type is "media", .gif filename must be detected!
		Text:        "animated",
		MediaFiles:  []string{"funny.GIF"},
		ScheduledAt: due,
		Mode:        "auto_schedule",
	}
	status, _, err := runner.syncPost(context.Background(), prof, &gifRow, "")
	if err != nil || status != "queued" {
		t.Fatalf("gif file row: status=%q err=%v, want queued", status, err)
	}
	if api.schedulePostCalls.Load() != before {
		t.Fatalf("GIF file should not call native SchedulePost")
	}

	gifUploadRow := PostRow{
		RowID:       "gif_upload_row",
		AccountKey:  "acc01",
		PostType:    "text",
		Text:        "uploaded gif",
		MediaIDs:    []string{"m_gif_123456789012"},
		HasGIF:      true,
		ScheduledAt: due,
		Mode:        "auto_schedule",
	}
	status, _, err = runner.syncPost(context.Background(), prof, &gifUploadRow, "")
	if err != nil || status != "queued" {
		t.Fatalf("gif upload row: status=%q err=%v, want queued", status, err)
	}
	if api.schedulePostCalls.Load() != before {
		t.Fatalf("HasGIF upload should not call native SchedulePost")
	}

	// 3. Graceful fallback when SchedulePost returns FEATURE_DISABLED(scheduled_posts), LIMIT_REACHED, or GIF rejection.
	fallbacks := []struct {
		name string
		err  error
	}{
		{
			name: "feature_disabled_scheduled_posts",
			err:  apierr.ToConnect(apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_FEATURE_DISABLED, "scheduled_posts disabled").WithMeta("feature", "scheduled_posts")),
		},
		{
			name: "subscription_required_scheduled_posts",
			err:  apierr.ToConnect(apierr.SubscriptionRequired("scheduled_posts")),
		},
		{
			name: "limit_reached",
			err:  apierr.ToConnect(apierr.New(connect.CodeResourceExhausted, commonv1.ErrorReason_ERROR_REASON_LIMIT_REACHED, "too many scheduled posts")),
		},
		{
			name: "gif_rejected_by_server",
			err:  apierr.ToConnect(apierr.Validation("media_ids", "a GIF can't be scheduled")),
		},
	}
	for _, fb := range fallbacks {
		t.Run("fallback_"+fb.name, func(t *testing.T) {
			api.onSchedulePost = func(_ *postsv1.SchedulePostRequest) (*postsv1.SchedulePostResponse, error) {
				return nil, fb.err
			}
			t.Cleanup(func() { api.onSchedulePost = nil })

			row := PostRow{
				RowID:       "fb_" + fb.name,
				AccountKey:  "acc01",
				PostType:    "text",
				Text:        "fallback " + fb.name,
				ScheduledAt: due,
				Mode:        "auto_schedule",
			}
			st, msg, err := runner.syncPost(context.Background(), prof, &row, "")
			if err != nil || st != "queued" {
				t.Fatalf("fallback %s: status=%q msg=%q err=%v, want queued", fb.name, st, msg, err)
			}
			if !strings.Contains(strings.ToLower(msg), "fallback") {
				t.Errorf("fallback %s message = %q, expected fallback explanation", fb.name, msg)
			}
		})
	}

	// 4. Non-fallback errors (UNAUTHENTICATED and FEATURE_DISABLED for non-scheduled_posts flags like media/posts)
	// are NOT swallowed into the drip queue.
	nonFallbacks := []struct {
		name string
		err  error
	}{
		{
			name: "unauthenticated",
			err:  connect.NewError(connect.CodeUnauthenticated, errors.New("bad token")),
		},
		{
			name: "feature_disabled_media",
			err:  apierr.ToConnect(apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_FEATURE_DISABLED, "media disabled").WithMeta("feature", "media")),
		},
		{
			name: "subscription_required_other",
			err:  apierr.ToConnect(apierr.SubscriptionRequired("articles")),
		},
		{
			name: "feature_disabled_posts",
			err:  apierr.ToConnect(apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_FEATURE_DISABLED, "posts disabled").WithMeta("feature", "posts")),
		},
		{
			name: "feature_disabled_no_meta",
			err:  apierr.ToConnect(apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_FEATURE_DISABLED, "unknown feature disabled")),
		},
	}
	for _, nf := range nonFallbacks {
		t.Run("no_fallback_"+nf.name, func(t *testing.T) {
			api.onSchedulePost = func(_ *postsv1.SchedulePostRequest) (*postsv1.SchedulePostResponse, error) {
				return nil, nf.err
			}
			t.Cleanup(func() { api.onSchedulePost = nil })
			errRow := PostRow{RowID: "no_fb_" + nf.name, AccountKey: "acc01", PostType: "text", Text: "must fail", ScheduledAt: due, Mode: "auto_schedule"}
			if _, _, err := runner.syncPost(context.Background(), prof, &errRow, ""); err == nil {
				t.Fatalf("expected %s SchedulePost error to propagate instead of falling back", nf.name)
			}
		})
	}

	// Verify queued items were persisted in the drip queue.
	_, items := q.Snapshot(EnvEmulator)
	if len(items) < 5 {
		t.Fatalf("expected at least 5 fallback/GIF items in drip queue, got %d", len(items))
	}
}

func TestOverdueQueueVisibilityAcrossEnvsAndMediaOrphanExpiryWarnings(t *testing.T) {
	srv, v, q, h := newTestServer(t)
	now := time.Now().UTC()
	// Pretend the app started 10 minutes ago so an item due 1 hour ago clearly reflects "app was closed".
	srv.startedAt = now.Add(-10 * time.Minute)

	// Active env is emulator; pause acc_paused in emulator.
	if err := v.UpsertAccount(EnvEmulator, VaultAccount{AccountKey: "acc_paused", Email: "p@x.io", Paused: true}); err != nil {
		t.Fatal(err)
	}
	if err := v.UpsertAccount(EnvEmulator, VaultAccount{AccountKey: "acc_ok", Email: "ok@x.io"}); err != nil {
		t.Fatal(err)
	}
	if err := v.UpsertAccount(EnvDev, VaultAccount{AccountKey: "acc_dev", Email: "d@x.io"}); err != nil {
		t.Fatal(err)
	}
	if err := v.UpsertAccount(EnvProd, VaultAccount{AccountKey: "acc_prod", Email: "pr@x.io"}); err != nil {
		t.Fatal(err)
	}

	// 1. Overdue in emulator due before app start (app was closed + account paused).
	_, err := q.Enqueue(QueueItem{
		ID:          "q_emu_closed_paused",
		Env:         EnvEmulator,
		Kind:        "post",
		AccountKey:  "acc_paused",
		Summary:     "paused & closed",
		DueAt:       now.Add(-1 * time.Hour),
		PostPayload: &PostRow{RowID: "r1", AccountKey: "acc_paused", Text: "paused"},
	})
	if err != nil {
		t.Fatal(err)
	}
	// 2. Overdue in dev (another environment active).
	_, err = q.Enqueue(QueueItem{
		ID:          "q_dev_other_env",
		Env:         EnvDev,
		Kind:        "post",
		AccountKey:  "acc_dev",
		Summary:     "dev item",
		DueAt:       now.Add(-2 * time.Minute),
		PostPayload: &PostRow{RowID: "r2", AccountKey: "acc_dev", Text: "dev"},
	})
	if err != nil {
		t.Fatal(err)
	}
	// 3. Overdue in prod (prod locked + another environment active + app was closed).
	_, err = q.Enqueue(QueueItem{
		ID:          "q_prod_locked",
		Env:         EnvProd,
		Kind:        "post",
		AccountKey:  "acc_prod",
		Summary:     "prod item",
		DueAt:       now.Add(-2 * time.Hour),
		PostPayload: &PostRow{RowID: "r3", AccountKey: "acc_prod", Text: "prod"},
	})
	if err != nil {
		t.Fatal(err)
	}
	// 4. Pending future item with pre-uploaded media uploaded 6.5 days ago (close to 7-day orphan expiry).
	nearExpiryUpload := now.Add(-(6*24*time.Hour + 12*time.Hour))
	_, err = q.Enqueue(QueueItem{
		ID:              "q_media_soon",
		Env:             EnvEmulator,
		Kind:            "post",
		AccountKey:      "acc_ok",
		Summary:         "soon expiring photo",
		DueAt:           now.Add(4 * time.Hour),
		MediaUploadedAt: &nearExpiryUpload,
		PostPayload:     &PostRow{RowID: "r4", AccountKey: "acc_ok", Text: "soon", MediaIDs: []string{"m_soon_123456789012"}},
	})
	if err != nil {
		t.Fatal(err)
	}
	// 5. Pending item with pre-uploaded article cover uploaded 8 days ago (already past 7-day orphan expiry).
	expiredUpload := now.Add(-8 * 24 * time.Hour)
	_, err = q.Enqueue(QueueItem{
		ID:              "q_media_expired",
		Env:             EnvProd,
		Kind:            "article",
		AccountKey:      "acc_prod",
		Summary:         "expired cover article",
		DueAt:           now.Add(2 * time.Hour),
		MediaUploadedAt: &expiredUpload,
		ArticleData:     &ArticleRow{RowID: "r5", AccountKey: "acc_prod", Title: "Art", CoverMediaID: "m_exp_1234567890123"},
	})
	if err != nil {
		t.Fatal(err)
	}
	// 6. Pending future item with fresh pre-uploaded media (uploaded 10 mins ago, due in 1 hour) -> should NOT warn!
	freshUpload := now.Add(-10 * time.Minute)
	_, err = q.Enqueue(QueueItem{
		ID:              "q_media_fresh",
		Env:             EnvEmulator,
		Kind:            "post",
		AccountKey:      "acc_ok",
		Summary:         "fresh photo",
		DueAt:           now.Add(1 * time.Hour),
		MediaUploadedAt: &freshUpload,
		PostPayload:     &PostRow{RowID: "r6", AccountKey: "acc_ok", Text: "fresh", MediaIDs: []string{"m_fresh_12345678901"}},
	})
	if err != nil {
		t.Fatal(err)
	}

	// Pause the drip queue too so "queue paused" also appears in overdue reasons.
	if err := q.SetPaused(true); err != nil {
		t.Fatal(err)
	}

	// Check GET /api/state surfaces overdue items across ALL envs with reasons + expiring media warnings.
	rec := getJSON(t, h, "/api/state")
	if rec.Code != http.StatusOK {
		t.Fatalf("GET /api/state: %d %s", rec.Code, rec.Body.String())
	}
	var st struct {
		OverdueQueue  []OverdueQueueItem     `json:"overdueQueue"`
		ExpiringMedia []ExpiringMediaWarning `json:"expiringMedia"`
	}
	if err := json.Unmarshal(rec.Body.Bytes(), &st); err != nil {
		t.Fatal(err)
	}
	if len(st.OverdueQueue) != 3 {
		t.Fatalf("overdueQueue len = %d, want 3: %+v", len(st.OverdueQueue), st.OverdueQueue)
	}
	byID := map[string]OverdueQueueItem{}
	for _, it := range st.OverdueQueue {
		byID[it.ID] = it
	}
	assertHasReasons := func(id string, want ...string) {
		t.Helper()
		it, ok := byID[id]
		if !ok {
			t.Fatalf("missing overdue item %s", id)
		}
		joined := strings.Join(it.Reasons, " | ")
		for _, w := range want {
			if !strings.Contains(joined, w) {
				t.Errorf("overdue item %s reasons = %v, missing %q", id, it.Reasons, w)
			}
		}
	}
	assertHasReasons("q_emu_closed_paused", "app was closed", "queue paused", "account paused")
	assertHasReasons("q_dev_other_env", "another environment active", "queue paused")
	assertHasReasons("q_prod_locked", "app was closed", "prod locked", "another environment active", "queue paused")

	if len(st.ExpiringMedia) != 2 {
		t.Fatalf("expiringMedia len = %d, want 2 (soon + expired, excluding fresh): %+v", len(st.ExpiringMedia), st.ExpiringMedia)
	}
	expByID := map[string]ExpiringMediaWarning{}
	for _, w := range st.ExpiringMedia {
		expByID[w.ID] = w
	}
	if w, ok := expByID["q_media_soon"]; !ok || w.Expired {
		t.Errorf("expected q_media_soon warning with Expired=false, got %+v", w)
	}
	if w, ok := expByID["q_media_expired"]; !ok || !w.Expired {
		t.Errorf("expected q_media_expired warning with Expired=true, got %+v", w)
	}

	// Check GET /api/queue?all=1 decorates items with overdue & media expiry fields.
	qRec := getJSON(t, h, "/api/queue?all=1")
	if qRec.Code != http.StatusOK {
		t.Fatalf("GET /api/queue?all=1: %d %s", qRec.Code, qRec.Body.String())
	}
	var qResp struct {
		Items []QueueItemView `json:"items"`
	}
	if err := json.Unmarshal(qRec.Body.Bytes(), &qResp); err != nil {
		t.Fatal(err)
	}
	if len(qResp.Items) != 6 {
		t.Fatalf("GET /api/queue?all=1 items len = %d, want 6", len(qResp.Items))
	}
	viewByID := map[string]QueueItemView{}
	for _, it := range qResp.Items {
		viewByID[it.ID] = it
	}
	if !viewByID["q_prod_locked"].Overdue || !strings.Contains(viewByID["q_prod_locked"].OverdueReason, "prod locked") {
		t.Errorf("queue view for q_prod_locked missing overdue reason: %+v", viewByID["q_prod_locked"])
	}
	if !viewByID["q_media_expired"].MediaExpired || !viewByID["q_media_expired"].MediaExpiring {
		t.Errorf("queue view for q_media_expired missing media expiry flags: %+v", viewByID["q_media_expired"])
	}
	if viewByID["q_media_fresh"].MediaExpiring || viewByID["q_media_fresh"].MediaExpired {
		t.Errorf("queue view for q_media_fresh should not warn: %+v", viewByID["q_media_fresh"])
	}
}

func TestQuickComposerTracksMediaUploadTimeAndGIFAndUIAlerts(t *testing.T) {
	srv, _, _, q, api, h := newContentTestEnv(t)
	uploadedAt := time.Now().UTC().Add(-2 * time.Hour).Truncate(time.Second)
	srv.recordMediaUpload("m_gif_tracked_0001", uploadedMediaMeta{UploadedAt: uploadedAt, IsGIF: true})

	due := time.Now().UTC().Add(3 * time.Hour).Format(time.RFC3339)
	rec := postJSON(t, h, "/api/compose/post", `{
		"clientId": "gif-tracked-1",
		"accountKey": "acc01",
		"postType": "text",
		"text": "scheduled gif from composer",
		"mediaIds": ["m_gif_tracked_0001"],
		"scheduledAt": "`+due+`",
		"mode": "auto_schedule"
	}`)
	if rec.Code != http.StatusOK || !strings.Contains(rec.Body.String(), `"status":"queued"`) {
		t.Fatalf("expected tracked GIF to route to drip queue: %d %s", rec.Code, rec.Body.String())
	}
	if api.schedulePostCalls.Load() != 0 {
		t.Fatalf("tracked GIF should not call native SchedulePost, got %d calls", api.schedulePostCalls.Load())
	}
	_, items := q.Snapshot(EnvEmulator)
	if len(items) != 1 || items[0].MediaUploadedAt == nil || !items[0].MediaUploadedAt.Equal(uploadedAt) {
		t.Fatalf("expected queued item to preserve server-tracked MediaUploadedAt %v, got %+v", uploadedAt, items)
	}

	htmlBytes, err := webAssets.ReadFile("web/index.html")
	if err != nil {
		t.Fatal(err)
	}
	html := string(htmlBytes)
	for _, marker := range []string{`id="queueAlertBanner"`, `id="chkQueueAllEnvs"`} {
		if !strings.Contains(html, marker) {
			t.Errorf("web/index.html missing %s", marker)
		}
	}
}

// A row that is already in the queue keeps its time. Syncing it again with another one says so, instead of naming a time the
// post will not go out at.
func TestSyncNamesTheTimeAQueuedRowRunsAt(t *testing.T) {
	srv, v, q, _ := newTestServer(t)
	prof := v.ActiveProfile()
	first := time.Now().Add(48 * time.Hour).UTC().Truncate(time.Second)
	later := first.Add(24 * time.Hour)
	sync := func(due time.Time) (string, string) {
		t.Helper()
		_, post, err := srv.runner.syncPost(context.Background(), prof, &PostRow{RowID: "p1", AccountKey: "acc01", Text: "x", PostType: "text", Mode: "local_drip", ScheduledAt: due.Format(time.RFC3339)}, "")
		if err != nil {
			t.Fatal(err)
		}
		_, article, err := srv.runner.syncArticle(context.Background(), prof, &ArticleRow{RowID: "a1", AccountKey: "acc01", Title: "x", ScheduledAt: due.Format(time.RFC3339)}, "")
		if err != nil {
			t.Fatal(err)
		}
		return post, article
	}
	sync(first)
	post, article := sync(later)
	for name, msg := range map[string]string{"post": post, "article": article} {
		if !strings.Contains(msg, first.Format(time.RFC3339)) || strings.Contains(msg, later.Format(time.RFC3339)) || !strings.Contains(msg, "already queued") {
			t.Errorf("%s: %q, want the queued time %s", name, msg, first.Format(time.RFC3339))
		}
	}
	if _, items := q.Snapshot(""); len(items) != 2 {
		t.Fatalf("queue holds %d items, want 2", len(items))
	}
}
