//go:build integration

package engagement

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"testing"
	"time"

	"cloud.google.com/go/firestore"
)

func (e *repoEnv) seedPoll(t *testing.T, id string, counts map[string]int64, total int64) {
	t.Helper()
	_, err := e.client.Collection("posts").Doc(id).Set(context.Background(), map[string]any{
		"authorId": "author", "kind": "POST", "text": "t", "createdAt": time.UnixMilli(1_700_000_000_000).UTC(),
		"poll": map[string]any{"options": []string{"a", "b", "c"}, "durationMin": 60, "closesAt": time.Now().Add(time.Hour).UTC(), "counts": counts, "total": total},
	})
	if err != nil {
		t.Fatal(err)
	}
}

func (e *repoEnv) pollCounts(t *testing.T, id string) (int64, map[string]int64) {
	t.Helper()
	s, err := e.client.Doc("posts/" + id).Get(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	p := s.Data()["poll"].(map[string]any)
	out := map[string]int64{}
	for k, v := range p["counts"].(map[string]any) {
		out[k], _ = v.(int64)
	}
	return p["total"].(int64), out
}

// The vote batch: the counters move by field path, userLikes is merged field-level (the other lists survive),
// a second Vote is VoteExists and changes nothing (a concurrent loser too), and a deleted post is VotePostGone.
func TestRepoVote_BatchAndOutcomes(t *testing.T) {
	e := newRepoEnv(t)
	const pid, uid = "0000000000000000021", "voter"
	e.seedPoll(t, pid, map[string]int64{"0": 4, "1": 0, "2": 0}, 4)
	if _, err := e.client.Doc("userLikes/"+uid).Set(context.Background(), map[string]any{"recent": []string{"x"}, "bookmarks": []string{"y"}}); err != nil {
		t.Fatal(err)
	}
	closes := time.Now().Add(time.Hour).UTC().Truncate(time.Second)
	exp := closes.Add(48 * time.Hour)

	ctx := context.Background()
	out, err := e.repo.Vote(ctx, VoteParams{UID: uid, PostID: pid, Choice: 1, ExpireAt: exp, ClosesAt: closes})
	if err != nil || out != VoteWritten {
		t.Fatalf("Vote = %v, %v", out, err)
	}
	if total, counts := e.pollCounts(t, pid); total != 5 || counts["1"] != 1 || counts["0"] != 4 {
		t.Errorf("total=%d counts=%v", total, counts)
	}
	ul, _ := e.client.Doc("userLikes/" + uid).Get(context.Background())
	for field, want := range map[string]string{"pollVotes": "[" + pollEntry(pid, 1, closes) + "]", "pollVotesDueDays": fmt.Sprint([]int64{pollDueDay(exp)}), "recent": "[x]", "bookmarks": "[y]"} {
		if got, _ := ul.DataAt(field); fmt.Sprint(got) != want {
			t.Errorf("userLikes.%s = %v, want %s", field, got, want)
		}
	}
	vd, _ := e.client.Doc("pollVotes/" + pid + "_" + uid).Get(context.Background())
	if got, _ := vd.DataAt("expireAt"); got.(time.Time).Sub(exp).Abs() > time.Millisecond {
		t.Errorf("expireAt = %v, want %v", got, exp)
	}

	ctx = context.Background()
	if out, err = e.repo.Vote(ctx, VoteParams{UID: uid, PostID: pid, Choice: 2, ExpireAt: exp}); err != nil || out != VoteExists {
		t.Fatalf("second Vote = %v, %v, want VoteExists", out, err)
	}
	if total, counts := e.pollCounts(t, pid); total != 5 || counts["2"] != 0 {
		t.Errorf("a second vote moved the counters: %d %v", total, counts)
	}

	ctx = context.Background()
	state, found, err := e.repo.GetVote(ctx, uid, pid)
	if err != nil || !found || state.Choice != 1 || state.Changes != 0 || state.UpdateTime.IsZero() {
		t.Errorf("GetVote = %+v,%v,%v", state, found, err)
	}
	if _, found, _ := e.repo.GetVote(ctx, "nobody", pid); found {
		t.Error("GetVote found a vote nobody cast")
	}

	// A post that is gone fails the whole batch: no vote doc, no userLikes entry.
	out, err = e.repo.Vote(context.Background(), VoteParams{UID: "late", PostID: "0000000000000000022", Choice: 0, ExpireAt: exp})
	if err != nil || out != VotePostGone {
		t.Fatalf("Vote on a missing post = %v, %v", out, err)
	}
	if e.exists(t, "pollVotes/0000000000000000022_late") || e.exists(t, "userLikes/late") {
		t.Error("a vote on a missing post left documents")
	}
}

// Trim removes only the named entries, field-level.
func TestRepoTrimPollVotes(t *testing.T) {
	e := newRepoEnv(t)
	if _, err := e.client.Doc("userLikes/u").Set(context.Background(), map[string]any{"recent": []string{"x"}, "pollVotes": []string{"a:0", "b:1", "c:2"}}); err != nil {
		t.Fatal(err)
	}
	ctx := context.Background()
	if err := e.repo.TrimPollVotes(ctx, "u", []string{"a:0", "b:1"}); err != nil {
		t.Fatal(err)
	}
	s, _ := e.client.Doc("userLikes/u").Get(context.Background())
	if v, _ := s.DataAt("pollVotes"); fmt.Sprint(v) != "[c:2]" {
		t.Errorf("pollVotes = %v", v)
	}
	if v, _ := s.DataAt("recent"); fmt.Sprint(v) != "[x]" {
		t.Errorf("recent = %v, the trim must be field-level", v)
	}
}

func (e *repoEnv) seedVotes(t *testing.T, uid string, n int) {
	t.Helper()
	b := e.client.Batch()
	for i := 0; i < n; i++ {
		post := fmt.Sprintf("%019d", 5000+i)
		b.Set(e.client.Doc("pollVotes/"+post+"_"+uid), map[string]any{"postId": post, "uid": uid, "choice": i % 3, "createdAt": time.Now().UTC(), "expireAt": time.Now().Add(time.Hour).UTC()})
		if (i+1)%400 == 0 || i == n-1 {
			if _, err := b.Commit(context.Background()); err != nil {
				t.Fatal(err)
			}
			b = e.client.Batch()
		}
	}
}

// 120 votes: one page; another user's votes, the counters and the posts stay.
func TestPollVoteEraser_120Votes(t *testing.T) {
	e := newRepoEnv(t)
	e.seedVotes(t, "gone", 120)
	e.seedVotes(t, "keeper", 3)
	e.seedPoll(t, "0000000000000000023", map[string]int64{"0": 9}, 9)
	ctx := context.Background()
	cp, done, err := NewPollVoteEraser(e.repo).PurgeUser(ctx, "gone", PollVoteCheckpoint{})
	if err != nil || !done || cp.Deleted != 120 {
		t.Fatalf("PurgeUser = %+v %v %v", cp, done, err)
	}
	if n := countWhere(t, e.client, "pollVotes", "uid", "gone"); n != 0 {
		t.Errorf("%d vote docs still name the erased uid", n)
	}
	if n := countWhere(t, e.client, "pollVotes", "uid", "keeper"); n != 3 {
		t.Errorf("another user's votes: %d, want 3", n)
	}
	if total, _ := e.pollCounts(t, "0000000000000000023"); total != 9 {
		t.Errorf("the poll's anonymous total changed to %d (F6: counts stay)", total)
	}
	// Re-run: nothing to do, and the other user's votes are still there.
	ctx = context.Background()
	if _, done, err := NewPollVoteEraser(e.repo).PurgeUser(ctx, "gone", PollVoteCheckpoint{}); err != nil || !done {
		t.Errorf("re-run done=%v err=%v", done, err)
	}
	if n := countWhere(t, e.client, "pollVotes", "uid", "keeper"); n != 3 {
		t.Errorf("after the re-run another user's votes: %d, want 3", n)
	}
}

func countWhere(t *testing.T, c *firestore.Client, col, field, value string) int {
	t.Helper()
	docs, err := c.Collection(col).Where(field, "==", value).Documents(context.Background()).GetAll()
	if err != nil {
		t.Fatal(err)
	}
	return len(docs)
}

// Crash and resume: a step that stops after the first page (a crash before the checkpoint is saved) re-runs the page from the
// start and still ends with every doc deleted exactly once (deleted docs leave the query, so the redo is idempotent).
func TestPollVoteEraser_CrashResume(t *testing.T) {
	e := newRepoEnv(t)
	e.seedVotes(t, "u", 1100)
	er := NewPollVoteEraser(e.repo)
	cp, done, err := er.PurgeUser(context.Background(), "u", PollVoteCheckpoint{})
	if err != nil || done || cp.Deleted != 500 {
		t.Fatalf("first page = %+v %v %v", cp, done, err)
	}
	// "Crash": the checkpoint is lost, the step restarts from the zero value.
	total := 0
	for cp = (PollVoteCheckpoint{}); ; {
		var d bool
		if cp, d, err = er.PurgeUser(context.Background(), "u", cp); err != nil {
			t.Fatal(err)
		}
		if d {
			total = cp.Deleted
			break
		}
	}
	if total != 600 || countWhere(t, e.client, "pollVotes", "uid", "u") != 0 {
		t.Errorf("resumed deleted %d (want the remaining 600), %d docs left", total, countWhere(t, e.client, "pollVotes", "uid", "u"))
	}
}

// The export lists every vote (120), by document id, 1 read each, and nothing of another user.
func TestPollVoteExporter_120Votes(t *testing.T) {
	e := newRepoEnv(t)
	e.seedVotes(t, "me", 120)
	e.seedVotes(t, "other", 5)
	ctx := context.Background()
	var buf bytes.Buffer
	if err := NewPollVoteExporter(e.repo).ExportUser(ctx, "me", &buf); err != nil {
		t.Fatal(err)
	}
	var doc struct {
		Votes []struct {
			PostID string `json:"postId"`
			Choice int    `json:"choice"`
		} `json:"poll_votes"`
	}
	if err := json.Unmarshal(buf.Bytes(), &doc); err != nil || len(doc.Votes) != 120 {
		t.Fatalf("export: %v rows=%d", err, len(doc.Votes))
	}
	// Paging past a full page: 501 votes in two queries.
	e.seedVotes(t, "big", 501)
	var big bytes.Buffer
	if err := NewPollVoteExporter(e.repo).ExportUser(context.Background(), "big", &big); err != nil {
		t.Fatal(err)
	}
	if err := json.Unmarshal(big.Bytes(), &doc); err != nil || len(doc.Votes) != 501 {
		t.Fatalf("paged export: %v rows=%d", err, len(doc.Votes))
	}
	if doc.Votes[0].PostID >= doc.Votes[500].PostID {
		t.Errorf("rows are not in document-id order: %s .. %s", doc.Votes[0].PostID, doc.Votes[500].PostID)
	}
}

// ChangeVote: ONE batch, including TWO writes to userLikes/{uid} in the same commit (ArrayRemove of
// the old entry, ArrayUnion of the new one). This test is the evidence that the emulator accepts that shape; dev Firestore is a separate check.
func TestRepoChangeVote_BatchAndEffects(t *testing.T) {
	e := newRepoEnv(t)
	const pid, other, uid = "0000000000000000031", "0000000000000000032", "voter"
	e.seedPoll(t, pid, map[string]int64{"0": 4, "1": 0, "2": 0}, 4)
	closes := time.Now().Add(24 * time.Hour).UTC().Truncate(time.Second)
	exp := closes.Add(24 * time.Hour)
	if _, err := e.client.Doc("userLikes/"+uid).Set(context.Background(), map[string]any{
		"recent": []string{"x"}, "bookmarks": []string{"y"}, "pollVotes": []string{other + ":2"},
	}); err != nil {
		t.Fatal(err)
	}
	if out, err := e.repo.Vote(context.Background(), VoteParams{UID: uid, PostID: pid, Choice: 0, ExpireAt: exp, ClosesAt: closes}); err != nil || out != VoteWritten {
		t.Fatalf("Vote = %v, %v", out, err)
	}
	st, found, err := e.repo.GetVote(context.Background(), uid, pid)
	if err != nil || !found {
		t.Fatal(err, found)
	}

	ctx := context.Background()
	out, err := e.repo.ChangeVote(ctx, ChangeParams{UID: uid, PostID: pid, From: 0, To: 2, Version: st.UpdateTime, ClosesAt: closes, ExpireAt: exp})
	if err != nil || out != ChangeWritten {
		t.Fatalf("ChangeVote = %v, %v", out, err)
	}
	if total, counts := e.pollCounts(t, pid); total != 5 || counts["0"] != 4 || counts["2"] != 1 || counts["1"] != 0 {
		t.Errorf("total=%d counts=%v, want total fixed and one vote moved 0 -> 2", total, counts)
	}
	ul, _ := e.client.Doc("userLikes/" + uid).Get(context.Background())
	for field, want := range map[string]string{"pollVotes": "[" + other + ":2 " + pollEntry(pid, 2, closes) + "]", "recent": "[x]", "bookmarks": "[y]"} {
		if got, _ := ul.DataAt(field); fmt.Sprint(got) != want {
			t.Errorf("userLikes.%s = %v, want %s: one entry per post, the others kept", field, got, want)
		}
	}
	vd, _ := e.client.Doc("pollVotes/" + pid + "_" + uid).Get(context.Background())
	if got, _ := vd.DataAt("choice"); got != int64(2) {
		t.Errorf("choice = %v, want 2", got)
	}
	if got, _ := vd.DataAt("changes"); got != int64(1) {
		t.Errorf("changes = %v, want 1", got)
	}
	if got, err := vd.DataAt("changedAt"); err != nil || got.(time.Time).IsZero() {
		t.Errorf("changedAt = %v, %v, want a timestamp", got, err)
	}
	if got, _ := vd.DataAt("expireAt"); got.(time.Time).Sub(exp).Abs() > time.Millisecond {
		t.Errorf("expireAt = %v, want %v unchanged by a change", got, exp)
	}

	// The same Version again is stale: the vote doc moved. Nothing is written.
	out, err = e.repo.ChangeVote(context.Background(), ChangeParams{UID: uid, PostID: pid, From: 0, To: 1, Version: st.UpdateTime, ClosesAt: closes, ExpireAt: exp})
	if err != nil || out != ChangeStale {
		t.Fatalf("stale ChangeVote = %v, %v, want ChangeStale", out, err)
	}
	if total, counts := e.pollCounts(t, pid); total != 5 || counts["1"] != 0 || counts["2"] != 1 {
		t.Errorf("a stale change moved the counters: %d %v", total, counts)
	}

	// The fresh version commits again; changes counts up and the entry is replaced again.
	st2, _, _ := e.repo.GetVote(context.Background(), uid, pid)
	if st2.Choice != 2 || st2.Changes != 1 || !st2.UpdateTime.After(st.UpdateTime) {
		t.Fatalf("GetVote after = %+v", st2)
	}
	if out, err = e.repo.ChangeVote(context.Background(), ChangeParams{UID: uid, PostID: pid, From: 2, To: 1, Version: st2.UpdateTime, ClosesAt: closes, ExpireAt: exp}); err != nil || out != ChangeWritten {
		t.Fatalf("second ChangeVote = %v, %v", out, err)
	}
	ul, _ = e.client.Doc("userLikes/" + uid).Get(context.Background())
	if got, _ := ul.DataAt("pollVotes"); fmt.Sprint(got) != "["+other+":2 "+pollEntry(pid, 1, closes)+"]" {
		t.Errorf("userLikes.pollVotes = %v", got)
	}
}

// A deleted post fails the whole change batch (the counter Update's Exists precondition): the vote doc is untouched, so the service reads "unmoved".
// A missing userLikes document does not fail it (field-level merges create it).
func TestRepoChangeVote_PostGoneAndMissingUserLikes(t *testing.T) {
	e := newRepoEnv(t)
	const pid, uid = "0000000000000000033", "voter2"
	e.seedPoll(t, pid, map[string]int64{"0": 1}, 1)
	exp := time.Now().Add(time.Hour).UTC()
	if _, err := e.repo.Vote(context.Background(), VoteParams{UID: uid, PostID: pid, Choice: 0, ExpireAt: exp}); err != nil {
		t.Fatal(err)
	}
	if _, err := e.client.Doc("userLikes/" + uid).Delete(context.Background()); err != nil { // an erased or never-written userLikes doc
		t.Fatal(err)
	}
	st, _, _ := e.repo.GetVote(context.Background(), uid, pid)
	if out, err := e.repo.ChangeVote(context.Background(), ChangeParams{UID: uid, PostID: pid, From: 0, To: 1, Version: st.UpdateTime}); err != nil || out != ChangeWritten {
		t.Fatalf("change with no userLikes doc = %v, %v, want it to commit", out, err)
	}
	ul, err := e.client.Doc("userLikes/" + uid).Get(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	if got, _ := ul.DataAt("pollVotes"); fmt.Sprint(got) != "["+pid+":1]" {
		t.Errorf("pollVotes = %v", got)
	}

	if _, err := e.client.Doc("posts/" + pid).Delete(context.Background()); err != nil {
		t.Fatal(err)
	}
	st, _, _ = e.repo.GetVote(context.Background(), uid, pid)
	out, err := e.repo.ChangeVote(context.Background(), ChangeParams{UID: uid, PostID: pid, From: 1, To: 0, Version: st.UpdateTime})
	if err != nil || out != ChangeStale {
		t.Fatalf("change on a deleted post = %v, %v, want ChangeStale", out, err)
	}
	after, _, _ := e.repo.GetVote(context.Background(), uid, pid)
	if !after.UpdateTime.Equal(st.UpdateTime) || after.Choice != 1 {
		t.Errorf("the vote doc moved on a failed batch: %+v -> %+v", st, after)
	}
}

// The export gains changedAt for a changed vote only, from the real documents.
func TestPollVoteExporter_ChangedAtFromFirestore(t *testing.T) {
	e := newRepoEnv(t)
	const pid, uid = "0000000000000000034", "voter3"
	e.seedPoll(t, pid, map[string]int64{"0": 1}, 1)
	if _, err := e.repo.Vote(context.Background(), VoteParams{UID: uid, PostID: pid, Choice: 0, ExpireAt: time.Now().Add(time.Hour)}); err != nil {
		t.Fatal(err)
	}
	st, _, _ := e.repo.GetVote(context.Background(), uid, pid)
	if _, err := e.repo.ChangeVote(context.Background(), ChangeParams{UID: uid, PostID: pid, From: 0, To: 1, Version: st.UpdateTime}); err != nil {
		t.Fatal(err)
	}
	var buf bytes.Buffer
	if err := NewPollVoteExporter(e.repo).ExportUser(context.Background(), uid, &buf); err != nil {
		t.Fatal(err)
	}
	var doc struct {
		Votes []map[string]any `json:"poll_votes"`
	}
	if err := json.Unmarshal(buf.Bytes(), &doc); err != nil || len(doc.Votes) != 1 || doc.Votes[0]["choice"] != float64(1) || doc.Votes[0]["changedAt"] == nil || doc.Votes[0]["changes"] != float64(1) {
		t.Fatalf("export = %v (%v), want the current choice 1, a changedAt and changes 1", doc.Votes, err)
	}
}

// The prune never recreates a userLikes document (a race with the account-deletion eraser), and a missing one is success.
func TestRepoTrimPollVotes_NeverRecreates(t *testing.T) {
	e := newRepoEnv(t)
	ctx := context.Background()
	if err := e.repo.TrimPollVotes(ctx, "erased", []string{"a:0:1"}); err != nil {
		t.Fatalf("trim of a missing document: %v", err)
	}
	if e.exists(t, "userLikes/erased") {
		t.Fatal("the prune recreated userLikes/erased")
	}
}

// The daily sweep: documents with a due day in the window are cleaned, an open poll's vote and the other lists survive,
// a document with only future days and a document without due days are not returned and stay as they were.
func TestRepoSweepPollVotes(t *testing.T) {
	e := newRepoEnv(t)
	ctx := context.Background()
	ttl := 30 * 24 * time.Hour
	now := time.Date(2026, 11, 30, 12, 0, 0, 0, time.UTC)
	gone := pollEntry("0000000000000000031", 1, now.Add(-ttl-48*time.Hour))  // expired two days ago
	later := pollEntry("0000000000000000032", 0, now.Add(-ttl+24*time.Hour)) // expires tomorrow
	open := pollEntry("0000000000000000033", 2, now.Add(time.Hour))          // still open
	set := func(uid string, votes []string, days []int64) {
		t.Helper()
		if _, err := e.client.Doc("userLikes/"+uid).Set(ctx, map[string]any{"recent": []string{"x"}, "pollVotes": votes, "pollVotesDueDays": days}); err != nil {
			t.Fatal(err)
		}
	}
	dayOf := func(entry string) int64 { x, _ := pollEntryExpiry(entry, ttl); return pollDueDay(x) }
	set("dormant", []string{gone, later, open}, []int64{dayOf(gone), dayOf(later), dayOf(open)})
	set("onlyfuture", []string{open}, []int64{dayOf(open) + 40}) // beyond the window: not returned
	set("onlygone", []string{gone}, []int64{dayOf(gone)})
	lateToday := pollEntry("0000000000000000035", 0, now.Add(-ttl+2*time.Hour)) // expires at 14:00 today: returned, nothing to change
	set("latetoday", []string{lateToday}, []int64{dayOf(lateToday)})
	if _, err := e.client.Doc("userLikes/legacy").Set(ctx, map[string]any{"pollVotes": []string{"0000000000000000034:1"}}); err != nil { // no due days
		t.Fatal(err)
	}

	res, err := e.repo.SweepPollVotes(ctx, now, ttl)
	if err != nil {
		t.Fatal(err)
	}
	if res.Docs != 3 || res.Pruned != 2 || res.Entries != 2 || res.Skipped != 0 || res.More {
		t.Fatalf("result = %+v, want 3 docs (one needs no write), 2 pruned, 2 entries", res)
	}

	d, _ := e.client.Doc("userLikes/dormant").Get(ctx)
	if v, _ := d.DataAt("pollVotes"); fmt.Sprint(v) != fmt.Sprint([]string{later, open}) {
		t.Errorf("dormant pollVotes = %v, want [later open]", v)
	}
	if v, _ := d.DataAt("recent"); fmt.Sprint(v) != "[x]" {
		t.Errorf("recent = %v: the sweep must be field-level", v)
	}
	if v, _ := d.DataAt("pollVotesDueDays"); fmt.Sprint(v) != fmt.Sprint([]int64{dayOf(later), dayOf(open)}) {
		t.Errorf("dormant due days = %v", v)
	}
	g, _ := e.client.Doc("userLikes/onlygone").Get(ctx)
	if v, _ := g.DataAt("pollVotes"); fmt.Sprint(v) != "[]" {
		t.Errorf("onlygone pollVotes = %v, want empty", v)
	}
	if _, err := g.DataAt("pollVotesDueDays"); err == nil {
		t.Error("onlygone still has pollVotesDueDays")
	}

	// The documents outside the window were not touched.
	if f, _ := e.client.Doc("userLikes/onlyfuture").Get(ctx); f != nil {
		if v, _ := f.DataAt("pollVotes"); fmt.Sprint(v) != fmt.Sprint([]string{open}) {
			t.Errorf("onlyfuture pollVotes = %v, want [open]", v)
		}
	}
	if l, _ := e.client.Doc("userLikes/legacy").Get(ctx); l != nil {
		if v, _ := l.DataAt("pollVotes"); fmt.Sprint(v) != "[0000000000000000034:1]" {
			t.Errorf("legacy pollVotes = %v, want the entry untouched", v)
		}
	}

	// A second run finds nothing due (tomorrow's entry is not due yet) and changes nothing.
	if res, err = e.repo.SweepPollVotes(ctx, now, ttl); err != nil || res.Pruned != 0 {
		t.Fatalf("second run = %+v, %v", res, err)
	}
	if d2, _ := e.client.Doc("userLikes/dormant").Get(ctx); d2 != nil {
		if v, _ := d2.DataAt("pollVotes"); fmt.Sprint(v) != fmt.Sprint([]string{later, open}) {
			t.Errorf("dormant pollVotes after the second run = %v", v)
		}
	}
}

// A change replaces a legacy two-part entry (written earlier, dev only) with the three-part one, and adds the new entry's expiry
// day to pollVotesDueDays so the daily sweep sees it.
func TestRepoChangeVote_ReplacesLegacyEntry(t *testing.T) {
	e := newRepoEnv(t)
	const pid, uid = "0000000000000000041", "voter"
	e.seedPoll(t, pid, map[string]int64{"0": 1, "1": 0}, 1)
	closes := time.Now().Add(24 * time.Hour).UTC().Truncate(time.Second)
	exp := closes.Add(24 * time.Hour)
	// The vote doc as an old revision wrote it, and its legacy userLikes entry with no due day.
	if out, err := e.repo.Vote(context.Background(), VoteParams{UID: uid, PostID: pid, Choice: 0, ExpireAt: exp}); err != nil || out != VoteWritten {
		t.Fatalf("Vote = %v, %v", out, err)
	}
	if _, err := e.client.Doc("userLikes/"+uid).Set(context.Background(), map[string]any{"pollVotes": []string{pid + ":0"}}); err != nil {
		t.Fatal(err)
	}
	st, found, err := e.repo.GetVote(context.Background(), uid, pid)
	if err != nil || !found {
		t.Fatal(err, found)
	}
	out, err := e.repo.ChangeVote(context.Background(), ChangeParams{UID: uid, PostID: pid, From: 0, To: 1, Version: st.UpdateTime, ClosesAt: closes, ExpireAt: exp})
	if err != nil || out != ChangeWritten {
		t.Fatalf("ChangeVote = %v, %v", out, err)
	}
	ul, _ := e.client.Doc("userLikes/" + uid).Get(context.Background())
	if got, _ := ul.DataAt("pollVotes"); fmt.Sprint(got) != fmt.Sprint([]string{pollEntry(pid, 1, closes)}) {
		t.Errorf("pollVotes = %v, want only the three-part entry (the legacy one removed)", got)
	}
	if got, _ := ul.DataAt("pollVotesDueDays"); fmt.Sprint(got) != fmt.Sprint([]int64{pollDueDay(exp)}) {
		t.Errorf("pollVotesDueDays = %v, want [%d]", got, pollDueDay(exp))
	}
}

// More accounts than one page with a poll due later today do not hold back the ones that are over, and those are not
// limited to one page a run.
func TestRepoSweepPollVotes_LaterTodayStarvesNothing(t *testing.T) {
	e := newRepoEnv(t)
	ctx := context.Background()
	ttl := 30 * 24 * time.Hour
	now := time.Date(2026, 11, 30, 12, 0, 0, 0, time.UTC)
	today := pollEntry("0000000000000000036", 0, now.Add(-ttl+2*time.Hour))
	gone := pollEntry("0000000000000000037", 0, now.Add(-ttl-48*time.Hour))
	const n = PollSweepLimit + 10
	bw := e.client.BulkWriter(ctx)
	for i := range n {
		// The ids sort the ones due later first: the order an equality query without a sort answers in.
		for prefix, entry := range map[string]string{"a": today, "b": gone} {
			x, _ := pollEntryExpiry(entry, ttl)
			if _, err := bw.Set(e.client.Doc(fmt.Sprintf("userLikes/%s%03d", prefix, i)), map[string]any{"pollVotes": []string{entry}, "pollVotesDueDays": []int64{pollDueDay(x)}}); err != nil {
				t.Fatal(err)
			}
		}
	}
	bw.End()
	res, err := e.repo.SweepPollVotes(ctx, now, ttl)
	if err != nil || res.Pruned != n || res.Entries != n {
		t.Fatalf("sweep = %+v, %v; want all %d expired entries pruned", res, err, n)
	}
}
