package stories

import (
	"context"
	"errors"
	"strings"
	"testing"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	sv "github.com/dzeroth/dzeroth/backend/gen/dzeroth/stories/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
)

// fakePeople names every account but the hidden ones.
type fakePeople struct {
	hidden map[string]bool
	err    error
}

func (p fakePeople) Visible(_ context.Context, _ string, uids []string) (map[string]*commonv1.AuthorSnapshot, error) {
	if p.err != nil {
		return nil, p.err
	}
	out := map[string]*commonv1.AuthorSnapshot{}
	for _, uid := range uids {
		if !p.hidden[uid] {
			out[uid] = &commonv1.AuthorSnapshot{UserId: uid, Handle: "h_" + uid}
		}
	}
	return out, nil
}

func newRewardsServer(t *testing.T) (*Server, *memRepo) {
	t.Helper()
	s, repo := newTestServer(t)
	s.flags = fakeFlags{FlagName: true, RewardsFlagName: true}
	s.people = fakePeople{}
	return s, repo
}

// quick is the quick form's request: a reason and a text, nothing else.
func quick(post string, why sv.StoryReason, phase sv.StoryPhase, k int) *sv.AddStoryNodeRequest {
	return &sv.AddStoryNodeRequest{
		PostId: post, Reason: why, Phase: phase, Summary: "The clip is from the 2019 floods.", IdempotencyKey: key(k),
	}
}

func mustAdd(t *testing.T, s *Server, uid string, m *sv.AddStoryNodeRequest) *sv.AddStoryNodeResponse {
	t.Helper()
	r, err := s.AddStoryNode(as(uid), connect.NewRequest(m))
	if err != nil {
		t.Fatalf("add by %s: %v", uid, err)
	}
	return r.Msg
}

// rate gives a note helpful votes from u2, u3, ... (neither the author nor each other).
func rate(t *testing.T, s *Server, nodeID string, times int) {
	t.Helper()
	for i := range times {
		_, err := s.VoteStoryNode(as("u"+string(rune('2'+i))), connect.NewRequest(&sv.VoteStoryNodeRequest{
			PostId: postOfNode(s, nodeID), NodeId: nodeID, Vote: sv.StoryVote_STORY_VOTE_HELPFUL, IdempotencyKey: key(900 + i),
		}))
		if err != nil {
			t.Fatalf("vote %d: %v", i, err)
		}
	}
}

func TestQuickNoteNeedsOnlyAReasonAndAText(t *testing.T) {
	s, repo := newRewardsServer(t)
	r := mustAdd(t, s, "u1", quick(postA, sv.StoryReason_STORY_REASON_OLD_CLIP, sv.StoryPhase_STORY_PHASE_BEFORE, 1))
	if r.Node.SourceUrl != "" || r.Node.SourceDomain != "" || r.Node.Reason != sv.StoryReason_STORY_REASON_OLD_CLIP {
		t.Fatalf("node: %+v", r.Node)
	}
	st := repo.stories[r.Story.StoryId]
	if st.Title != "Old clip" || st.TitleApproved || r.Story.Title != "" {
		t.Fatalf("title %q approved %v wire %q: the default title waits for an operator like any other", st.Title, st.TitleApproved, r.Story.Title)
	}
	if r.Story.PendingNodeCount != 1 || r.Story.PublishedNodeCount != 0 {
		t.Fatalf("counts: %+v", r.Story)
	}
	// Without a reason a new story still needs a title, and a given link is still checked in full.
	bad := quick(postB, sv.StoryReason_STORY_REASON_UNSPECIFIED, sv.StoryPhase_STORY_PHASE_BEFORE, 2)
	if _, err := s.AddStoryNode(as("u1"), connect.NewRequest(bad)); !hasReason(err, "title") {
		t.Fatalf("no reason and no title: %v", err)
	}
	bad = quick(postB, sv.StoryReason_STORY_REASON_OLD_CLIP, sv.StoryPhase_STORY_PHASE_BEFORE, 3)
	bad.SourceUrl = "javascript:alert(1)"
	if _, err := s.AddStoryNode(as("u1"), connect.NewRequest(bad)); !hasReason(err, "source_url") {
		t.Fatalf("a bad link: %v", err)
	}
	bad.SourceUrl, bad.Reason = "", sv.StoryReason(99)
	if _, err := s.AddStoryNode(as("u1"), connect.NewRequest(bad)); !hasReason(err, "reason") {
		t.Fatalf("an unknown reason: %v", err)
	}
	for text, ok := range map[string]bool{strings.Repeat("a", 14): false, "  " + strings.Repeat("é", 14) + "  ": false, strings.Repeat("é", 15): true} {
		if _, err := validateSummary(text); (err == nil) != ok {
			t.Errorf("validateSummary(%q) = %v, want ok=%v", text, err, ok)
		}
	}
}

// Someone who added missing context can still come back with the outcome, once.
func TestOutcomeIsItsOwnPartOfTheStory(t *testing.T) {
	s, _ := newRewardsServer(t)
	after := sv.StoryPhase_STORY_PHASE_AFTER
	mustAdd(t, s, "u1", quick(postA, sv.StoryReason_STORY_REASON_MISSING_CONTEXT, after, 1))
	if _, err := s.AddStoryNode(as("u1"), connect.NewRequest(quick(postA, sv.StoryReason_STORY_REASON_SCAM_OR_FAKE, after, 2))); !hasReason(err, reasonAlreadyAdded) {
		t.Fatalf("a second note that is no outcome: %v", err)
	}
	mustAdd(t, s, "u1", quick(postA, sv.StoryReason_STORY_REASON_LATER_UPDATE, after, 3))
	if _, err := s.AddStoryNode(as("u1"), connect.NewRequest(quick(postA, sv.StoryReason_STORY_REASON_LATER_UPDATE, after, 4))); !hasReason(err, reasonAlreadyAdded) {
		t.Fatalf("a second outcome: %v", err)
	}
}

// Points arrive with publication and not before; the ledger holds one record, and the author's stats follow.
func TestPublishingAwardsTheAuthor(t *testing.T) {
	s, repo := newRewardsServer(t)
	m := quick(postA, sv.StoryReason_STORY_REASON_OLD_CLIP, sv.StoryPhase_STORY_PHASE_BEFORE, 1)
	m.SourceUrl = "https://news.example.com/2019"
	id := mustAdd(t, s, "u1", m).Node.NodeId
	rate(t, s, id, 4)
	stats := func(viewer, target string) *sv.ContributorStats {
		t.Helper()
		r, err := s.GetContributorStats(as(viewer), connect.NewRequest(&sv.GetContributorStatsRequest{UserId: target}))
		if err != nil {
			t.Fatal(err)
		}
		return r.Msg.Stats
	}
	if got := stats("u1", ""); got.ContextPoints != 0 || got.HelpfulCount != 0 || !got.HasNotes || len(repo.events) != 0 {
		t.Fatalf("before publication: %+v, %d ledger records", got, len(repo.events))
	}
	rate(t, s, id, 5) // four repeats change nothing, the fifth publishes
	got := stats("u1", "u1")
	if got.ContextPoints != 15 || got.HelpfulCount != 1 || got.RatedCount != 1 || got.AccuracyPercent != nil || len(repo.events) != 1 {
		t.Fatalf("after publication: %+v, %d ledger records", got, len(repo.events))
	}
	if got.NextTier != sv.ContributorTier_CONTRIBUTOR_TIER_CONTRIBUTOR || got.NextTierHelpfulCount != 3 || got.NextTierAccuracyPercent != 70 {
		t.Fatalf("next tier: %+v", got)
	}
	// The note is anonymous: nobody else can see that this account earned anything.
	if got = stats("u2", "u1"); got.ContextPoints != 0 || got.HelpfulCount != 0 || got.HasNotes || got.NextTier != 0 {
		t.Fatalf("public stats give an anonymous author away: %+v", got)
	}
}

func getStory(t *testing.T, s *Server, viewer, storyID string) *sv.GetStoryResponse {
	t.Helper()
	r, err := s.GetStory(as(viewer), connect.NewRequest(&sv.GetStoryRequest{StoryId: storyID, PostId: postOfStory(s, storyID)}))
	if err != nil {
		t.Fatal(err)
	}
	return r.Msg
}

// A name appears only when its author asked for it, only once the note is published, and only to someone who may see the
// author. A failed lookup leaves the timeline readable.
func TestAuthorIsNamedOnlyOnRequestAndOncePublished(t *testing.T) {
	s, _ := newRewardsServer(t)
	m := quick(postA, sv.StoryReason_STORY_REASON_OLD_CLIP, sv.StoryPhase_STORY_PHASE_BEFORE, 1)
	m.SourceUrl, m.ShowAuthor = "https://news.example.com/2019", true
	r := mustAdd(t, s, "u1", m)
	if r.Node.Author != nil {
		t.Fatal("AddStoryNode names the author")
	}
	story := r.Story.StoryId
	if p := getStory(t, s, "u3", story).Pending; len(p) != 1 || p[0].Author != nil {
		t.Fatalf("a note in review names its author: %+v", p)
	}
	rate(t, s, r.Node.NodeId, 5)
	p := getStory(t, s, "u3", story).Published
	if len(p) != 1 || p[0].Author.GetUserId() != "u1" {
		t.Fatalf("published and signed: %+v", p)
	}
	s.people = fakePeople{hidden: map[string]bool{"u1": true}}
	if p = getStory(t, s, "u3", story).Published; p[0].Author != nil {
		t.Fatal("an account the viewer may not see is named")
	}
	s.people = fakePeople{err: errors.New("down")}
	if p = getStory(t, s, "u3", story).Published; len(p) != 1 || p[0].Author != nil {
		t.Fatalf("a failed lookup: %+v", p)
	}

	s.people = fakePeople{}
	anon := quick(postB, sv.StoryReason_STORY_REASON_OLD_CLIP, sv.StoryPhase_STORY_PHASE_BEFORE, 2)
	anon.SourceUrl = "https://news.example.com/2019"
	a := mustAdd(t, s, "u1", anon)
	rate(t, s, a.Node.NodeId, 5)
	if p = getStory(t, s, "u3", a.Story.StoryId).Published; len(p) != 1 || p[0].Author != nil {
		t.Fatalf("an anonymous note names its author: %+v", p)
	}
}

func TestRecordStoryReadCountsAReaderOnce(t *testing.T) {
	s, repo := newRewardsServer(t)
	m := quick(postA, sv.StoryReason_STORY_REASON_OLD_CLIP, sv.StoryPhase_STORY_PHASE_BEFORE, 1)
	m.SourceUrl = "https://news.example.com/2019"
	r := mustAdd(t, s, "u1", m)
	story := r.Story.StoryId
	read := func(uid, post string) error {
		_, err := s.RecordStoryRead(as(uid), connect.NewRequest(&sv.RecordStoryReadRequest{StoryId: story, PostId: post}))
		return err
	}
	if err := read("u3", postA); err != nil || repo.reads[story] != 0 {
		t.Fatalf("a story with nothing published was counted: %v %d", err, repo.reads[story])
	}
	rate(t, s, r.Node.NodeId, 5)
	for _, uid := range []string{"u3", "u3", "u4", "u1"} { // a repeat, another reader, the author
		if err := read(uid, postA); err != nil {
			t.Fatal(err)
		}
	}
	if repo.reads[story] != 2 {
		t.Fatalf("reads = %d, want 2 (u3 once, u4 once, never the author)", repo.reads[story])
	}
	if err := read("u5", postB); connect.CodeOf(apierr.ToConnect(err)) != connect.CodeNotFound {
		t.Fatalf("a story read through a post it is not on: %v", err)
	}
}

func TestListMyStoryNodesPages(t *testing.T) {
	s, _ := newRewardsServer(t)
	mustAdd(t, s, "u1", quick(postA, sv.StoryReason_STORY_REASON_OLD_CLIP, sv.StoryPhase_STORY_PHASE_BEFORE, 1))
	mustAdd(t, s, "u1", quick(postA, sv.StoryReason_STORY_REASON_LATER_UPDATE, sv.StoryPhase_STORY_PHASE_AFTER, 2))
	mustAdd(t, s, "u1", quick(postB, sv.StoryReason_STORY_REASON_MISLEADING, sv.StoryPhase_STORY_PHASE_BEFORE, 3))
	other := mustAdd(t, s, "u2", quick(postB, sv.StoryReason_STORY_REASON_MISLEADING, sv.StoryPhase_STORY_PHASE_BEFORE, 4))
	list := func(token string) *sv.ListMyStoryNodesResponse {
		t.Helper()
		r, err := s.ListMyStoryNodes(as("u1"), connect.NewRequest(&sv.ListMyStoryNodesRequest{PageSize: 2, PageToken: token}))
		if err != nil {
			t.Fatal(err)
		}
		return r.Msg
	}
	first := list("")
	if len(first.Nodes) != 2 || first.NextPageToken == "" || first.Nodes[0].PostId != postB {
		t.Fatalf("first page: %+v", first)
	}
	if second := list(first.NextPageToken); len(second.Nodes) != 1 || second.NextPageToken != "" {
		t.Fatalf("second page: %+v", second)
	}
	// Another account's note is no page token of mine.
	if _, err := s.ListMyStoryNodes(as("u1"), connect.NewRequest(&sv.ListMyStoryNodesRequest{PageToken: other.Node.NodeId})); !hasReason(err, "page_token") {
		t.Fatalf("a foreign token: %v", err)
	}
}

func TestRewardRPCsNeedTheirOwnFlag(t *testing.T) {
	s, _ := newRewardsServer(t)
	s.flags = fakeFlags{FlagName: true}
	_, e1 := s.GetContributorStats(as("u1"), connect.NewRequest(&sv.GetContributorStatsRequest{}))
	_, e2 := s.ListMyStoryNodes(as("u1"), connect.NewRequest(&sv.ListMyStoryNodesRequest{}))
	_, e3 := s.RecordStoryRead(as("u1"), connect.NewRequest(&sv.RecordStoryReadRequest{}))
	for i, err := range []error{e1, e2, e3} {
		var ae *apierr.Error
		if !errors.As(err, &ae) || ae.Metadata["feature"] != RewardsFlagName {
			t.Errorf("RPC %d with story_rewards off: %v", i, err)
		}
	}
	// The quick form does not depend on it.
	mustAdd(t, s, "u1", quick(postA, sv.StoryReason_STORY_REASON_OLD_CLIP, sv.StoryPhase_STORY_PHASE_BEFORE, 1))
}

func TestPendingCountLeavesOutWhatVotesCannotMove(t *testing.T) {
	s := &storyDoc{NodeCount: 10, RejectedCount: 2, PublishedNodeCount: 3, FrozenCount: 1}
	if got := pendingCount(s); got != 4 {
		t.Fatalf("pendingCount = %d, want 4", got)
	}
	if s.Status = storyScam; pendingCount(s) != 0 {
		t.Fatal("a scam warning takes no votes")
	}
}

func TestMilestoneWorkRoundTrip(t *testing.T) {
	w := MilestoneWork{UserID: "uid1", Milestone: 250, AtMillis: t0.UnixMilli()}
	e, err := w.entry()
	if err != nil || e.UID != "uid1" || e.Key != "uid1_250" {
		t.Fatalf("entry: %+v %v", e, err)
	}
	if got, err := DecodeMilestoneWork(e.Payload); err != nil || got != w {
		t.Fatalf("decoded %+v %v", got, err)
	}
	if _, err = (MilestoneWork{UserID: "uid1", Milestone: 251}).entry(); err == nil {
		t.Fatal("251 is no milestone")
	}
	if readWindowOf(t0) == readWindowOf(t0.Add(readWindow)) {
		t.Fatal("windows do not advance")
	}
}
