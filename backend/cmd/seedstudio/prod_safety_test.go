package main

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync"
	"sync/atomic"
	"testing"

	"connectrpc.com/connect"

	communitiesv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/communities/v1"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/communities/v1/communitiesv1connect"
	listsv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/lists/v1"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/lists/v1/listsv1connect"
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
		plan.Counts.Skipped != 2 || plan.Counts.TotalRows != 6 {
		t.Fatalf("unexpected plan counts: %+v", plan.Counts)
	}
	// 1 new account (3) + 1 new community (1) + 1 new list (1) + 1 post (1) + 1 article (2) + 1 interaction (1) = 9
	if plan.EstimatedAPICalls != 9 {
		t.Fatalf("EstimatedAPICalls = %d, want 9", plan.EstimatedAPICalls)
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

	// Fresh plan for an empty-row subset succeeds once, then token is consumed (single-use).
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

func TestSyncRowCapDefaultAndTypedConfirmation(t *testing.T) {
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
	if got := api.createPostCalls.Load(); got != DefaultMaxRows {
		t.Fatalf("CreatePost calls = %d, want default cap %d", got, DefaultMaxRows)
	}
	capMentioned := false
	for _, e := range events {
		if strings.Contains(e.Message, "row cap") {
			capMentioned = true
		}
	}
	if !capMentioned {
		t.Fatal("expected a sync event noting the per-run row cap stopped the run")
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
	if rec := postJSON(t, h, "/api/excel/sync", `{"posts":true,"maxRows":120}`); rec.Code != http.StatusBadRequest {
		t.Fatalf("raise cap without confirmation: got %d %s, want 400", rec.Code, rec.Body.String())
	}
	if rec := postJSON(t, h, "/api/excel/sync", `{"posts":true,"maxRows":120,"maxRowsConfirm":"100"}`); rec.Code != http.StatusBadRequest {
		t.Fatalf("raise cap with wrong confirmation: got %d %s, want 400", rec.Code, rec.Body.String())
	}
	if rec := postJSON(t, h, "/api/excel/sync", `{"posts":true,"maxRows":120,"maxRowsConfirm":"120"}`); rec.Code != http.StatusAccepted {
		t.Fatalf("raise cap with typed confirmation: got %d %s, want 202", rec.Code, rec.Body.String())
	}
	waitForSync(t, srv)
	// Lowering cap below 50 needs no extra confirmation.
	if rec := postJSON(t, h, "/api/excel/sync", `{"posts":true,"maxRows":10}`); rec.Code != http.StatusAccepted {
		t.Fatalf("lower cap below 50: got %d %s, want 202", rec.Code, rec.Body.String())
	}
	waitForSync(t, srv)

	// Negative cap is rejected.
	if rec := postJSON(t, h, "/api/excel/sync", `{"posts":true,"maxRows":-5}`); rec.Code != http.StatusBadRequest {
		t.Fatalf("negative cap: got %d %s, want 400", rec.Code, rec.Body.String())
	}

	// PlanSync reports WillHitCap and caps EstimatedAPICalls at PlannedRows.
	bigWB := &Workbook{}
	for i := range 60 {
		bigWB.Posts = append(bigWB.Posts, PostRow{RowNum: i + 2, RowID: fmt.Sprintf("big_%02d", i), AccountKey: "acc01", Text: "x"})
	}
	plan := runner.PlanSync(prof, bigWB, SyncOptions{Posts: true})
	if !plan.WillHitCap || plan.MaxRows != DefaultMaxRows || plan.PlannedRows != DefaultMaxRows ||
		plan.Counts.TotalRows != 60 || plan.EstimatedAPICalls != DefaultMaxRows {
		t.Fatalf("unexpected cap plan: %+v", plan)
	}
}

func TestUnchangedExistingRowsSkippedAndAPICallsEstimated(t *testing.T) {
	_, runner, v, _, api, _ := newContentTestEnv(t)
	prof := v.ActiveProfile()

	// Seed an already-synced account (ProfilePending=false), community (with hash), and list (with hash).
	if err := v.UpsertAccount(EnvEmulator, VaultAccount{
		AccountKey:  "acc01",
		Email:       "a@example.com",
		Password:    "pw",
		UID:         "u1",
		Handle:      "acc01",
		DisplayName: "Account One",
		Niche:       "Tech",
	}); err != nil {
		t.Fatal(err)
	}
	comm := CommunityRow{
		RowNum:        2,
		CommunityKey:  "comm_ai",
		Name:          "AI Builders",
		Description:   "Building with AI",
		Visibility:    "PUBLIC",
		OwnerKey:      "acc01",
		ModeratorKeys: []string{"acc02"},
		MemberKeys:    []string{"acc02", "acc03", "acc04", "acc05", "acc06"},
	}
	if err := v.SetCommunityID(EnvEmulator, comm.CommunityKey, "comm-id-1"); err != nil {
		t.Fatal(err)
	}
	if err := v.SetCommunitySyncHash(EnvEmulator, comm.CommunityKey, communityRowHash(&comm)); err != nil {
		t.Fatal(err)
	}
	list := ListRow{
		RowNum:     2,
		ListKey:    "list_ai",
		OwnerKey:   "acc01",
		Name:       "AI List",
		MemberKeys: []string{"acc02", "acc03", "acc04"},
	}
	if err := v.SetListID(EnvEmulator, list.ListKey, "list-id-1"); err != nil {
		t.Fatal(err)
	}
	if err := v.SetListSyncHash(EnvEmulator, list.ListKey, listRowHash(&list)); err != nil {
		t.Fatal(err)
	}

	wb := &Workbook{
		Accounts: []AccountRow{
			{RowNum: 2, AccountKey: "acc01", Email: "a@example.com", Handle: "acc01", DisplayName: "Account One", Niche: "Tech", Enabled: true},
		},
		Communities: []CommunityRow{comm},
		Lists:       []ListRow{list},
		Posts: []PostRow{
			{RowNum: 2, RowID: "post_only_new", AccountKey: "acc01", PostType: "text", Text: "fresh post", Mode: "now"},
		},
	}

	// All 3 unchanged rows are skipped and cost 0 toward the row cap; only the 1 new post counts!
	plan := runner.PlanSync(prof, wb, SyncOptions{Accounts: true, Communities: true, Lists: true, Posts: true, MaxRows: 1})
	if plan.Counts.Accounts != 0 || plan.Counts.Communities != 0 || plan.Counts.Lists != 0 ||
		plan.Counts.Posts != 1 || plan.Counts.Skipped != 3 || plan.Counts.TotalRows != 1 ||
		plan.WillHitCap || plan.EstimatedAPICalls != 1 {
		t.Fatalf("unchanged rows should be skipped: %+v", plan)
	}

	// Running with MaxRows=1 skips all 3 unchanged rows without touching the cap, and publishes the 1 new post!
	runner.SyncWorkbook(context.Background(), prof, wb, SyncOptions{Accounts: true, Communities: true, Lists: true, Posts: true, MaxRows: 1}, nil)
	if got := api.createPostCalls.Load(); got != 1 {
		t.Fatalf("CreatePost calls = %d, want 1 (unchanged rows must not consume cap)", got)
	}
	if wb.Accounts[0].UID != "u1" || wb.Communities[0].CommunityID != "comm-id-1" || wb.Lists[0].ListID != "list-id-1" {
		t.Fatalf("skipped rows lost existing IDs: acc=%q comm=%q list=%q", wb.Accounts[0].UID, wb.Communities[0].CommunityID, wb.Lists[0].ListID)
	}

	// Editing a community (adding a member), editing a list (adding a member), or ticking OverwriteProfiles
	// causes PlanSync to include them again with accurate API call estimates.
	wb.Communities[0].MemberKeys = append(wb.Communities[0].MemberKeys, "acc07")
	wb.Lists[0].MemberKeys = append(wb.Lists[0].MemberKeys, "acc05")
	wb.Accounts[0].Bio = "Updated bio"
	planEdited := runner.PlanSync(prof, wb, SyncOptions{
		Accounts:          true,
		Communities:       true,
		Lists:             true,
		OverwriteProfiles: true,
	})
	// Account (overwrite with bio): 3 + 1 = 4 calls
	// Existing community with 6 unique non-owner members + 1 mod: 6 + 1 = 7 calls
	// Existing list with 4 members: 4 calls
	// Total = 15 estimated API calls across 3 rows.
	if planEdited.Counts.Accounts != 1 || planEdited.Counts.Communities != 1 || planEdited.Counts.Lists != 1 ||
		planEdited.Counts.TotalRows != 3 || planEdited.EstimatedAPICalls != 15 {
		t.Fatalf("edited rows plan = %+v, want 3 rows and 15 estimated API calls", planEdited)
	}

	// A brand-new community with 5 members + 2 mods + 1 avatar estimates: 1 (create) + 3 (avatar upload+update) + 5 (joins) + 2 (mods) = 11 calls.
	newCommPlan := runner.PlanSync(prof, &Workbook{
		Communities: []CommunityRow{{
			RowNum:        2,
			CommunityKey:  "comm_brand_new",
			Name:          "New Comm",
			OwnerKey:      "acc01",
			AvatarFile:    "avatar.jpg",
			ModeratorKeys: []string{"acc02", "acc03"},
			MemberKeys:    []string{"acc02", "acc03", "acc04", "acc05", "acc06"},
		}},
	}, SyncOptions{Communities: true})
	if newCommPlan.Counts.Communities != 1 || newCommPlan.EstimatedAPICalls != 11 {
		t.Fatalf("new community estimate = %+v, want 1 row and 11 estimated API calls", newCommPlan)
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
		`id="syncMaxRows"`,
		`id="syncMaxRowsConfirm"`,
	} {
		if !strings.Contains(html, id) {
			t.Errorf("web/index.html missing %s", id)
		}
	}
	jsBytes, err := webAssets.ReadFile("web/app.js")
	if err != nil {
		t.Fatalf("read web/app.js: %v", err)
	}
	if !strings.Contains(string(jsBytes), "Estimated API calls") || !strings.Contains(string(jsBytes), "estimatedApiCalls") {
		t.Errorf("web/app.js missing Estimated API calls display in prod sync dialog")
	}
}

type fakeCommunityListAPI struct {
	communitiesv1connect.UnimplementedCommunityServiceHandler
	listsv1connect.UnimplementedListServiceHandler

	srv *httptest.Server

	createCommunityCalls atomic.Int32
	joinCommunityCalls   atomic.Int32
	setMemberRoleCalls   atomic.Int32
	createListCalls      atomic.Int32
	addListMemberCalls   atomic.Int32

	mu               sync.Mutex
	setMemberRoleErr error
	addedListMembers []string
	appointedMods    []string
}

func newFakeCommunityListAPI(t *testing.T) *fakeCommunityListAPI {
	t.Helper()
	f := &fakeCommunityListAPI{}
	mux := http.NewServeMux()
	cPath, cHandler := communitiesv1connect.NewCommunityServiceHandler(f)
	mux.Handle(cPath, cHandler)
	lPath, lHandler := listsv1connect.NewListServiceHandler(f)
	mux.Handle(lPath, lHandler)
	f.srv = httptest.NewServer(mux)
	t.Cleanup(f.srv.Close)
	return f
}

func (f *fakeCommunityListAPI) CreateCommunity(_ context.Context, req *connect.Request[communitiesv1.CreateCommunityRequest]) (*connect.Response[communitiesv1.CreateCommunityResponse], error) {
	n := f.createCommunityCalls.Add(1)
	return connect.NewResponse(&communitiesv1.CreateCommunityResponse{
		Community: &communitiesv1.Community{CommunityId: fmt.Sprintf("comm_%d", n), Name: req.Msg.GetName()},
	}), nil
}

func (f *fakeCommunityListAPI) JoinCommunity(_ context.Context, req *connect.Request[communitiesv1.JoinCommunityRequest]) (*connect.Response[communitiesv1.JoinCommunityResponse], error) {
	f.joinCommunityCalls.Add(1)
	return connect.NewResponse(&communitiesv1.JoinCommunityResponse{
		Community: &communitiesv1.Community{CommunityId: req.Msg.GetCommunityId()},
	}), nil
}

func (f *fakeCommunityListAPI) SetMemberRole(_ context.Context, req *connect.Request[communitiesv1.SetMemberRoleRequest]) (*connect.Response[communitiesv1.SetMemberRoleResponse], error) {
	f.setMemberRoleCalls.Add(1)
	f.mu.Lock()
	err := f.setMemberRoleErr
	if err == nil {
		f.appointedMods = append(f.appointedMods, req.Msg.GetUserId())
	}
	f.mu.Unlock()
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&communitiesv1.SetMemberRoleResponse{}), nil
}

func (f *fakeCommunityListAPI) CreateList(_ context.Context, req *connect.Request[listsv1.CreateListRequest]) (*connect.Response[listsv1.CreateListResponse], error) {
	n := f.createListCalls.Add(1)
	return connect.NewResponse(&listsv1.CreateListResponse{
		List: &listsv1.ListInfo{ListId: fmt.Sprintf("list_%d", n), Name: req.Msg.GetName()},
	}), nil
}

func (f *fakeCommunityListAPI) AddListMember(_ context.Context, req *connect.Request[listsv1.AddListMemberRequest]) (*connect.Response[listsv1.AddListMemberResponse], error) {
	f.addListMemberCalls.Add(1)
	f.mu.Lock()
	f.addedListMembers = append(f.addedListMembers, req.Msg.GetUserId())
	f.mu.Unlock()
	return connect.NewResponse(&listsv1.AddListMemberResponse{
		List: &listsv1.ListInfo{ListId: req.Msg.GetListId()},
	}), nil
}

func newCommunityListTestEnv(t *testing.T) (*Runner, *Vault, *fakeFirebase, *fakeCommunityListAPI) {
	t.Helper()
	fb := newFakeFirebase(t)
	fb.addUser("u1", "a@example.com", "pw")
	fb.addUser("u2", "b@example.com", "pw")
	v := newEmulatorVault(t, fb)
	api := newFakeCommunityListAPI(t)

	_, profiles, _ := v.Profiles()
	emu := profiles[EnvEmulator]
	emu.APIURL = api.srv.URL
	emu.PaceMillis = 0
	if err := v.SetEnv(EnvEmulator, &emu, ""); err != nil {
		t.Fatal(err)
	}
	seedVaultAccount(t, v, "u1", "pw")
	if err := v.UpsertAccount(EnvEmulator, VaultAccount{
		AccountKey: "acc02",
		Email:      "b@example.com",
		Password:   "pw",
		UID:        "u2",
		Handle:     "acc02",
	}); err != nil {
		t.Fatal(err)
	}

	q, err := OpenDripQueue(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	auth := NewAuthManager(v)
	return NewRunner(v, auth, q), v, fb, api
}

func TestSyncCommunityPartialFailureClearsHashAndRetries(t *testing.T) {
	runner, v, _, api := newCommunityListTestEnv(t)
	prof := v.ActiveProfile()

	api.mu.Lock()
	api.setMemberRoleErr = connect.NewError(connect.CodeInternal, errors.New("mod role RPC failed"))
	api.mu.Unlock()

	wb := &Workbook{
		Communities: []CommunityRow{{
			RowNum:        2,
			CommunityKey:  "comm_ai",
			Name:          "AI Builders",
			Visibility:    "PUBLIC",
			OwnerKey:      "acc01",
			ModeratorKeys: []string{"acc02"},
			MemberKeys:    []string{"acc02"},
		}},
	}

	var events []SyncEvent
	runner.SyncWorkbook(context.Background(), prof, wb, SyncOptions{Communities: true}, func(e SyncEvent) {
		events = append(events, e)
	})

	if wb.Communities[0].Status != "error" || !strings.Contains(wb.Communities[0].LastError, "SetMemberRole acc02 failed") {
		t.Fatalf("expected error mentioning SetMemberRole acc02, got status=%q err=%q", wb.Communities[0].Status, wb.Communities[0].LastError)
	}
	if v.GetCommunityID(EnvEmulator, "comm_ai") != "comm_1" {
		t.Fatalf("CommunityID = %q, want comm_1 saved for retry", v.GetCommunityID(EnvEmulator, "comm_ai"))
	}
	if got := v.GetCommunitySyncHash(EnvEmulator, "comm_ai"); got != "" {
		t.Fatalf("CommunitySyncHash = %q, want empty on SetMemberRole failure", got)
	}
	// PlanSync must still plan the community because its hash was not stored.
	if plan := runner.PlanSync(prof, wb, SyncOptions{Communities: true}); plan.Counts.Communities != 1 || plan.Counts.Skipped != 0 {
		t.Fatalf("PlanSync after partial failure = %+v, want 1 community planned", plan)
	}

	// Fix SetMemberRole and retry: must NOT duplicate CreateCommunity, must appoint acc02, and store hash.
	api.mu.Lock()
	api.setMemberRoleErr = nil
	api.mu.Unlock()

	runner.SyncWorkbook(context.Background(), prof, wb, SyncOptions{Communities: true}, nil)
	if wb.Communities[0].Status != "active" || wb.Communities[0].LastError != "" {
		t.Fatalf("retry status=%q err=%q, want active with no error", wb.Communities[0].Status, wb.Communities[0].LastError)
	}
	if got := api.createCommunityCalls.Load(); got != 1 {
		t.Fatalf("CreateCommunity calls = %d, want 1 (must reuse comm_1 on retry)", got)
	}
	if got := v.GetCommunitySyncHash(EnvEmulator, "comm_ai"); got != communityRowHash(&wb.Communities[0]) {
		t.Fatalf("CommunitySyncHash after clean retry = %q, want %q", got, communityRowHash(&wb.Communities[0]))
	}
	api.mu.Lock()
	mods := append([]string(nil), api.appointedMods...)
	api.mu.Unlock()
	if len(mods) != 1 || mods[0] != "u2" {
		t.Fatalf("appointedMods = %v, want [u2]", mods)
	}

	// Third run skips unchanged community without making any RPCs.
	beforeJoin := api.joinCommunityCalls.Load()
	beforeRole := api.setMemberRoleCalls.Load()
	if plan := runner.PlanSync(prof, wb, SyncOptions{Communities: true}); plan.Counts.Communities != 0 || plan.Counts.Skipped != 1 {
		t.Fatalf("PlanSync after clean sync = %+v, want 0 communities / 1 skipped", plan)
	}
	runner.SyncWorkbook(context.Background(), prof, wb, SyncOptions{Communities: true}, nil)
	if api.joinCommunityCalls.Load() != beforeJoin || api.setMemberRoleCalls.Load() != beforeRole {
		t.Fatalf("expected unchanged community to skip without RPCs")
	}
	if len(events) == 0 {
		t.Fatal("expected sync events to be emitted")
	}
}

func TestSyncListUnprovisionedMemberLeavesHashUnsetAndRetries(t *testing.T) {
	runner, v, fb, api := newCommunityListTestEnv(t)
	prof := v.ActiveProfile()

	// acc03 is not provisioned in the vault yet.
	wb := &Workbook{
		Lists: []ListRow{{
			RowNum:     2,
			ListKey:    "list_ai",
			OwnerKey:   "acc01",
			Name:       "AI Accounts",
			MemberKeys: []string{"acc02", "acc03"},
		}},
	}

	runner.SyncWorkbook(context.Background(), prof, wb, SyncOptions{Lists: true}, nil)

	if wb.Lists[0].Status != "error" || !strings.Contains(wb.Lists[0].LastError, "member acc03 skipped") {
		t.Fatalf("expected error mentioning skipped acc03, got status=%q err=%q", wb.Lists[0].Status, wb.Lists[0].LastError)
	}
	if v.GetListID(EnvEmulator, "list_ai") != "list_1" {
		t.Fatalf("ListID = %q, want list_1 saved for retry", v.GetListID(EnvEmulator, "list_ai"))
	}
	if got := v.GetListSyncHash(EnvEmulator, "list_ai"); got != "" {
		t.Fatalf("ListSyncHash = %q, want empty when a member was skipped", got)
	}
	// PlanSync must still plan the list so the next sync retries.
	if plan := runner.PlanSync(prof, wb, SyncOptions{Lists: true}); plan.Counts.Lists != 1 || plan.Counts.Skipped != 0 {
		t.Fatalf("PlanSync with unprovisioned member = %+v, want 1 list planned", plan)
	}

	// Provision acc03 and re-run without changing the list row.
	fb.addUser("u3", "c@example.com", "pw")
	if err := v.UpsertAccount(EnvEmulator, VaultAccount{
		AccountKey: "acc03",
		Email:      "c@example.com",
		Password:   "pw",
		UID:        "u3",
		Handle:     "acc03",
	}); err != nil {
		t.Fatal(err)
	}

	runner.SyncWorkbook(context.Background(), prof, wb, SyncOptions{Lists: true}, nil)
	if wb.Lists[0].Status != "active" || wb.Lists[0].LastError != "" {
		t.Fatalf("retry status=%q err=%q, want active with no error", wb.Lists[0].Status, wb.Lists[0].LastError)
	}
	if got := api.createListCalls.Load(); got != 1 {
		t.Fatalf("CreateList calls = %d, want 1 (must reuse list_1 on retry)", got)
	}
	if got := v.GetListSyncHash(EnvEmulator, "list_ai"); got != listRowHash(&wb.Lists[0]) {
		t.Fatalf("ListSyncHash after provisioning acc03 = %q, want %q", got, listRowHash(&wb.Lists[0]))
	}
	api.mu.Lock()
	added := append([]string(nil), api.addedListMembers...)
	api.mu.Unlock()
	foundU3 := false
	for _, uid := range added {
		if uid == "u3" {
			foundU3 = true
		}
	}
	if !foundU3 {
		t.Fatalf("expected u3 to be added on retry, added=%v", added)
	}

	// Third run skips unchanged list cleanly with zero AddListMember calls.
	beforeAdd := api.addListMemberCalls.Load()
	if plan := runner.PlanSync(prof, wb, SyncOptions{Lists: true}); plan.Counts.Lists != 0 || plan.Counts.Skipped != 1 {
		t.Fatalf("PlanSync after complete list sync = %+v, want 0 lists / 1 skipped", plan)
	}
	runner.SyncWorkbook(context.Background(), prof, wb, SyncOptions{Lists: true}, nil)
	if api.addListMemberCalls.Load() != beforeAdd {
		t.Fatalf("expected unchanged list to skip without RPCs")
	}
}
