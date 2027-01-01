package apiserver

import (
	"context"
	"errors"
	"io"
	"log/slog"
	"slices"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/graph"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/internal/notifications"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/internal/stories"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/outbox"
)

type peopleDirectory struct {
	identity.Directory
	profiles map[string]identity.Profile
}

func (d peopleDirectory) GetProfiles(_ context.Context, uids []string) (map[string]identity.Profile, error) {
	out := map[string]identity.Profile{}
	for _, uid := range uids {
		if p, ok := d.profiles[uid]; ok {
			out[uid] = p
		}
	}
	return out, nil
}

type peopleGraph struct {
	snap     graph.Snapshot
	err      error
	blockers map[string]bool
}

func (g peopleGraph) Snapshot(context.Context, string) (graph.Snapshot, error) { return g.snap, g.err }

func (g peopleGraph) BlockersAmong(context.Context, string, []string) (map[string]bool, error) {
	return g.blockers, nil
}

// An author who asked to be named is still not named to someone on either side of a block, to someone who muted them, or
// once the account is gone. Not knowing is an error (the caller shows no names), never a name.
func TestStoryPeopleHidesBlockedMutedAndGoneAuthors(t *testing.T) {
	dir := peopleDirectory{profiles: map[string]identity.Profile{}}
	for _, uid := range []string{"viewer", "open", "blocked", "blocker", "muted", "overflow"} {
		dir.profiles[uid] = identity.Profile{UserID: uid, Handle: "h_" + uid}
	}
	g := peopleGraph{snap: graph.Snapshot{
		Blocked: map[string]bool{"blocked": true}, BlockedBy: map[string]bool{"blocker": true}, Muted: map[string]bool{"muted": true},
	}}
	all := []string{"viewer", "open", "blocked", "blocker", "muted", "gone"}
	visible := func(p storyPeople, uids []string) []string {
		t.Helper()
		got, err := p.Visible(context.Background(), "viewer", uids)
		if err != nil {
			t.Fatal(err)
		}
		var out []string
		for uid := range got {
			out = append(out, uid)
		}
		slices.Sort(out)
		return out
	}
	if got := visible(storyPeople{dir: dir, graph: g}, all); !slices.Equal(got, []string{"open", "viewer"}) {
		t.Fatalf("visible = %v", got)
	}
	// A viewer blocked by more accounts than the snapshot holds: asked for in full, and nobody is named without the answer.
	g.snap.BlockedByOverflow, g.blockers = true, map[string]bool{"overflow": true}
	if got := visible(storyPeople{dir: dir, graph: g, blocks: g}, []string{"open", "overflow"}); !slices.Equal(got, []string{"open"}) {
		t.Fatalf("visible after an overflow = %v", got)
	}
	if got := visible(storyPeople{dir: dir, graph: g}, []string{"open", "overflow"}); len(got) != 0 {
		t.Fatalf("named without the block lookup: %v", got)
	}
	g.err = errors.New("down")
	if _, err := (storyPeople{dir: dir, graph: g}).Visible(context.Background(), "viewer", all); err == nil {
		t.Fatal("a failed snapshot named people")
	}
}

type milestoneEmitter struct {
	events []notifications.Event
	err    error
}

func (e *milestoneEmitter) Emit(_ context.Context, ev notifications.Event) error {
	e.events = append(e.events, ev)
	return e.err
}

// A milestone reaches its own account only, and a failed hand-off is an error so that the outbox keeps it.
func TestMilestoneOutboxHandler(t *testing.T) {
	em := &milestoneEmitter{}
	h := milestoneOutboxHandler(&emitterSlot{em: em}, slog.New(slog.NewTextHandler(io.Discard, nil)))
	item := outbox.Item{Entry: outbox.Entry{Kind: stories.MilestoneOutboxKind, UID: "u1", Payload: []byte(`{"userId":"u1","milestone":250,"atMillis":1000}`)}}
	if err := h(context.Background(), item); err != nil || len(em.events) != 1 {
		t.Fatalf("%v %+v", err, em.events)
	}
	ev := em.events[0]
	if ev.Type != notifications.TypeStoryImpact || ev.ActorID != "u1" || !slices.Equal(ev.RecipientIDs, []string{"u1"}) ||
		ev.Milestone != 250 || !ev.At.Equal(time.UnixMilli(1000)) {
		t.Fatalf("event = %+v", ev)
	}
	em.err = errors.New("pubsub down")
	if h(context.Background(), item) == nil {
		t.Fatal("a failed hand-off was dropped")
	}
	item.Payload = []byte(`{"userId":"u1","milestone":251}`)
	if err := h(context.Background(), item); err != nil {
		t.Fatalf("a malformed payload would retry for ever: %v", err)
	}
}

// A failed follow-up of a published or dismissed note runs again: a dismissed one tells its author only, and each account
// is told about itself, with the note in the row's key.
func TestStoryOutcomeOutboxHandler(t *testing.T) {
	em := &milestoneEmitter{}
	o := newStoryOutcomes(nil, nil, posts.NewFirestoreRepo(nil), &emitterSlot{em: em}, flags.NewRegistry(flags.Spec{Name: stories.FlagName, Mode: flags.On}))
	h := storyOutcomeOutboxHandler(o, slog.New(slog.NewTextHandler(io.Discard, nil)))
	item := outbox.Item{Entry: outbox.Entry{Kind: stories.OutcomeOutboxKind, UID: "u1", Payload: []byte(
		`{"nodeId":"1000000000000000001","storyId":"1000000000000000002","postId":"1000000000000000003","noteAuthorId":"u1","postAuthorId":"u2","published":false,"atMillis":1000}`)}}
	if err := h(context.Background(), item); err != nil || len(em.events) != 1 {
		t.Fatalf("%v %+v", err, em.events)
	}
	ev := em.events[0]
	if ev.Type != notifications.TypeStoryNoteDeclined || ev.ActorID != "u1" || !slices.Equal(ev.RecipientIDs, []string{"u1"}) ||
		ev.PostID != "1000000000000000003" || ev.NoteID != "1000000000000000001" || !ev.At.Equal(time.UnixMilli(1000)) {
		t.Fatalf("event = %+v", ev)
	}
	em.err = errors.New("pubsub down")
	if h(context.Background(), item) == nil {
		t.Fatal("a failed follow-up was dropped")
	}
	item.Payload = []byte(`{"nodeId":"nope"}`)
	if err := h(context.Background(), item); err != nil {
		t.Fatalf("a malformed payload would retry for ever: %v", err)
	}
}

// Every notice has a notification of its own that names nobody.
func TestStoryNoticesAreNotifications(t *testing.T) {
	for _, n := range []stories.OutcomeNotice{stories.NoticeContextOnPost, stories.NoticeNotePublished, stories.NoticeNoteDeclined} {
		if ty, ok := storyNoticeTypes[n]; !ok || !ty.Valid() {
			t.Errorf("notice %d: %q", n, ty)
		}
	}
}
