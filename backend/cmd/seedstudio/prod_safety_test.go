package main

import (
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"strings"
	"testing"
)

func TestProdLockEndpointLocksProdAgain(t *testing.T) {
	srv, v, _, h := newTestServer(t)
	if err := v.SetEnv(EnvProd, nil, ""); err != nil {
		t.Fatal(err)
	}
	if rec := postJSON(t, h, "/api/prod/confirm", `{"projectId":"dzeroth-prod"}`); rec.Code != http.StatusOK {
		t.Fatalf("confirm prod: %d %s", rec.Code, rec.Body.String())
	}
	if !srv.prodUnlocked(v.ActiveProfile()) {
		t.Fatal("expected prod unlocked after confirm")
	}

	rec := postJSON(t, h, "/api/prod/lock", `{}`)
	if rec.Code != http.StatusOK || !strings.Contains(rec.Body.String(), `"prodUnlocked":false`) {
		t.Fatalf("lock prod: %d %s", rec.Code, rec.Body.String())
	}
	if srv.prodUnlocked(v.ActiveProfile()) {
		t.Fatal("expected prod locked after /api/prod/lock")
	}
	if rec := postJSON(t, h, "/api/compose/post", `{"accountKey":"acc01","text":"hi"}`); rec.Code != http.StatusForbidden {
		t.Fatalf("write after lock: got %d, want 403", rec.Code)
	}
}

func TestProdSyncRequiresConfirmedPlanToken(t *testing.T) {
	srv, v, _, h := newTestServer(t)
	if err := v.SetEnv(EnvProd, nil, ""); err != nil {
		t.Fatal(err)
	}
	if err := v.SetPostID(EnvProd, "p_done", "1111111111111111111"); err != nil {
		t.Fatal(err)
	}
	srv.mu.Lock()
	srv.lastWorkbook = &Workbook{
		Accounts: []AccountRow{
			{RowNum: 2, AccountKey: "acc01", Email: "a@x.io", Handle: "aaa", DisplayName: "A", Enabled: true},
			{RowNum: 3, AccountKey: "acc02", Email: "b@x.io", Handle: "bbb", DisplayName: "B", Enabled: false},
		},
		Communities: []CommunityRow{
			{RowNum: 2, CommunityKey: "c1", Name: "Comm", OwnerKey: "acc01"},
		},
		Lists: []ListRow{
			{RowNum: 2, ListKey: "l1", OwnerKey: "acc01", Name: "List"},
		},
		Posts: []PostRow{
			{RowNum: 2, RowID: "p_done", AccountKey: "acc01", Text: "already pub"},
			{RowNum: 3, RowID: "p_new", AccountKey: "acc01", Text: "new post"},
		},
		Articles: []ArticleRow{
			{RowNum: 2, RowID: "a_new", AccountKey: "acc01", Title: "Title", BodyMarkdown: "Body"},
		},
		Interactions: []InteractionRow{
			{RowNum: 2, RowID: "i1", ActorKey: "acc01", Action: "like", TargetKeyOrID: "p_new"},
		},
	}
	srv.mu.Unlock()

	// Locked prod rejects plan too.
	if rec := postJSON(t, h, "/api/excel/sync/plan", `{"accounts":true,"posts":true}`); rec.Code != http.StatusForbidden {
		t.Fatalf("locked prod plan: got %d, want 403", rec.Code)
	}

	// Unlock prod.
	if rec := postJSON(t, h, "/api/prod/confirm", `{"projectId":"dzeroth-prod"}`); rec.Code != http.StatusOK {
		t.Fatalf("confirm prod: %d %s", rec.Code, rec.Body.String())
	}

	// Real prod sync without planToken is rejected.
	if rec := postJSON(t, h, "/api/excel/sync", `{"posts":true}`); rec.Code != http.StatusBadRequest {
		t.Fatalf("prod sync without planToken: got %d %s, want 400", rec.Code, rec.Body.String())
	}
	// Real prod sync with fake planToken is rejected.
	if rec := postJSON(t, h, "/api/excel/sync", `{"posts":true,"planToken":"bogus"}`); rec.Code != http.StatusBadRequest {
		t.Fatalf("prod sync with bogus planToken: got %d %s, want 400", rec.Code, rec.Body.String())
	}
	// Dry run in prod still succeeds without planToken.
	if rec := postJSON(t, h, "/api/excel/sync", `{"posts":true,"dryRun":true}`); rec.Code != http.StatusAccepted {
		t.Fatalf("prod dryRun: got %d %s, want 202", rec.Code, rec.Body.String())
	}
	waitForSync(t, srv)

	// Generate a dry-run plan across all tabs and check its counts.
	planRec := postJSON(t, h, "/api/excel/sync/plan",
		`{"accounts":true,"communities":true,"lists":true,"posts":true,"articles":true,"interactions":true}`)
	if planRec.Code != http.StatusOK {
		t.Fatalf("plan: %d %s", planRec.Code, planRec.Body.String())
	}
	var plan SyncPlan
	if err := json.Unmarshal(planRec.Body.Bytes(), &plan); err != nil {
		t.Fatal(err)
	}
	if plan.Token == "" || plan.Env != EnvProd || plan.ProjectID != "dzeroth-prod" {
		t.Fatalf("unexpected plan header: %+v", plan)
	}
	if plan.Counts.Accounts != 1 || plan.Counts.Communities != 1 || plan.Counts.Lists != 1 ||
		plan.Counts.Posts != 1 || plan.Counts.Articles != 1 || plan.Counts.Interactions != 1 ||
		plan.Counts.Skipped != 2 || plan.Counts.TotalWrites != 6 {
		t.Fatalf("unexpected plan counts: %+v", plan.Counts)
	}

	// Plan token cannot be used for different options (e.g., turning off interactions or enabling overwriteProfiles).
	if rec := postJSON(t, h, "/api/excel/sync",
		fmt.Sprintf(`{"accounts":true,"posts":true,"planToken":%q}`, plan.Token)); rec.Code != http.StatusBadRequest {
		t.Fatalf("mismatched plan options: got %d %s, want 400", rec.Code, rec.Body.String())
	}

	// Locking prod invalidates the pending plan token.
	_ = postJSON(t, h, "/api/prod/lock", `{}`)
	_ = postJSON(t, h, "/api/prod/confirm", `{"projectId":"dzeroth-prod"}`)
	if rec := postJSON(t, h, "/api/excel/sync",
		fmt.Sprintf(`{"accounts":true,"communities":true,"lists":true,"posts":true,"articles":true,"interactions":true,"planToken":%q}`, plan.Token)); rec.Code != http.StatusBadRequest {
		t.Fatalf("stale plan token after relock: got %d %s, want 400", rec.Code, rec.Body.String())
	}

	// Fresh plan for an empty-write subset succeeds once, then token is consumed (single-use).
	srv.mu.Lock()
	srv.lastWorkbook = &Workbook{Posts: []PostRow{{RowNum: 2, RowID: "p_done", AccountKey: "acc01", Text: "already pub"}}}
	srv.mu.Unlock()
	planRec2 := postJSON(t, h, "/api/excel/sync/plan", `{"posts":true}`)
	var plan2 SyncPlan
	if err := json.Unmarshal(planRec2.Body.Bytes(), &plan2); err != nil {
		t.Fatal(err)
	}
	if rec := postJSON(t, h, "/api/excel/sync", fmt.Sprintf(`{"posts":true,"planToken":%q}`, plan2.Token)); rec.Code != http.StatusAccepted {
		t.Fatalf("valid prod sync with planToken: got %d %s, want 202", rec.Code, rec.Body.String())
	}
	waitForSync(t, srv)
	if rec := postJSON(t, h, "/api/excel/sync", fmt.Sprintf(`{"posts":true,"planToken":%q}`, plan2.Token)); rec.Code != http.StatusBadRequest {
		t.Fatalf("reused planToken: got %d %s, want 400", rec.Code, rec.Body.String())
	}
}

func TestSyncWriteCapDefaultAndTypedConfirmation(t *testing.T) {
	srv, runner, v, _, api, h := newContentTestEnv(t)
	prof := v.ActiveProfile()

	// Pre-populate 10 skipped posts in the vault + 55 new posts in the workbook.
	wb := &Workbook{}
	for i := range 10 {
		id := fmt.Sprintf("p_skip_%02d", i)
		if err := v.SetPostID(EnvEmulator, id, fmt.Sprintf("90000000000000000%02d", i)); err != nil {
			t.Fatal(err)
		}
		wb.Posts = append(wb.Posts, PostRow{RowNum: i + 2, RowID: id, AccountKey: "acc01", PostType: "text", Text: "skip", Mode: "now"})
	}
	for i := range 55 {
		wb.Posts = append(wb.Posts, PostRow{RowNum: i + 12, RowID: fmt.Sprintf("p_new_%02d", i), AccountKey: "acc01", PostType: "text", Text: "new", Mode: "now"})
	}

	// Default cap (50): skips 10 (not counted against cap!), publishes exactly 50, stops cleanly with 5 left untouched.
	var events []SyncEvent
	runner.SyncWorkbook(context.Background(), prof, wb, SyncOptions{Posts: true}, func(e SyncEvent) {
		events = append(events, e)
	})
	if got := api.createPostCalls.Load(); got != DefaultMaxWrites {
		t.Fatalf("CreatePost calls = %d, want default cap %d", got, DefaultMaxWrites)
	}
	capMentioned := false
	for _, e := range events {
		if strings.Contains(e.Message, "write cap") {
			capMentioned = true
		}
	}
	if !capMentioned {
		t.Fatal("expected a sync event noting the per-run write cap stopped the run")
	}
	// Remaining 5 rows still have empty Status.
	for i := 60; i < 65; i++ {
		if wb.Posts[i].Status != "" {
			t.Fatalf("row %d past cap had status %q, want empty", i, wb.Posts[i].Status)
		}
	}

	// Re-running publishes the remaining 5 rows cleanly.
	runner.SyncWorkbook(context.Background(), prof, wb, SyncOptions{Posts: true}, nil)
	if got := api.createPostCalls.Load(); got != 55 {
		t.Fatalf("after second run CreatePost calls = %d, want 55", got)
	}

	// Raising cap above 50 via HTTP requires typed confirmation matching the new cap number.
	srv.mu.Lock()
	srv.lastWorkbook = &Workbook{}
	srv.mu.Unlock()
	if rec := postJSON(t, h, "/api/excel/sync", `{"posts":true,"maxWrites":120}`); rec.Code != http.StatusBadRequest {
		t.Fatalf("raise cap without confirmation: got %d %s, want 400", rec.Code, rec.Body.String())
	}
	if rec := postJSON(t, h, "/api/excel/sync", `{"posts":true,"maxWrites":120,"maxWritesConfirm":"100"}`); rec.Code != http.StatusBadRequest {
		t.Fatalf("raise cap with wrong confirmation: got %d %s, want 400", rec.Code, rec.Body.String())
	}
	if rec := postJSON(t, h, "/api/excel/sync", `{"posts":true,"maxWrites":120,"maxWritesConfirm":"120"}`); rec.Code != http.StatusAccepted {
		t.Fatalf("raise cap with typed confirmation: got %d %s, want 202", rec.Code, rec.Body.String())
	}
	waitForSync(t, srv)
	// Lowering cap below 50 needs no extra confirmation.
	if rec := postJSON(t, h, "/api/excel/sync", `{"posts":true,"maxWrites":10}`); rec.Code != http.StatusAccepted {
		t.Fatalf("lower cap below 50: got %d %s, want 202", rec.Code, rec.Body.String())
	}
	waitForSync(t, srv)

	// Negative cap is rejected.
	if rec := postJSON(t, h, "/api/excel/sync", `{"posts":true,"maxWrites":-5}`); rec.Code != http.StatusBadRequest {
		t.Fatalf("negative cap: got %d %s, want 400", rec.Code, rec.Body.String())
	}

	// PlanSync reports WillHitCap accurately when writes exceed cap.
	bigWB := &Workbook{}
	for i := range 60 {
		bigWB.Posts = append(bigWB.Posts, PostRow{RowNum: i + 2, RowID: fmt.Sprintf("big_%02d", i), AccountKey: "acc01", Text: "x"})
	}
	plan := runner.PlanSync(prof, bigWB, SyncOptions{Posts: true})
	if !plan.WillHitCap || plan.MaxWrites != DefaultMaxWrites || plan.PlannedWrites != DefaultMaxWrites || plan.Counts.TotalWrites != 60 {
		t.Fatalf("unexpected cap plan: %+v", plan)
	}
}

func TestProdSafetyUIContainsBannerDialogAndCapControls(t *testing.T) {
	htmlBytes, err := webAssets.ReadFile("web/index.html")
	if err != nil {
		t.Fatalf("read web/index.html: %v", err)
	}
	html := string(htmlBytes)
	for _, id := range []string{
		`id="prodUnlockedBanner"`,
		`id="btnLockProd"`,
		`<dialog id="prodSyncDialog"`,
		`id="btnConfirmProdSync"`,
		`id="syncMaxWrites"`,
		`id="syncMaxWritesConfirm"`,
	} {
		if !strings.Contains(html, id) {
			t.Errorf("web/index.html missing %s", id)
		}
	}
}
