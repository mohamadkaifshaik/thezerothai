package main

import (
	"bytes"
	"context"
	"strings"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/moderation"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/internal/stories"
)

const (
	testStoryID     = "1234567890123456781"
	testNodeID      = "1234567890123456782"
	storyTestPostID = "1234567890123456783"
)

// fakeStories records the operator calls.
type fakeStories struct {
	calls   []string
	review  stories.Review
	links   []string
	linked  string
	missing bool
}

func (f *fakeStories) Queue(context.Context, int) ([]stories.QueueItem, error) {
	f.calls = append(f.calls, "queue")
	return []stories.QueueItem{{NodeID: testNodeID, StoryID: testStoryID, Status: "flagged_for_review", Phase: "after", SourceDomain: "example.com", Helpful: 15}}, nil
}

func (f *fakeStories) Counts(context.Context) (stories.Counts, error) {
	f.calls = append(f.calls, "counts")
	return stories.Counts{Stories: 2, Nodes: 5}, nil
}

func (f *fakeStories) ReviewNode(_ context.Context, _ string, r stories.Review) (int, error) {
	f.calls, f.review = append(f.calls, "review"), r
	if f.missing {
		return 0, stories.ErrNodeNotFound
	}
	return 1, nil
}

func (f *fakeStories) MarkScam(_ context.Context, _, _ string, links []string) ([]string, error) {
	f.calls, f.links = append(f.calls, "scam"), links
	return nil, nil
}

func (f *fakeStories) BackfillScam(context.Context, string) (stories.BackfillResult, error) {
	f.calls = append(f.calls, "backfill")
	return stories.BackfillResult{Linked: 2, Relinked: 1, Skipped: 1, Copies: 3}, nil
}

func (f *fakeStories) RejectScamSources(context.Context, string) (int, error) {
	f.calls = append(f.calls, "reject-sources")
	return 1, nil
}

func (f *fakeStories) ClearScam(context.Context, string) error {
	f.calls = append(f.calls, "clear-scam")
	if f.missing {
		return stories.ErrStoryNotFound
	}
	return nil
}

func (f *fakeStories) SetMisleading(context.Context, string, bool) error {
	f.calls = append(f.calls, "misleading")
	return nil
}

func (f *fakeStories) SetTitle(context.Context, string, string) error {
	f.calls = append(f.calls, "title")
	return nil
}

func (f *fakeStories) Unlink(context.Context, string) (string, error) {
	f.calls = append(f.calls, "unlink")
	if f.missing {
		return "", posts.ErrNotFound
	}
	return f.linked, nil
}

func (f *fakeStories) MuteVoter(context.Context, string, bool) error {
	f.calls = append(f.calls, "mute")
	return nil
}

func runStoryCmd(f *fakeStories, stdin string, args ...string) (int, string, string) {
	return runStoryCmdWith(f, &fakeStaff{}, &memAudit{}, stdin, args...)
}

func runStoryCmdWith(f *fakeStories, staff *fakeStaff, audit *memAudit, stdin string, args ...string) (int, string, string) {
	var out, errOut bytes.Buffer
	opened := false
	open := func(context.Context, string) (*backends, error) {
		opened = true
		return &backends{stories: f, staff: staff, audit: audit, close: func() {}}, nil
	}
	now := func() time.Time { return time.Unix(1_000_000, 0) }
	code := run(context.Background(), append([]string{"story"}, args...), strings.NewReader(stdin), &out, &errOut, open, now)
	if code == 2 && opened {
		panic("a usage error opened the backends")
	}
	return code, out.String(), errOut.String()
}

func TestStoryCommandUsageErrors(t *testing.T) {
	for _, args := range [][]string{
		{},
		{"nope", "--project", "p-dev"},
		{"queue"},
		{"queue", "--project", "p-dev", "--title", "x"},
		{"queue", "--project", "p-dev", "--limit", "500"},
		{"review", testNodeID, "--project", "p-dev"},
		{"review", testNodeID, "approve", "--project", "p-dev"},
		{"review", "abc", "publish", "--project", "p-dev"},
		{"scam", testStoryID, "--project", "p-dev"},
		{"misleading", testStoryID, "maybe", "--project", "p-dev"},
		{"unlink", "--project", "p-dev"},
		{"mute-voter", "on", "--project", "p-dev"},
		{"clear-scam", testStoryID, "extra", "--project", "p-dev"},
	} {
		f := &fakeStories{}
		if code, _, _ := runStoryCmd(f, "", args...); code != 2 || len(f.calls) > 0 {
			t.Errorf("%q: code %d calls %v, want a usage error and no call", args, code, f.calls)
		}
	}
}

func TestStoryCommands(t *testing.T) {
	f := &fakeStories{}
	code, out, errOut := runStoryCmd(f, "", "review", testNodeID, "reject", "--project", "p-dev")
	if code != 0 || f.review != stories.ReviewReject || !strings.Contains(out, "accounts_muted=1") || !strings.Contains(out, "audit: story review project=p-dev") {
		t.Fatalf("review: %d %q %q", code, out, errOut)
	}
	code, out, _ = runStoryCmd(f, "", "scam", testStoryID, "--link", "scam.example", "--link", "https://x.example/win", "--project", "p-dev")
	if code != 0 || len(f.links) != 2 || !strings.Contains(out, "links=2") || !strings.Contains(out, "scam_source_notes_rejected=1") {
		t.Fatalf("scam: %d %q %v", code, out, f.links)
	}
	f.linked = testStoryID
	code, out, _ = runStoryCmd(f, "", "unlink", storyTestPostID, "--project", "p-dev")
	if code != 0 || !strings.Contains(out, "wrote=true") {
		t.Fatalf("unlink: %d %q", code, out)
	}
	code, out, _ = runStoryCmd(f, "", "queue", "--project", "p-dev")
	if code != 0 || !strings.Contains(out, "why=flagged") || !strings.Contains(out, "source=example.com") {
		t.Fatalf("queue: %d %q", code, out)
	}
	code, out, _ = runStoryCmd(f, "", "counts", "--project", "p-dev")
	if code != 0 || !strings.Contains(out, "stories=2\n") || !strings.Contains(out, "nodes=5\n") {
		t.Fatalf("counts: %d %q", code, out)
	}
	const uid = "abcdefghijklmnopqrstuvwxyz12"
	code, out, _ = runStoryCmd(f, "", "mute-voter", "on", "--user", uid, "--project", "p-dev")
	if code != 0 || strings.Contains(out, uid) || !strings.Contains(out, "uid_hash=") {
		t.Fatalf("mute-voter must print only the uid hash: %d %q", code, out)
	}
	for _, args := range [][]string{
		{"misleading", testStoryID, "on", "--project", "p-dev"},
		{"title", testStoryID, "--title", "Bridge closure", "--project", "p-dev"},
	} {
		if code, _, errOut = runStoryCmd(f, "", args...); code != 0 {
			t.Fatalf("%q: %d %q", args, code, errOut)
		}
	}
}

func TestStoryCommandMissingTargets(t *testing.T) {
	f := &fakeStories{missing: true}
	if code, _, errOut := runStoryCmd(f, "", "review", testNodeID, "publish", "--project", "p-dev"); code != 1 || !strings.Contains(errOut, "nothing written") {
		t.Fatalf("missing node: %d %q", code, errOut)
	}
	if code, _, errOut := runStoryCmd(f, "", "clear-scam", testStoryID, "--project", "p-dev"); code != 1 || !strings.Contains(errOut, "no such story") {
		t.Fatalf("missing story: %d %q", code, errOut)
	}
	if code, _, errOut := runStoryCmd(f, "", "unlink", storyTestPostID, "--project", "p-dev"); code != 1 || !strings.Contains(errOut, "no such post") {
		t.Fatalf("missing post: %d %q", code, errOut)
	}
}

func TestStoryCommandProdConfirmation(t *testing.T) {
	f := &fakeStories{}
	if code, _, _ := runStoryCmd(f, "wrong\n", "counts", "--project", "x-prod"); code != 1 || len(f.calls) > 0 {
		t.Fatalf("prod without confirmation: %d %v", code, f.calls)
	}
}

// Full Story audit P1-6: the story levers run as a staff member whose role allows them, and every write is recorded
// in the moderation audit log, not only printed.
func TestStoryCommandNeedsAStaffRole(t *testing.T) {
	f := &fakeStories{}
	staff := &fakeStaff{roles: map[string]moderation.StaffRole{}} // testActorUID holds no role
	code, _, errOut := runStoryCmdWith(f, staff, &memAudit{}, "", "scam", testStoryID, "--link", "scam.example", "--project", "p-dev")
	if code != 1 || len(f.calls) > 0 || !strings.Contains(errOut, "may not do this") {
		t.Fatalf("an actor without a role: %d %v %q", code, f.calls, errOut)
	}
}

func TestStoryWritesAreAudited(t *testing.T) {
	f := &fakeStories{}
	audit := &memAudit{}
	for _, args := range [][]string{
		{"scam", testStoryID, "--link", "scam.example", "--project", "p-dev"},
		{"review", testNodeID, "reject", "--project", "p-dev"},
		{"unlink", storyTestPostID, "--project", "p-dev"},
		{"mute-voter", "on", "--user", "abcdefghijklmnopqrstuvwxyz12", "--project", "p-dev"},
		{"queue", "--project", "p-dev"},
	} {
		if code, _, errOut := runStoryCmdWith(f, &fakeStaff{}, audit, "", args...); code != 0 {
			t.Fatalf("%q: %d %q", args, code, errOut)
		}
	}
	want := []struct {
		t  moderation.TargetType
		id string
	}{{"STORY", testStoryID}, {"STORY_NODE", testNodeID}, {moderation.TargetPost, storyTestPostID}, {moderation.TargetAccount, "abcdefghijklmnopqrstuvwxyz12"}}
	if len(audit.entries) != len(want) {
		t.Fatalf("audit entries = %d, want %d (the read-only queue writes none)", len(audit.entries), len(want))
	}
	for i, w := range want {
		e := audit.entries[i]
		if e.TargetType != w.t || e.TargetID != w.id || e.Actor.UID != testActorUID || e.Action != moderation.AuditEnforcement || e.Outcome != moderation.AuditOutcomeOK {
			t.Errorf("entry %d = %+v, want %s:%s by %s", i, e, w.t, w.id, testActorUID)
		}
	}
	if !strings.HasPrefix(audit.entries[0].Command, "story scam") || audit.entries[0].Note != "links=1 title_set=false" {
		t.Errorf("scam entry = %+v", audit.entries[0])
	}
}

func TestFailedStoryWriteIsAuditedAsFailed(t *testing.T) {
	f := &fakeStories{missing: true}
	audit := &memAudit{}
	if code, _, _ := runStoryCmdWith(f, &fakeStaff{}, audit, "", "clear-scam", testStoryID, "--project", "p-dev"); code != 1 {
		t.Fatalf("missing story: %d", code)
	}
	if len(audit.entries) != 1 || audit.entries[0].Outcome != moderation.AuditOutcomeFailed {
		t.Fatalf("a failed write is recorded as failed: %+v", audit.entries)
	}
}
