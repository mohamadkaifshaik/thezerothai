//go:build integration

package moderation

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"math/rand/v2"
	"os"
	"reflect"
	"strings"
	"testing"
	"time"

	"cloud.google.com/go/firestore"
	"connectrpc.com/connect"

	"github.com/dzeroth/dzeroth/backend/internal/graph"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/quota"
)

func newTestClient(t *testing.T) *firestore.Client {
	t.Helper()
	if os.Getenv("FIRESTORE_EMULATOR_HOST") == "" {
		t.Skip("FIRESTORE_EMULATOR_HOST not set; run via `make test-int`")
	}
	client, err := firestore.NewClient(context.Background(), fmt.Sprintf("demo-test-%d", rand.Int64()))
	if err != nil {
		t.Fatalf("firestore.NewClient: %v", err)
	}
	t.Cleanup(func() { _ = client.Close() })
	return client
}

func sampleReport(reporterID string, tt TargetType, target, owner string, at time.Time) Report {
	r := Report{
		ID: ReportID(reporterID, tt, target), ReporterID: reporterID, TargetType: tt, TargetID: target,
		TargetOwnerID: owner, Reason: ReasonSpam, Note: "n", Status: StatusOpen, CreatedAt: at.UTC(),
	}
	if tt == TargetPost {
		r.Evidence = &Evidence{Text: "evidence text", AuthorHandle: "bob", PostCreatedAt: at.UTC()}
	}
	return r
}

func quotaReports(t *testing.T, c *firestore.Client, uid string) int64 {
	t.Helper()
	snap, err := c.Collection("quotas").Doc(uid).Get(context.Background())
	if err != nil {
		return 0
	}
	n, _ := snap.DataAt("reports")
	v, _ := n.(int64)
	return v
}

func TestRepo_CreateDuplicateAndQuota(t *testing.T) {
	client := newTestClient(t)
	repo := NewFirestoreRepo(client, quota.New(client))
	now := time.Now()

	ctx := context.Background()
	res, err := repo.Create(ctx, CreateParams{Report: sampleReport("u-rep", TargetPost, pidN(1), "u-bob", now), QuotaLimit: 2})
	if err != nil || res.Existing {
		t.Fatalf("create: res=%+v err=%v", res, err)
	}
	if got := quotaReports(t, client, "u-rep"); got != 1 {
		t.Fatalf("quota reports = %d, want 1", got)
	}

	// A repeat writes nothing and is not charged.
	ctx = context.Background()
	res, err = repo.Create(ctx, CreateParams{Report: sampleReport("u-rep", TargetPost, pidN(1), "u-bob", now), QuotaLimit: 2})
	if err != nil || !res.Existing {
		t.Fatalf("duplicate: res=%+v err=%v", res, err)
	}
	if got := quotaReports(t, client, "u-rep"); got != 1 {
		t.Fatalf("quota after duplicate = %d, want 1", got)
	}

	// Second distinct target uses the last unit; the third is over the limit: no doc.
	if _, err := repo.Create(context.Background(), CreateParams{Report: sampleReport("u-rep", TargetAccount, "u-bob", "u-bob", now), QuotaLimit: 2}); err != nil {
		t.Fatal(err)
	}
	ctx = context.Background()
	third := sampleReport("u-rep", TargetPost, pidN(2), "u-bob", now)
	_, err = repo.Create(ctx, CreateParams{Report: third, QuotaLimit: 2})
	var ae *apierr.Error
	if !errors.As(err, &ae) || ae.Code != connect.CodeResourceExhausted {
		t.Fatalf("over quota: err = %v", err)
	}
	if _, err := client.Collection("reports").Doc(third.ID).Get(context.Background()); err == nil {
		t.Fatal("report written past the quota")
	}
}

// A repost report stores the original's id inside evidence (additive field) and a reopen with plain-post evidence
// replaces the whole map, so the id does not linger.
func TestRepo_RepostEvidenceOriginalPostID(t *testing.T) {
	client := newTestClient(t)
	repo := NewFirestoreRepo(client, quota.New(client))
	t0 := time.Date(2026, 10, 1, 0, 0, 0, 0, time.UTC)
	r := sampleReport("u-rep", TargetPost, pidN(8), "u-bob", t0)
	r.Evidence.OriginalPostID = pidN(3)
	r.Evidence.PollChoices = []string{"Yes", "No"}
	ctx := context.Background()
	if _, err := repo.Create(ctx, CreateParams{Report: r, QuotaLimit: 5}); err != nil {
		t.Fatal(err)
	}
	got, err := repo.Get(context.Background(), r.ID)
	if err != nil || got.Evidence == nil || got.Evidence.OriginalPostID != pidN(3) || got.TargetOwnerID != "u-bob" ||
		!reflect.DeepEqual(got.Evidence.PollChoices, []string{"Yes", "No"}) {
		t.Fatalf("stored = %+v err=%v", got, err)
	}
	if _, err := repo.Resolve(context.Background(), seedModerator(t, repo), r.ID, ResolutionNoAction, "", t0.Add(time.Hour)); err != nil {
		t.Fatal(err)
	}
	again := sampleReport("u-rep", TargetPost, pidN(8), "u-bob", t0.Add(time.Hour))
	if _, err := repo.Create(context.Background(), CreateParams{Report: again, QuotaLimit: 5}); err != nil {
		t.Fatal(err)
	}
	got, err = repo.Get(context.Background(), r.ID)
	if err != nil || got.Evidence == nil || got.Evidence.OriginalPostID != "" {
		t.Fatalf("after reopen = %+v err=%v", got, err)
	}
}

// A reporter who files the same target again after a moderator RESOLVED it reopens the report: status
// OPEN, new reason/note/evidence, original createdAt, no resolution fields and no expireAt (so the TTL cannot delete it under the
// moderator), quota charged, and it is back in the OPEN list.
func TestRepo_ReReportAfterResolvedReopens(t *testing.T) {
	client := newTestClient(t)
	repo := NewFirestoreRepo(client, quota.New(client))
	t0 := time.Date(2026, 10, 1, 0, 0, 0, 0, time.UTC)
	first := sampleReport("u-rep", TargetPost, pidN(7), "u-bob", t0)
	if _, err := repo.Create(context.Background(), CreateParams{Report: first, QuotaLimit: 5}); err != nil {
		t.Fatal(err)
	}
	if _, err := repo.Resolve(context.Background(), seedModerator(t, repo), first.ID, ResolutionNoAction, "fine", t0.Add(time.Hour)); err != nil {
		t.Fatal(err)
	}

	again := sampleReport("u-rep", TargetPost, pidN(7), "u-bob", t0.Add(24*time.Hour))
	again.Reason, again.Note = ReasonHate, "it is worse now"
	again.Evidence.Text, again.Evidence.MediaIDs = "edited evidence", []string{"m1"}
	ctx := context.Background()
	res, err := repo.Create(ctx, CreateParams{Report: again, QuotaLimit: 5})
	if err != nil || res.Existing || !res.Reopened {
		t.Fatalf("re-report: res=%+v err=%v", res, err)
	}
	if got := quotaReports(t, client, "u-rep"); got != 2 {
		t.Fatalf("quota reports = %d, want 2 (reopen is charged)", got)
	}
	got, err := repo.Get(context.Background(), first.ID)
	if err != nil {
		t.Fatal(err)
	}
	if got.Status != StatusOpen || got.Reason != ReasonHate || got.Note != "it is worse now" || got.Resolution != "" ||
		!got.ResolvedAt.IsZero() || !got.ExpireAt.IsZero() || got.ResolutionNote != "" || !got.CreatedAt.Equal(first.CreatedAt) {
		t.Fatalf("reopened report = %+v", got)
	}
	if got.Evidence == nil || got.Evidence.Text != "edited evidence" || len(got.Evidence.MediaIDs) != 1 {
		t.Fatalf("evidence = %+v", got.Evidence)
	}
	snap, _ := client.Collection("reports").Doc(first.ID).Get(context.Background())
	if _, err := snap.DataAt("expireAt"); err == nil {
		t.Fatal("a reopened report must not carry expireAt")
	}
	open, _ := repo.List(context.Background(), StatusOpen, 10)
	if len(open) != 1 || open[0].ID != first.ID {
		t.Fatalf("open list = %+v", open)
	}

	// A third filing while OPEN is the plain duplicate again: 1 read, no charge.
	ctx = context.Background()
	res, err = repo.Create(ctx, CreateParams{Report: again, QuotaLimit: 5})
	if err != nil || !res.Existing || res.Reopened {
		t.Fatalf("repeat while open: res=%+v err=%v", res, err)
	}
}

func TestOps_ListResolveAndRetention(t *testing.T) {
	client := newTestClient(t)
	repo := NewFirestoreRepo(client, quota.New(client))
	base := time.Date(2026, 10, 1, 0, 0, 0, 0, time.UTC)
	var ids []string
	for i := 0; i < 3; i++ {
		r := sampleReport(fmt.Sprintf("u-r%d", i), TargetPost, pidN(10), "u-bob", base.Add(time.Duration(i)*time.Hour))
		ids = append(ids, r.ID)
		if _, err := repo.Create(context.Background(), CreateParams{Report: r, QuotaLimit: 20}); err != nil {
			t.Fatal(err)
		}
	}

	ctx := context.Background()
	open, err := repo.List(ctx, StatusOpen, 2)
	if err != nil || len(open) != 2 || open[0].ID != ids[0] || open[1].ID != ids[1] {
		t.Fatalf("list = %+v err=%v, want the two oldest in order", open, err)
	}

	resolvedAt := base.Add(48 * time.Hour)
	ctx = context.Background()
	got, err := repo.Resolve(ctx, seedModerator(t, repo), ids[0], ResolutionTakedown, "removed", resolvedAt)
	if err != nil || got.Status != StatusResolved || !got.ExpireAt.Equal(resolvedAt.Add(90*24*time.Hour)) {
		t.Fatalf("resolve = %+v err=%v", got, err)
	}

	// Stored TTL field is a timestamp 90 days after resolution (Firestore TTL deletes it).
	snap, err := client.Collection("reports").Doc(ids[0]).Get(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	exp, err := snap.DataAt("expireAt")
	if err != nil {
		t.Fatalf("expireAt missing: %v", err)
	}
	if ts, ok := exp.(time.Time); !ok || !ts.Equal(resolvedAt.Add(90*24*time.Hour)) {
		t.Fatalf("expireAt = %v", exp)
	}
	// An OPEN report has no expireAt (never TTL-deleted).
	open1, _ := client.Collection("reports").Doc(ids[1]).Get(context.Background())
	if _, err := open1.DataAt("expireAt"); err == nil {
		t.Fatal("an open report must not carry expireAt")
	}

	// Resolving again with another resolution changes nothing and says so (a second moderator raced the first).
	ctx = context.Background()
	again, err := repo.Resolve(ctx, seedModerator(t, repo), ids[0], ResolutionDismissed, "later", resolvedAt.Add(time.Hour))
	if !errors.Is(err, ErrResolutionConflict) || again.Resolution != ResolutionTakedown {
		t.Fatalf("second resolve = %+v err=%v, want the first resolution and ErrResolutionConflict", again, err)
	}
	// The same resolution again is an idempotent success.
	if same, err := repo.Resolve(ctx, seedModerator(t, repo), ids[0], ResolutionTakedown, "removed", resolvedAt.Add(time.Hour)); err != nil || same.Resolution != ResolutionTakedown {
		t.Fatalf("repeat resolve = %+v err=%v", same, err)
	}

	open, _ = repo.List(context.Background(), StatusOpen, 50)
	resolved, _ := repo.List(context.Background(), StatusResolved, 50)
	if len(open) != 2 || len(resolved) != 1 {
		t.Fatalf("open=%d resolved=%d", len(open), len(resolved))
	}
	if _, err := repo.Get(context.Background(), "nope"); err != ErrNotFound {
		t.Fatalf("Get missing = %v", err)
	}
}

func TestEraserAndExport_ReporterOnly(t *testing.T) {
	client := newTestClient(t)
	repo := NewFirestoreRepo(client, quota.New(client))
	now := time.Now()
	for i := 0; i < 3; i++ {
		if _, err := repo.Create(context.Background(), CreateParams{Report: sampleReport("u-gone", TargetPost, pidN(20+i), "u-bob", now), QuotaLimit: 20}); err != nil {
			t.Fatal(err)
		}
	}
	// A report ABOUT u-gone by someone else, and an unrelated report by u-other.
	about := sampleReport("u-other", TargetAccount, "u-gone", "u-gone", now)
	if _, err := repo.Create(context.Background(), CreateParams{Report: about, QuotaLimit: 20}); err != nil {
		t.Fatal(err)
	}

	// One of them is resolved before the account goes: its note is cleared with the reporter id.
	resolvedID := ReportID("u-gone", TargetPost, pidN(20))
	if _, err := repo.Resolve(context.Background(), seedModerator(t, repo), resolvedID, ResolutionNoAction, "fine", now); err != nil {
		t.Fatal(err)
	}

	var buf bytes.Buffer
	if err := NewReportExporter(repo, exportPeople()).ExportUser(context.Background(), "u-gone", &buf); err != nil {
		t.Fatal(err)
	}
	var exp struct {
		UserID  string           `json:"userId"`
		Reports []map[string]any `json:"reports"`
	}
	if err := json.Unmarshal(buf.Bytes(), &exp); err != nil || exp.UserID != "u-gone" || len(exp.Reports) != 3 {
		t.Fatalf("export = %s err=%v", buf.String(), err)
	}
	for _, r := range exp.Reports {
		if _, leaks := r["evidence"]; leaks || r["reporterId"] != nil {
			t.Errorf("export entry carries evidence or reporterId: %v", r)
		}
	}

	ctx := context.Background()
	next, done, err := repo.PurgeReporter(ctx, "u-gone", Checkpoint{})
	if err != nil || !done || next.Cleared != 3 {
		t.Fatalf("purge: next=%+v done=%v err=%v", next, done, err)
	}

	// Idempotent / resumable: a second call finds nothing and writes nothing.
	ctx = context.Background()
	_, done, err = repo.PurgeReporter(ctx, "u-gone", next)
	if err != nil || !done {
		t.Fatalf("second purge: done=%v err=%v", done, err)
	}

	// The reports stay (evidence), anonymised; the report about u-gone is retained untouched.
	for i := 0; i < 3; i++ {
		got, err := repo.Get(context.Background(), ReportID("u-gone", TargetPost, pidN(20+i)))
		if err != nil || got.ReporterID != "" || got.Evidence == nil {
			t.Fatalf("anonymised report = %+v err=%v", got, err)
		}
		wantNote := "n"
		if got.ID == resolvedID {
			wantNote = ""
		}
		if got.Note != wantNote {
			t.Errorf("report %d note = %q, want %q", i, got.Note, wantNote)
		}
	}
	kept, err := repo.Get(context.Background(), about.ID)
	if err != nil || kept.ReporterID != "u-other" || kept.TargetOwnerID != "u-gone" {
		t.Fatalf("report about the user = %+v err=%v", kept, err)
	}
	buf.Reset()
	if err := NewReportExporter(repo, exportPeople()).ExportUser(context.Background(), "u-gone", &buf); err != nil {
		t.Fatal(err)
	}
	if err := json.Unmarshal(buf.Bytes(), &exp); err != nil || len(exp.Reports) != 0 {
		t.Fatalf("export after purge = %s", buf.String())
	}
}

// TestExport_AccountTargetsByHandleAndPublicID: the reports a user filed name a reported ACCOUNT by public id and handle
// (a suspended one too; an erased one by neither), never by its uid; a POST report keeps its post id.
func TestExport_AccountTargetsByHandleAndPublicID(t *testing.T) {
	client := newTestClient(t)
	repo := NewFirestoreRepo(client, quota.New(client))
	now := time.Now()
	reporter := fmt.Sprintf("u-exp-%d", now.UnixNano())
	for _, r := range []Report{
		sampleReport(reporter, TargetAccount, expUIDWithID, expUIDWithID, now),
		sampleReport(reporter, TargetAccount, expUIDNoID, expUIDNoID, now),
		sampleReport(reporter, TargetAccount, expUIDGone, expUIDGone, now),
		sampleReport(reporter, TargetPost, pidN(40), expUIDWithID, now),
	} {
		if _, err := repo.Create(context.Background(), CreateParams{Report: r, QuotaLimit: 20}); err != nil {
			t.Fatal(err)
		}
	}
	people := exportPeople()
	var buf bytes.Buffer
	if err := NewReportExporter(repo, people).ExportUser(context.Background(), reporter, &buf); err != nil {
		t.Fatal(err)
	}
	var exp struct {
		Reports []map[string]any `json:"reports"`
	}
	if err := json.Unmarshal(buf.Bytes(), &exp); err != nil || len(exp.Reports) != 4 {
		t.Fatalf("export = %s err=%v", buf.String(), err)
	}
	got := map[string]string{}
	for _, r := range exp.Reports {
		got[fmt.Sprint(r["targetType"], "|", r["targetId"], "|", r["targetPublicId"], "|", r["targetHandle"])] = r["id"].(string)
	}
	for _, want := range []string{
		"ACCOUNT|<nil>|" + expPubID + "|withid",
		"ACCOUNT|<nil>|<nil>|noid",
		"ACCOUNT|<nil>|<nil>|<nil>",
		"POST|" + pidN(40) + "|<nil>|<nil>",
	} {
		if _, ok := got[want]; !ok {
			t.Errorf("no row %s in %v", want, got)
		}
	}
	for _, uid := range []string{expUIDWithID, expUIDNoID, expUIDGone} {
		if strings.Contains(buf.String(), uid) {
			t.Errorf("the export carries the uid %s: %s", uid, buf.String())
		}
	}
	if len(people.calls) != 1 || len(people.calls[0]) != 3 {
		t.Errorf("profile batches = %v, want one batch of the 3 accounts", people.calls)
	}
}

// TestReportContent_EndToEndAndHiddenTargets drives the real moderation.Service over real posts and
// identity services (cold instance), then proves a taken-down post is the same
// NOT_FOUND as a missing one.
func TestReportContent_EndToEndAndHiddenTargets(t *testing.T) {
	client := newTestClient(t)
	graphRepo := graph.NewFirestoreRepo(client)
	identityRepo := identity.NewFirestoreRepo(client, graphRepo)
	graphRepo.SetCounters(identityRepo)
	graphRepo.SetProfiles(identityRepo)
	graphSvc := graph.New(graph.Deps{Repo: graphRepo, Cache: graph.NewCache(time.Minute), Flags: allOn{}})
	idSvc := identity.New(identityRepo, identity.NewCache(time.Minute), 7*24*time.Hour)
	graphSvc.SetDirectory(idSvc.(identity.Directory))
	for uid, h := range map[string]string{"uid-alice": "alice", "uid-bob": "bob"} {
		if _, err := idSvc.CreateProfile(context.Background(), uid, "0123456789abcdef", h, "N"); err != nil {
			t.Fatal(err)
		}
	}
	postsRepo := posts.NewFirestoreRepo(client)
	postID := pidN(777)
	if _, err := client.Collection("posts").Doc(postID).Set(context.Background(), map[string]any{
		"authorId": "uid-bob", "author": map[string]any{"userId": "uid-bob", "handle": "bob", "displayName": "N"},
		"kind": "POST", "isReply": false, "text": "report me", "conversationId": postID, "hashtags": []string{},
		"visibility": "PUBLIC", "createdAt": time.Now().Add(-time.Hour).UTC(),
	}); err != nil {
		t.Fatal(err)
	}

	// A cold instance every time: new caches over the same data.
	newSvc := func() Service {
		g := graph.New(graph.Deps{Repo: graphRepo, Cache: graph.NewCache(time.Minute), Flags: allOn{}})
		i := identity.New(identityRepo, identity.NewCache(time.Minute), 7*24*time.Hour)
		g.SetDirectory(i.(identity.Directory))
		ps := posts.New(posts.Deps{Repo: postsRepo, Cache: posts.NewCache(time.Minute, 0, 0), Directory: i.(identity.Directory), Graph: g})
		return New(Deps{
			Repo: NewFirestoreRepo(client, quota.New(client)), Posts: ps.(PostViewer), Accounts: i, Directory: i.(identity.Directory),
			ReportsPerDay: 20, NewAccountReportsPerDay: 5, NewAccountWindow: time.Nanosecond,
		})
	}
	claims := authn.WithClaims(context.Background(), authn.Claims{UID: "uid-alice", SignInProvider: authn.SignInProviderGoogle})
	in := ReportInput{IdempotencyKey: "0123456789abcdef", TargetType: TargetPost, TargetID: postID, Reason: ReasonHarassment, Note: "rude"}

	ctx := claims
	res, err := newSvc().Report(ctx, "uid-alice", in)
	if err != nil || res.AlreadyReported {
		t.Fatalf("report: res=%+v err=%v", res, err)
	}

	ctx = claims
	res, err = newSvc().Report(ctx, "uid-alice", in)
	if err != nil || !res.AlreadyReported {
		t.Fatalf("duplicate: res=%+v err=%v", res, err)
	}

	// The reporter's identity is not part of what the reported user can see: the stored doc keeps it, the RPC
	// response carries only report_id/already_reported (type-checked by ReportResult).
	stored, err := NewFirestoreRepo(client, nil).Get(context.Background(), res.ReportID)
	if err != nil || stored.Evidence == nil || stored.Evidence.Text != "report me" || stored.TargetOwnerID != "uid-bob" {
		t.Fatalf("stored = %+v err=%v", stored, err)
	}

	// Takedown: a different reporter now gets the same NOT_FOUND as for a missing post, and no report is written.
	if _, err := idSvc.CreateProfile(context.Background(), "uid-carol", "0123456789abcdef", "carol", "N"); err != nil {
		t.Fatal(err)
	}
	if _, err := postsRepo.Takedown(context.Background(), postID, time.Now()); err != nil {
		t.Fatal(err)
	}
	carol := authn.WithClaims(context.Background(), authn.Claims{UID: "uid-carol", SignInProvider: authn.SignInProviderGoogle})
	_, hiddenErr := newSvc().Report(carol, "uid-carol", in)
	missing := in
	missing.TargetID = pidN(778)
	_, missingErr := newSvc().Report(carol, "uid-carol", missing)
	if hiddenErr == nil || missingErr == nil || hiddenErr.Error() != missingErr.Error() {
		t.Fatalf("hidden = %v, missing = %v: must be the same answer", hiddenErr, missingErr)
	}
	if _, err := client.Collection("reports").Doc(ReportID("uid-carol", TargetPost, postID)).Get(context.Background()); err == nil {
		t.Fatal("a report was written for a hidden post")
	}
}

type allOn struct{}

func (allOn) Enabled(string, string) bool { return true }

func pidN(n int) string { return fmt.Sprintf("%019d", n) }

// IsOpen backs the exhausted-quota replay answer: OPEN -> true, RESOLVED -> false, missing -> false, 1 read each.
func TestRepo_IsOpen(t *testing.T) {
	client := newTestClient(t)
	repo := NewFirestoreRepo(client, quota.New(client))
	now := time.Now()
	r := sampleReport("u-rep", TargetPost, pidN(31), "u-bob", now)
	if _, err := repo.Create(context.Background(), CreateParams{Report: r, QuotaLimit: 5}); err != nil {
		t.Fatal(err)
	}
	check := func(name, id string, want bool) {
		t.Helper()
		ctx := context.Background()
		got, err := repo.IsOpen(ctx, id)
		if err != nil || got != want {
			t.Fatalf("%s: IsOpen = %v, %v; want %v", name, got, err, want)
		}
	}
	check("open", r.ID, true)
	if _, err := repo.Resolve(context.Background(), seedModerator(t, repo), r.ID, ResolutionDismissed, "", now); err != nil {
		t.Fatal(err)
	}
	check("resolved", r.ID, false)
	check("missing", ReportID("u-rep", TargetPost, pidN(32)), false)
}

// Security L-6: a MESSAGE report keeps its private text in reports/{id}/evidence/message with expireAt = filing +
// 180 d; the report document holds no text and no expireAt while OPEN. Resolving shortens the child to resolvedAt + 90 d, never lengthens it, and a reopen creates a fresh child. A deleted child reads as TextExpired.
func TestRepo_MessageEvidenceChild(t *testing.T) {
	client := newTestClient(t)
	repo := NewFirestoreRepo(client, quota.New(client))
	t0 := time.Date(2026, 10, 1, 0, 0, 0, 0, time.UTC)
	file := func(at time.Time, text string) Report {
		r := sampleReport("u-rep", TargetMessage, "c1:m1", "u-bob", at)
		r.Evidence = &Evidence{Text: text, AuthorHandle: "bob", PostCreatedAt: at}
		return r
	}
	first := file(t0, "private words")
	ctx := context.Background()
	if _, err := repo.Create(ctx, CreateParams{Report: first, QuotaLimit: 5}); err != nil {
		t.Fatal(err)
	}
	snap, err := client.Collection("reports").Doc(first.ID).Get(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	if v, _ := snap.DataAt("evidence.text"); v != "" {
		t.Fatalf("parent evidence.text = %v, want empty", v)
	}
	if _, err := snap.DataAt("expireAt"); err == nil {
		t.Fatal("an open report must not carry expireAt")
	}
	child := client.Collection("reports").Doc(first.ID).Collection("evidence").Doc("message")
	cs, err := child.Get(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	if v, _ := cs.DataAt("text"); v != "private words" {
		t.Fatalf("child text = %v", v)
	}
	if v, _ := cs.DataAt("expireAt"); !v.(time.Time).Equal(t0.Add(180 * 24 * time.Hour)) {
		t.Fatalf("child expireAt = %v", v)
	}

	ctx = context.Background()
	got, err := repo.Get(ctx, first.ID)
	if err != nil || got.Evidence == nil || got.Evidence.Text != "private words" || got.Evidence.TextExpired {
		t.Fatalf("get = %+v err=%v", got, err)
	}

	resolvedAt := t0.Add(10 * 24 * time.Hour) // resolved + 90 d (day 100) is earlier than filing + 180 d: the child is shortened
	ctx = context.Background()
	res, err := repo.Resolve(ctx, seedModerator(t, repo), first.ID, ResolutionNoAction, "", resolvedAt)
	if err != nil || !res.ExpireAt.Equal(resolvedAt.Add(Retention)) {
		t.Fatalf("resolve = %+v err=%v", res, err)
	}
	cs, _ = child.Get(context.Background())
	if v, _ := cs.DataAt("expireAt"); !v.(time.Time).Equal(resolvedAt.Add(Retention)) {
		t.Fatalf("child expireAt after resolve = %v, want resolvedAt + 90 d", v)
	}
	ctx = context.Background()
	if _, err := repo.Resolve(ctx, seedModerator(t, repo), first.ID, ResolutionNoAction, "", resolvedAt.Add(time.Hour)); err != nil {
		t.Fatal(err)
	}

	// The TTL deletes the child: Get says so, the report is still there.
	if _, err := child.Delete(context.Background()); err != nil {
		t.Fatal(err)
	}
	got, err = repo.Get(context.Background(), first.ID)
	if err != nil || got.Evidence == nil || !got.Evidence.TextExpired || got.Evidence.Text != "" || got.Status != StatusResolved {
		t.Fatalf("after TTL = %+v err=%v", got, err)
	}

	again := file(t0.Add(200*24*time.Hour), "second")
	ctx = context.Background()
	if cr, err := repo.Create(ctx, CreateParams{Report: again, QuotaLimit: 5}); err != nil || !cr.Reopened {
		t.Fatalf("reopen: %+v err=%v", cr, err)
	}
	got, err = repo.Get(context.Background(), first.ID)
	if err != nil || got.Evidence.Text != "second" || !got.ExpireAt.IsZero() {
		t.Fatalf("reopened = %+v err=%v", got, err)
	}
}

// A report resolved late (resolved + 90 d is after filing + 180 d) leaves its child alone: 1 write, never lengthened.
func TestRepo_MessageEvidenceChildNotLengthenedByLateResolve(t *testing.T) {
	client := newTestClient(t)
	repo := NewFirestoreRepo(client, quota.New(client))
	t0 := time.Date(2026, 10, 1, 0, 0, 0, 0, time.UTC)
	r := sampleReport("u-rep", TargetMessage, "c2:m2", "u-bob", t0)
	r.Evidence = &Evidence{Text: "t", AuthorHandle: "bob", PostCreatedAt: t0}
	if _, err := repo.Create(context.Background(), CreateParams{Report: r, QuotaLimit: 5}); err != nil {
		t.Fatal(err)
	}
	ctx := context.Background()
	if _, err := repo.Resolve(ctx, seedModerator(t, repo), r.ID, ResolutionDismissed, "", t0.Add(100*24*time.Hour)); err != nil {
		t.Fatal(err)
	}
	cs, err := client.Collection("reports").Doc(r.ID).Collection("evidence").Doc("message").Get(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	if v, _ := cs.DataAt("expireAt"); !v.(time.Time).Equal(t0.Add(180 * 24 * time.Hour)) {
		t.Fatalf("child expireAt = %v, want unchanged filing + 180 d", v)
	}
}

// Open reports list urgent reasons first (oldest first among them), then the rest oldest first, with no report twice.
// Resolved reports keep plain oldest-first order.
func TestRepo_ListPutsUrgentReportsFirst(t *testing.T) {
	client := newTestClient(t)
	repo := NewFirestoreRepo(client, quota.New(client))
	base := time.Date(2026, 10, 2, 0, 0, 0, 0, time.UTC)
	reasons := []Reason{ReasonSpam, ReasonSelfHarm, ReasonHate, ReasonIllegal, ReasonSpam}
	ids := make([]string, len(reasons))
	for i, reason := range reasons {
		r := sampleReport(fmt.Sprintf("u-p%d", i), TargetPost, pidN(20+i), "u-bob", base.Add(time.Duration(i)*time.Hour))
		r.Reason = reason
		ids[i] = r.ID
		if _, err := repo.Create(context.Background(), CreateParams{Report: r, QuotaLimit: 20}); err != nil {
			t.Fatal(err)
		}
	}
	got, err := repo.List(context.Background(), StatusOpen, 50)
	if err != nil {
		t.Fatal(err)
	}
	want := []string{ids[1], ids[3], ids[0], ids[2], ids[4]}
	if len(got) != len(want) {
		t.Fatalf("listed %d reports, want %d", len(got), len(want))
	}
	for i := range want {
		if got[i].ID != want[i] {
			t.Fatalf("position %d = %s (%s), want %s", i, got[i].ID, got[i].Reason, want[i])
		}
	}
	// A short page holds the urgent ones first.
	page, err := repo.List(context.Background(), StatusOpen, 3)
	if err != nil || len(page) != 3 || page[0].ID != ids[1] || page[1].ID != ids[3] || page[2].ID != ids[0] {
		t.Fatalf("page = %+v err = %v", page, err)
	}
}
