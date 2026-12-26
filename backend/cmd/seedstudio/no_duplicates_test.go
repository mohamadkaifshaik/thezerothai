package main

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"regexp"
	"strings"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"connectrpc.com/connect"

	articlesv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/articles/v1"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/articles/v1/articlesv1connect"
	postsv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/posts/v1"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/posts/v1/postsv1connect"
)

// fakeContentAPI implements PostService and ArticleService for duplicate-prevention tests.
type fakeContentAPI struct {
	postsv1connect.UnimplementedPostServiceHandler
	articlesv1connect.UnimplementedArticleServiceHandler

	srv *httptest.Server

	createPostCalls   atomic.Int32
	schedulePostCalls atomic.Int32
	saveArticleCalls  atomic.Int32
	pubArticleCalls   atomic.Int32

	mu                sync.Mutex
	savedArticleIDs   []string
	createPostErr     error
	saveArticleErr    error
	publishArticleErr error
	getArticleResp    *articlesv1.Article
	onSchedulePost    func(*postsv1.SchedulePostRequest) (*postsv1.SchedulePostResponse, error)
	// gate, when non-nil, pauses the first CreatePost/PublishArticle call until closed so concurrent
	// requests overlap in flight.
	onFirstCall chan struct{}
	releaseGate chan struct{}
	gateOnce    sync.Once
}

func newFakeContentAPI(t *testing.T) *fakeContentAPI {
	t.Helper()
	f := &fakeContentAPI{}
	mux := http.NewServeMux()
	pPath, pHandler := postsv1connect.NewPostServiceHandler(f)
	mux.Handle(pPath, pHandler)
	aPath, aHandler := articlesv1connect.NewArticleServiceHandler(f)
	mux.Handle(aPath, aHandler)
	f.srv = httptest.NewServer(mux)
	t.Cleanup(f.srv.Close)
	return f
}

func (f *fakeContentAPI) waitGate() {
	if f.releaseGate == nil {
		return
	}
	f.gateOnce.Do(func() {
		if f.onFirstCall != nil {
			close(f.onFirstCall)
		}
		<-f.releaseGate
	})
}

func (f *fakeContentAPI) CreatePost(_ context.Context, _ *connect.Request[postsv1.CreatePostRequest]) (*connect.Response[postsv1.CreatePostResponse], error) {
	f.waitGate()
	f.mu.Lock()
	injectedErr := f.createPostErr
	f.mu.Unlock()
	if injectedErr != nil {
		return nil, injectedErr
	}
	n := f.createPostCalls.Add(1)
	id := "100000000000000000" + string(rune('0'+n%10))
	return connect.NewResponse(&postsv1.CreatePostResponse{
		Post: &postsv1.PostView{Post: &postsv1.Post{PostId: id}},
	}), nil
}

func (f *fakeContentAPI) SchedulePost(_ context.Context, req *connect.Request[postsv1.SchedulePostRequest]) (*connect.Response[postsv1.SchedulePostResponse], error) {
	f.waitGate()
	f.mu.Lock()
	cb := f.onSchedulePost
	f.mu.Unlock()
	if cb != nil {
		resp, err := cb(req.Msg)
		if err != nil {
			return nil, err
		}
		return connect.NewResponse(resp), nil
	}
	n := f.schedulePostCalls.Add(1)
	id := "sched_" + string(rune('0'+n%10))
	return connect.NewResponse(&postsv1.SchedulePostResponse{
		ScheduledPost: &postsv1.ScheduledPost{ScheduledId: id},
	}), nil
}

var reValidArticleID = regexp.MustCompile(`^[A-Za-z0-9_-]{16,64}$`)

func (f *fakeContentAPI) GetArticle(_ context.Context, _ *connect.Request[articlesv1.GetArticleRequest]) (*connect.Response[articlesv1.GetArticleResponse], error) {
	f.mu.Lock()
	art := f.getArticleResp
	f.mu.Unlock()
	if art == nil {
		return nil, connect.NewError(connect.CodeNotFound, errors.New("article not found"))
	}
	return connect.NewResponse(&articlesv1.GetArticleResponse{Article: art}), nil
}

func (f *fakeContentAPI) SaveArticle(_ context.Context, req *connect.Request[articlesv1.SaveArticleRequest]) (*connect.Response[articlesv1.SaveArticleResponse], error) {
	f.saveArticleCalls.Add(1)
	f.mu.Lock()
	injectedErr := f.saveArticleErr
	f.mu.Unlock()
	if injectedErr != nil {
		return nil, injectedErr
	}
	art := req.Msg.GetArticle()
	if art == nil || !reValidArticleID.MatchString(art.GetArticleId()) {
		return nil, connect.NewError(connect.CodeInvalidArgument, errTestInvalidArticleID)
	}
	f.mu.Lock()
	f.savedArticleIDs = append(f.savedArticleIDs, art.GetArticleId())
	f.mu.Unlock()
	return connect.NewResponse(&articlesv1.SaveArticleResponse{
		Article: &articlesv1.Article{
			ArticleId: art.GetArticleId(),
			Revision:  req.Msg.GetExpectedRevision() + 1,
			Title:     art.GetTitle(),
			BodyJson:  art.GetBodyJson(),
		},
	}), nil
}

func (f *fakeContentAPI) PublishArticle(_ context.Context, req *connect.Request[articlesv1.PublishArticleRequest]) (*connect.Response[articlesv1.PublishArticleResponse], error) {
	f.waitGate()
	f.mu.Lock()
	injectedErr := f.publishArticleErr
	f.mu.Unlock()
	if injectedErr != nil {
		return nil, injectedErr
	}
	n := f.pubArticleCalls.Add(1)
	postID := "200000000000000000" + string(rune('0'+n%10))
	return connect.NewResponse(&articlesv1.PublishArticleResponse{
		Article: &articlesv1.Article{
			ArticleId: req.Msg.GetArticleId(),
			Revision:  req.Msg.GetExpectedRevision(),
			PostId:    postID,
		},
		Post: &postsv1.PostView{Post: &postsv1.Post{PostId: postID}},
	}), nil
}

var errTestInvalidArticleID = connect.NewError(connect.CodeInvalidArgument, nil)

func newContentTestEnv(t *testing.T) (*Server, *Runner, *Vault, *DripQueue, *fakeContentAPI, http.Handler) {
	t.Helper()
	fb := newFakeFirebase(t)
	fb.addUser("u1", "a@example.com", "pw")
	v := newEmulatorVault(t, fb)
	api := newFakeContentAPI(t)

	_, profiles, _ := v.Profiles()
	emu := profiles[EnvEmulator]
	emu.APIURL = api.srv.URL
	emu.PaceMillis = 0
	if err := v.SetEnv(EnvEmulator, &emu, ""); err != nil {
		t.Fatal(err)
	}
	seedVaultAccount(t, v, "u1", "pw")

	q, err := OpenDripQueue(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	auth := NewAuthManager(v)
	runner := NewRunner(v, auth, q)
	srv := NewServer(v, auth, q, runner)
	return srv, runner, v, q, api, authedHandler{Handler: srv.Handler(), token: srv.SessionToken()}
}

func TestVaultTracksArticlesAndScheduledPosts(t *testing.T) {
	dir := t.TempDir()
	v, err := OpenVault(dir)
	if err != nil {
		t.Fatal(err)
	}
	if err := v.SetArticleID(EnvEmulator, "art_01", "art_abcdef0123456789"); err != nil {
		t.Fatal(err)
	}
	if err := v.SetScheduledPostID(EnvEmulator, "post_01", "sched_123"); err != nil {
		t.Fatal(err)
	}
	if got := v.GetArticleID(EnvEmulator, "art_01"); got != "art_abcdef0123456789" {
		t.Fatalf("GetArticleID = %q", got)
	}
	if got := v.GetArticleID(EnvDev, "art_01"); got != "" {
		t.Fatalf("GetArticleID other env = %q, want empty", got)
	}
	if got := v.GetScheduledPostID(EnvEmulator, "post_01"); got != "sched_123" {
		t.Fatalf("GetScheduledPostID = %q", got)
	}
	if got := v.GetScheduledPostID(EnvProd, "post_01"); got != "" {
		t.Fatalf("GetScheduledPostID other env = %q, want empty", got)
	}

	// Reopen persists both maps.
	v2, err := OpenVault(dir)
	if err != nil {
		t.Fatal(err)
	}
	if got := v2.GetArticleID(EnvEmulator, "art_01"); got != "art_abcdef0123456789" {
		t.Fatalf("after reopen GetArticleID = %q", got)
	}
	if got := v2.GetScheduledPostID(EnvEmulator, "post_01"); got != "sched_123" {
		t.Fatalf("after reopen GetScheduledPostID = %q", got)
	}

	// ResetEnv clears scheduledPosts too.
	if err := v2.ResetEnv(EnvEmulator); err != nil {
		t.Fatal(err)
	}
	if got := v2.GetScheduledPostID(EnvEmulator, "post_01"); got != "" {
		t.Fatalf("after ResetEnv GetScheduledPostID = %q, want empty", got)
	}
}

func TestSyncWorkbookSkipsRowsAlreadyInVault(t *testing.T) {
	_, runner, v, _, api, _ := newContentTestEnv(t)
	prof := v.ActiveProfile()

	if err := v.SetPostID(EnvEmulator, "p_pub", "1111111111111111111"); err != nil {
		t.Fatal(err)
	}
	if err := v.SetScheduledPostID(EnvEmulator, "p_sched", "sched_existing"); err != nil {
		t.Fatal(err)
	}
	if err := v.SetArticleID(EnvEmulator, "a_pub", "art_existing_123456"); err != nil {
		t.Fatal(err)
	}
	if err := v.SetPostID(EnvEmulator, "a_pub", "2222222222222222222"); err != nil {
		t.Fatal(err)
	}
	// Another env's record must NOT skip emulator.
	if err := v.SetPostID(EnvDev, "p_new", "3333333333333333333"); err != nil {
		t.Fatal(err)
	}

	makeWB := func() *Workbook {
		return &Workbook{
			Posts: []PostRow{
				{RowNum: 2, RowID: "p_pub", AccountKey: "acc01", PostType: "text", Text: "already pub", Mode: "now"},
				{RowNum: 3, RowID: "p_sched", AccountKey: "acc01", PostType: "text", Text: "already sched", Mode: "auto_schedule", ScheduledAt: time.Now().Add(time.Hour).UTC().Format(time.RFC3339)},
				{RowNum: 4, RowID: "p_new", AccountKey: "acc01", PostType: "text", Text: "fresh post", Mode: "now"},
			},
			Articles: []ArticleRow{
				{RowNum: 2, RowID: "a_pub", AccountKey: "acc01", Title: "Already", BodyMarkdown: "hello"},
				{RowNum: 3, RowID: "a_new", AccountKey: "acc01", Title: "Fresh", BodyMarkdown: "world"},
			},
		}
	}

	// Dry run must report skipped for vault hits and info only for new rows.
	var dryEvents []SyncEvent
	dryWB := makeWB()
	runner.SyncWorkbook(context.Background(), prof, dryWB, SyncOptions{Posts: true, Articles: true, DryRun: true}, func(e SyncEvent) {
		dryEvents = append(dryEvents, e)
	})
	byKey := map[string]SyncEvent{}
	for _, e := range dryEvents {
		byKey[e.Sheet+"/"+e.Key] = e
	}
	if ev := byKey[sheetPosts+"/p_pub"]; ev.Status != "skipped" || !strings.Contains(ev.Message, "already published") {
		t.Fatalf("dry run p_pub = %+v", ev)
	}
	if ev := byKey[sheetPosts+"/p_sched"]; ev.Status != "skipped" || !strings.Contains(ev.Message, "already scheduled") {
		t.Fatalf("dry run p_sched = %+v", ev)
	}
	if ev := byKey[sheetPosts+"/p_new"]; ev.Status != "info" {
		t.Fatalf("dry run p_new = %+v, want info", ev)
	}
	if ev := byKey[sheetArticles+"/a_pub"]; ev.Status != "skipped" || !strings.Contains(ev.Message, "already published") {
		t.Fatalf("dry run a_pub = %+v", ev)
	}
	if ev := byKey[sheetArticles+"/a_new"]; ev.Status != "info" {
		t.Fatalf("dry run a_new = %+v, want info", ev)
	}

	// Real run skips vault hits (0 duplicate API calls) and publishes only new rows.
	realWB := makeWB()
	runner.SyncWorkbook(context.Background(), prof, realWB, SyncOptions{Posts: true, Articles: true}, nil)
	if got := api.createPostCalls.Load(); got != 1 {
		t.Fatalf("CreatePost calls = %d, want 1", got)
	}
	if got := api.schedulePostCalls.Load(); got != 0 {
		t.Fatalf("SchedulePost calls = %d, want 0", got)
	}
	if got := api.saveArticleCalls.Load(); got != 1 || api.pubArticleCalls.Load() != 1 {
		t.Fatalf("article calls = save:%d pub:%d, want 1/1", api.saveArticleCalls.Load(), api.pubArticleCalls.Load())
	}
	if realWB.Posts[0].Status != "already published" || realWB.Posts[0].PostID != "1111111111111111111" {
		t.Fatalf("p_pub row = %+v", realWB.Posts[0])
	}
	if realWB.Posts[1].Status != "already scheduled" || realWB.Posts[1].ScheduledID != "sched_existing" {
		t.Fatalf("p_sched row = %+v", realWB.Posts[1])
	}
	if realWB.Posts[2].Status != "published" || realWB.Posts[2].PostID == "" {
		t.Fatalf("p_new row = %+v", realWB.Posts[2])
	}
	if realWB.Articles[0].Status != "already published" || realWB.Articles[0].ArticleID != "art_existing_123456" {
		t.Fatalf("a_pub row = %+v", realWB.Articles[0])
	}
	if realWB.Articles[1].Status != "published" || !reValidArticleID.MatchString(realWB.Articles[1].ArticleID) {
		t.Fatalf("a_new row = %+v", realWB.Articles[1])
	}

	// Re-running with a fresh un-synced workbook skips EVERYTHING (0 more API calls).
	againWB := makeWB()
	runner.SyncWorkbook(context.Background(), prof, againWB, SyncOptions{Posts: true, Articles: true}, nil)
	if api.createPostCalls.Load() != 1 || api.saveArticleCalls.Load() != 1 || api.pubArticleCalls.Load() != 1 {
		t.Fatalf("second sync made duplicate calls: create=%d save=%d pub=%d",
			api.createPostCalls.Load(), api.saveArticleCalls.Load(), api.pubArticleCalls.Load())
	}
	if againWB.Posts[2].Status != "already published" || againWB.Articles[1].Status != "already published" {
		t.Fatalf("second sync statuses: post=%q article=%q", againWB.Posts[2].Status, againWB.Articles[1].Status)
	}
}

func TestRunnerDirectMethodsCheckVaultBeforeWriting(t *testing.T) {
	_, runner, v, q, api, _ := newContentTestEnv(t)
	prof := v.ActiveProfile()
	future := time.Now().Add(time.Hour).UTC().Format(time.RFC3339)

	// 1. schedulePostNative records scheduled ID and skips on repeat.
	pSched := &PostRow{RowID: "row_sched", AccountKey: "acc01", PostType: "text", Text: "sched", ScheduledAt: future, Mode: "auto_schedule"}
	status, _, err := runner.syncPost(context.Background(), prof, pSched, "")
	if err != nil || status != "scheduled" || pSched.ScheduledID == "" {
		t.Fatalf("first syncPost schedule = %q, %q, %v", status, pSched.ScheduledID, err)
	}
	if got := v.GetScheduledPostID(EnvEmulator, "row_sched"); got != pSched.ScheduledID {
		t.Fatalf("vault scheduled ID = %q, want %q", got, pSched.ScheduledID)
	}
	// Repeating syncPost skips with "already scheduled".
	status, _, err = runner.syncPost(context.Background(), prof, &PostRow{RowID: "row_sched", AccountKey: "acc01", PostType: "text", Text: "sched", ScheduledAt: future, Mode: "auto_schedule"}, "")
	if err != nil || status != "already scheduled" {
		t.Fatalf("second syncPost schedule = %q, %v; want already scheduled", status, err)
	}
	// Calling schedulePostNative directly skips RPC.
	if id, err := runner.schedulePostNative(context.Background(), prof, pSched, "", time.Now().Add(time.Hour)); err != nil || id != pSched.ScheduledID {
		t.Fatalf("direct schedulePostNative = %q, %v", id, err)
	}
	if api.schedulePostCalls.Load() != 1 {
		t.Fatalf("SchedulePost calls = %d, want 1", api.schedulePostCalls.Load())
	}

	// 2. Enqueueing a post/article already in vault is skipped without enqueueing.
	if err := v.SetPostID(EnvEmulator, "row_drip_pub", "1999999999999999999"); err != nil {
		t.Fatal(err)
	}
	status, _, err = runner.syncPost(context.Background(), prof, &PostRow{RowID: "row_drip_pub", AccountKey: "acc01", PostType: "text", Text: "drip", ScheduledAt: future, Mode: "local_drip"}, "")
	if err != nil || status != "already published" {
		t.Fatalf("syncPost local_drip on published row = %q, %v", status, err)
	}
	if err := v.SetArticleID(EnvEmulator, "row_art_pub", "art_existing_abcdef1"); err != nil {
		t.Fatal(err)
	}
	status, _, err = runner.syncArticle(context.Background(), prof, &ArticleRow{RowID: "row_art_pub", AccountKey: "acc01", Title: "T", BodyMarkdown: "x", ScheduledAt: future}, "")
	if err != nil || status != "already published" {
		t.Fatalf("syncArticle scheduled on published row = %q, %v", status, err)
	}
	if _, items := q.Snapshot(EnvEmulator); len(items) != 0 {
		t.Fatalf("already-published rows were enqueued: %+v", items)
	}

	// 3. Direct publishPostNow and publishArticleNow skip RPC when already in vault.
	if got, err := runner.publishPostNow(context.Background(), prof, &PostRow{RowID: "row_drip_pub", AccountKey: "acc01", Text: "x"}, "", nil); err != nil || got != "1999999999999999999" {
		t.Fatalf("direct publishPostNow = %q, %v", got, err)
	}
	if api.createPostCalls.Load() != 0 {
		t.Fatalf("direct publishPostNow called CreatePost %d times", api.createPostCalls.Load())
	}
	if gotArt, _, err := runner.publishArticleNow(context.Background(), prof, &ArticleRow{RowID: "row_art_pub", AccountKey: "acc01", Title: "T", BodyMarkdown: "x"}, "", ""); err != nil || gotArt != "art_existing_abcdef1" {
		t.Fatalf("direct publishArticleNow = %q, %v", gotArt, err)
	}
	if api.saveArticleCalls.Load() != 0 || api.pubArticleCalls.Load() != 0 {
		t.Fatalf("direct publishArticleNow called article RPCs: save=%d pub=%d", api.saveArticleCalls.Load(), api.pubArticleCalls.Load())
	}

	// 4. publishPostNow refuses to call CreatePost if row is already natively scheduled.
	if _, err := runner.publishPostNow(context.Background(), prof, &PostRow{RowID: "row_sched", AccountKey: "acc01", Text: "x"}, "", nil); err == nil {
		t.Fatal("publishPostNow on an already-scheduled row should not call CreatePost")
	}
	if api.createPostCalls.Load() != 0 {
		t.Fatalf("CreatePost called %d times on scheduled row", api.createPostCalls.Load())
	}
}

func TestQuickComposerClientIDDedupeAndConcurrentSerialization(t *testing.T) {
	t.Run("post concurrent double-click and retry", func(t *testing.T) {
		_, _, _, _, api, h := newContentTestEnv(t)
		api.onFirstCall = make(chan struct{})
		api.releaseGate = make(chan struct{})

		body := `{"clientId":"cid-post-1","accountKey":"acc01","postType":"text","text":"hello once"}`
		var wg sync.WaitGroup
		recs := make([]*httptest.ResponseRecorder, 2)
		wg.Add(2)
		go func() {
			defer wg.Done()
			recs[0] = postJSON(t, h, "/api/compose/post", body)
		}()
		// Wait until first request is inside CreatePost, then fire the simultaneous second click.
		<-api.onFirstCall
		go func() {
			defer wg.Done()
			recs[1] = postJSON(t, h, "/api/compose/post", body)
		}()
		// Give the second goroutine a moment to hit the server-side lock, then release the first RPC.
		time.Sleep(30 * time.Millisecond)
		close(api.releaseGate)
		wg.Wait()

		if api.createPostCalls.Load() != 1 {
			t.Fatalf("CreatePost calls = %d, want 1", api.createPostCalls.Load())
		}
		var statuses []string
		var ids []string
		for i, rec := range recs {
			if rec.Code != http.StatusOK {
				t.Fatalf("resp[%d] = %d %s", i, rec.Code, rec.Body.String())
			}
			var got struct {
				Status string `json:"status"`
				PostID string `json:"postId"`
			}
			if err := json.Unmarshal(rec.Body.Bytes(), &got); err != nil {
				t.Fatal(err)
			}
			statuses = append(statuses, got.Status)
			ids = append(ids, got.PostID)
		}
		if ids[0] == "" || ids[0] != ids[1] {
			t.Fatalf("mismatched post IDs: %v", ids)
		}
		gotPair := (statuses[0] == "published" && statuses[1] == "already published") ||
			(statuses[1] == "published" && statuses[0] == "already published")
		if !gotPair {
			t.Fatalf("statuses = %v, want one published and one already published", statuses)
		}

		// Manual retry with the same clientId also returns already published with 0 extra RPCs.
		retryRec := postJSON(t, h, "/api/compose/post", body)
		if retryRec.Code != http.StatusOK || !strings.Contains(retryRec.Body.String(), `"already published"`) {
			t.Fatalf("retry = %d %s", retryRec.Code, retryRec.Body.String())
		}
		if api.createPostCalls.Load() != 1 {
			t.Fatalf("after retry CreatePost calls = %d, want 1", api.createPostCalls.Load())
		}
	})

	t.Run("scheduled post concurrent double-click", func(t *testing.T) {
		_, _, _, _, api, h := newContentTestEnv(t)
		api.onFirstCall = make(chan struct{})
		api.releaseGate = make(chan struct{})

		future := time.Now().Add(time.Hour).UTC().Format(time.RFC3339)
		body := `{"clientId":"cid-sched-1","accountKey":"acc01","postType":"text","text":"sched once","scheduledAt":"` + future + `","mode":"auto_schedule"}`
		var wg sync.WaitGroup
		recs := make([]*httptest.ResponseRecorder, 2)
		wg.Add(2)
		go func() {
			defer wg.Done()
			recs[0] = postJSON(t, h, "/api/compose/post", body)
		}()
		<-api.onFirstCall
		go func() {
			defer wg.Done()
			recs[1] = postJSON(t, h, "/api/compose/post", body)
		}()
		time.Sleep(30 * time.Millisecond)
		close(api.releaseGate)
		wg.Wait()

		if api.schedulePostCalls.Load() != 1 {
			t.Fatalf("SchedulePost calls = %d, want 1", api.schedulePostCalls.Load())
		}
		var statuses, schedIDs []string
		for i, rec := range recs {
			if rec.Code != http.StatusOK {
				t.Fatalf("resp[%d] = %d %s", i, rec.Code, rec.Body.String())
			}
			var got struct {
				Status      string `json:"status"`
				ScheduledID string `json:"scheduledId"`
			}
			if err := json.Unmarshal(rec.Body.Bytes(), &got); err != nil {
				t.Fatal(err)
			}
			statuses = append(statuses, got.Status)
			schedIDs = append(schedIDs, got.ScheduledID)
		}
		if schedIDs[0] == "" || schedIDs[0] != schedIDs[1] {
			t.Fatalf("scheduledIds = %v, want matching", schedIDs)
		}
		gotPair := (statuses[0] == "scheduled" && statuses[1] == "already scheduled") ||
			(statuses[1] == "scheduled" && statuses[0] == "already scheduled")
		if !gotPair {
			t.Fatalf("statuses = %v, want one scheduled and one already scheduled", statuses)
		}
	})

	t.Run("article concurrent double-click and deterministic ArticleId", func(t *testing.T) {
		_, _, _, _, api, h := newContentTestEnv(t)
		api.onFirstCall = make(chan struct{})
		api.releaseGate = make(chan struct{})

		body := `{"clientId":"cid-art-1","accountKey":"acc01","title":"My Essay","bodyMarkdown":"# Hello\n\nBody text"}`
		var wg sync.WaitGroup
		recs := make([]*httptest.ResponseRecorder, 2)
		wg.Add(2)
		go func() {
			defer wg.Done()
			recs[0] = postJSON(t, h, "/api/compose/article", body)
		}()
		<-api.onFirstCall
		go func() {
			defer wg.Done()
			recs[1] = postJSON(t, h, "/api/compose/article", body)
		}()
		time.Sleep(30 * time.Millisecond)
		close(api.releaseGate)
		wg.Wait()

		if api.saveArticleCalls.Load() != 1 || api.pubArticleCalls.Load() != 1 {
			t.Fatalf("article calls = save:%d pub:%d, want 1/1", api.saveArticleCalls.Load(), api.pubArticleCalls.Load())
		}
		var statuses []string
		var artIDs []string
		for i, rec := range recs {
			if rec.Code != http.StatusOK {
				t.Fatalf("resp[%d] = %d %s", i, rec.Code, rec.Body.String())
			}
			var got struct {
				Status    string `json:"status"`
				ArticleID string `json:"articleId"`
			}
			if err := json.Unmarshal(rec.Body.Bytes(), &got); err != nil {
				t.Fatal(err)
			}
			statuses = append(statuses, got.Status)
			artIDs = append(artIDs, got.ArticleID)
		}
		if !reValidArticleID.MatchString(artIDs[0]) || artIDs[0] != artIDs[1] {
			t.Fatalf("articleIds = %v, want matching valid IDs", artIDs)
		}
		gotPair := (statuses[0] == "published" && statuses[1] == "already published") ||
			(statuses[1] == "published" && statuses[0] == "already published")
		if !gotPair {
			t.Fatalf("statuses = %v, want one published and one already published", statuses)
		}
	})
}

func TestResolveMediaPathRejectsLeadingSlashOrBackslash(t *testing.T) {
	root := t.TempDir()
	for _, bad := range []string{"/etc/passwd", `\Windows\win.ini`, `\secret.jpg`} {
		if got, err := resolveMediaPath(root, bad); err == nil {
			t.Errorf("resolveMediaPath(%q) = %q, want error", bad, got)
		}
	}
}

func TestQuickComposerUIRotatesClientIDOnEditOrClientError(t *testing.T) {
	jsBytes, err := webAssets.ReadFile("web/app.js")
	if err != nil {
		t.Fatalf("read web/app.js: %v", err)
	}
	js := string(jsBytes)
	for _, marker := range []string{
		"rotatePostClientIdIfAttempted",
		"rotateArticleClientIdIfAttempted",
		"err.httpStatus = res.status",
		"err.validationError = Boolean(json.validationError)",
		"err.mayHaveCommitted = Boolean(json.mayHaveCommitted) || res.status >= 500",
		"e.validationError === true",
		"postAmbiguousWarning",
		"artAmbiguousWarning",
		"may have already gone through",
	} {
		if !strings.Contains(js, marker) {
			t.Errorf("web/app.js missing %q", marker)
		}
	}
	htmlBytes, err := webAssets.ReadFile("web/index.html")
	if err != nil {
		t.Fatalf("read web/index.html: %v", err)
	}
	html := string(htmlBytes)
	for _, id := range []string{`id="postAmbiguousWarning"`, `id="artAmbiguousWarning"`} {
		if !strings.Contains(html, id) {
			t.Errorf("web/index.html missing %s", id)
		}
	}
}

func TestQuickComposerHTTPStatusDistinguishesValidationFromUpstreamErrors(t *testing.T) {
	_, _, v, _, api, h := newContentTestEnv(t)

	parseErrResp := func(t *testing.T, rec *httptest.ResponseRecorder) (int, bool, bool) {
		t.Helper()
		var body struct {
			Error            string `json:"error"`
			ValidationError  bool   `json:"validationError"`
			MayHaveCommitted bool   `json:"mayHaveCommitted"`
		}
		if err := json.Unmarshal(rec.Body.Bytes(), &body); err != nil {
			t.Fatalf("decode error JSON %q: %v", rec.Body.String(), err)
		}
		if body.Error == "" {
			t.Fatalf("expected non-empty error field in %s", rec.Body.String())
		}
		return rec.Code, body.ValidationError, body.MayHaveCommitted
	}

	// 1. Upstream 5xx / unavailable / internal errors -> 502 Bad Gateway, validationError=false, mayHaveCommitted=true.
	api.mu.Lock()
	api.createPostErr = connect.NewError(connect.CodeUnavailable, context.Canceled)
	api.saveArticleErr = connect.NewError(connect.CodeInternal, context.Canceled)
	api.mu.Unlock()

	code, valErr, mayCommit := parseErrResp(t, postJSON(t, h, "/api/compose/post", `{"clientId":"cid-up-1","accountKey":"acc01","text":"hi"}`))
	if code != http.StatusBadGateway || valErr || !mayCommit {
		t.Fatalf("upstream Unavailable CreatePost = (%d, validationError=%v, mayHaveCommitted=%v), want (502, false, true)", code, valErr, mayCommit)
	}
	code, valErr, mayCommit = parseErrResp(t, postJSON(t, h, "/api/compose/article", `{"clientId":"cid-art-up-1","accountKey":"acc01","title":"T","bodyMarkdown":"body"}`))
	if code != http.StatusBadGateway || valErr || !mayCommit {
		t.Fatalf("upstream Internal SaveArticle = (%d, validationError=%v, mayHaveCommitted=%v), want (502, false, true)", code, valErr, mayCommit)
	}

	// 2. Upstream timeout -> 504 Gateway Timeout, validationError=false, mayHaveCommitted=true.
	api.mu.Lock()
	api.createPostErr = connect.NewError(connect.CodeDeadlineExceeded, context.DeadlineExceeded)
	api.mu.Unlock()
	code, valErr, mayCommit = parseErrResp(t, postJSON(t, h, "/api/compose/post", `{"clientId":"cid-to-1","accountKey":"acc01","text":"hi"}`))
	if code != http.StatusGatewayTimeout || valErr || !mayCommit {
		t.Fatalf("upstream DeadlineExceeded CreatePost = (%d, validationError=%v, mayHaveCommitted=%v), want (504, false, true)", code, valErr, mayCommit)
	}

	// 3. Explicit upstream validation rejection -> 400 Bad Request, validationError=true, mayHaveCommitted=false.
	api.mu.Lock()
	api.createPostErr = connect.NewError(connect.CodeInvalidArgument, errTestInvalidArticleID)
	api.mu.Unlock()
	code, valErr, mayCommit = parseErrResp(t, postJSON(t, h, "/api/compose/post", `{"clientId":"cid-val-1","accountKey":"acc01","text":"too long"}`))
	if code != http.StatusBadRequest || !valErr || mayCommit {
		t.Fatalf("upstream InvalidArgument CreatePost = (%d, validationError=%v, mayHaveCommitted=%v), want (400, true, false)", code, valErr, mayCommit)
	}

	// 4. ArticleService FailedPrecondition ("article publication is in progress or complete") on either
	// SaveArticle or PublishArticle -> 409 Conflict, validationError=false, mayHaveCommitted=true so the UI
	// keeps the same clientId and never creates a duplicate article on retry.
	lockedErr := connect.NewError(connect.CodeFailedPrecondition, errors.New("article publication is in progress or complete"))
	api.mu.Lock()
	api.saveArticleErr = lockedErr
	api.publishArticleErr = nil
	api.getArticleResp = nil
	api.mu.Unlock()
	code, valErr, mayCommit = parseErrResp(t, postJSON(t, h, "/api/compose/article", `{"clientId":"cid-art-locked-1","accountKey":"acc01","title":"T","bodyMarkdown":"body"}`))
	if code != http.StatusConflict || valErr || !mayCommit {
		t.Fatalf("locked SaveArticle = (%d, validationError=%v, mayHaveCommitted=%v), want (409, false, true)", code, valErr, mayCommit)
	}

	api.mu.Lock()
	api.saveArticleErr = nil
	api.publishArticleErr = lockedErr
	api.mu.Unlock()
	code, valErr, mayCommit = parseErrResp(t, postJSON(t, h, "/api/compose/article", `{"clientId":"cid-art-locked-2","accountKey":"acc01","title":"T","bodyMarkdown":"body"}`))
	if code != http.StatusConflict || valErr || !mayCommit {
		t.Fatalf("locked PublishArticle = (%d, validationError=%v, mayHaveCommitted=%v), want (409, false, true)", code, valErr, mayCommit)
	}

	// 4b. When SaveArticle returns locked() because a prior PublishArticle already froze the deterministic
	// draft (rev 1, no postId yet), retrying with the same clientId falls through to idempotent PublishArticle
	// and recovers cleanly without creating a second article.
	recArtID := deterministicArticleID(EnvEmulator, "quick_art_cid-art-recover")
	api.mu.Lock()
	api.saveArticleErr = lockedErr
	api.publishArticleErr = nil
	api.getArticleResp = &articlesv1.Article{ArticleId: recArtID, Revision: 1, Title: "T"}
	api.mu.Unlock()
	rec := postJSON(t, h, "/api/compose/article", `{"clientId":"cid-art-recover","accountKey":"acc01","title":"T","bodyMarkdown":"body"}`)
	if rec.Code != http.StatusOK {
		t.Fatalf("locked-draft recovery = %d %s, want 200", rec.Code, rec.Body.String())
	}
	if got := v.GetArticleID(EnvEmulator, "quick_art_cid-art-recover"); got != recArtID {
		t.Fatalf("vault articleId after recovery = %q, want %q", got, recArtID)
	}

	// 4c. Other FailedPrecondition errors (e.g., draft limit / feature disabled) also keep validationError=false
	// (400, mayHaveCommitted=false) so clientId is never rotated unexpectedly.
	api.mu.Lock()
	api.saveArticleErr = nil
	api.publishArticleErr = nil
	api.getArticleResp = nil
	api.createPostErr = connect.NewError(connect.CodeFailedPrecondition, errors.New("feature disabled"))
	api.mu.Unlock()
	code, valErr, mayCommit = parseErrResp(t, postJSON(t, h, "/api/compose/post", `{"clientId":"cid-fp-1","accountKey":"acc01","text":"hi"}`))
	if code != http.StatusBadRequest || valErr || mayCommit {
		t.Fatalf("generic FailedPrecondition CreatePost = (%d, validationError=%v, mayHaveCommitted=%v), want (400, false, false)", code, valErr, mayCommit)
	}

	// 5. Upstream Unauthenticated -> 400 Bad Request, validationError=false, mayHaveCommitted=false.
	api.mu.Lock()
	api.createPostErr = connect.NewError(connect.CodeUnauthenticated, context.Canceled)
	api.mu.Unlock()
	code, valErr, mayCommit = parseErrResp(t, postJSON(t, h, "/api/compose/post", `{"clientId":"cid-auth-1","accountKey":"acc01","text":"hi"}`))
	if code != http.StatusBadRequest || valErr || mayCommit {
		t.Fatalf("upstream Unauthenticated CreatePost = (%d, validationError=%v, mayHaveCommitted=%v), want (400, false, false)", code, valErr, mayCommit)
	}

	// 6. Seed Studio local validation errors -> 400 Bad Request, validationError=true, mayHaveCommitted=false.
	api.mu.Lock()
	api.createPostErr = nil
	api.saveArticleErr = nil
	api.mu.Unlock()
	code, valErr, mayCommit = parseErrResp(t, postJSON(t, h, "/api/compose/post", `{"clientId":"cid-bad-time","accountKey":"acc01","text":"hi","scheduledAt":"not-a-date"}`))
	if code != http.StatusBadRequest || !valErr || mayCommit {
		t.Fatalf("invalid scheduledAt = (%d, validationError=%v, mayHaveCommitted=%v), want (400, true, false)", code, valErr, mayCommit)
	}
	code, valErr, mayCommit = parseErrResp(t, postJSON(t, h, "/api/compose/post", `{"clientId":"cid-bad-comm","accountKey":"acc01","communityKey":"no_such_comm","text":"hi"}`))
	if code != http.StatusBadRequest || !valErr || mayCommit {
		t.Fatalf("unknown community = (%d, validationError=%v, mayHaveCommitted=%v), want (400, true, false)", code, valErr, mayCommit)
	}

	// 7. Dropped TCP connection after server accepted request -> 502 Bad Gateway, validationError=false, mayHaveCommitted=true!
	dropSrv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		if hj, ok := w.(http.Hijacker); ok {
			if conn, _, err := hj.Hijack(); err == nil {
				_ = conn.Close()
				return
			}
		}
		w.WriteHeader(http.StatusInternalServerError)
	}))
	defer dropSrv.Close()
	_, profiles, _ := v.Profiles()
	emu := profiles[EnvEmulator]
	emu.APIURL = dropSrv.URL
	if err := v.SetEnv(EnvEmulator, &emu, ""); err != nil {
		t.Fatal(err)
	}
	code, valErr, mayCommit = parseErrResp(t, postJSON(t, h, "/api/compose/post", `{"clientId":"cid-drop-1","accountKey":"acc01","text":"reply dropped"}`))
	if code != http.StatusBadGateway || valErr || !mayCommit {
		t.Fatalf("dropped upstream reply CreatePost = (%d, validationError=%v, mayHaveCommitted=%v), want (502, false, true)", code, valErr, mayCommit)
	}
}
