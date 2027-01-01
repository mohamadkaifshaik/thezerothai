package notifications

import (
	"context"
	"fmt"
	"strings"
	"testing"
	"time"
)

// A milestone is something nobody did: one row per milestone however often it is delivered, no actor on the row, the wire
// or the push, and never to anyone but the account it is about.
func TestStoryImpactRowNamesNobody(t *testing.T) {
	r := newRig(t, nil)
	r.addDevice("bob", "d1", "tok-b")
	ev := Event{Type: TypeStoryImpact, ActorID: "bob", RecipientIDs: []string{"bob"}, Milestone: 250, At: t0}
	for range 2 {
		_, err := r.f.Deliver(context.Background(), ev)
		mustNoErr(t, err)
	}
	row, ok := r.repo.rows["bob"]["story_impact_250"]
	if !ok || len(r.repo.rows["bob"]) != 1 || row.Actor != (Actor{}) || len(row.ActorIDs) != 0 || row.Milestone != 250 {
		t.Fatalf("rows = %+v", r.repo.rows["bob"])
	}
	if len(r.sender.sent) != 1 || strings.Contains(fmt.Sprintf("%+v", buildMessage("tok", r.sender.sent[0].Push).Data), "bob") {
		t.Fatalf("pushes = %+v", r.sender.sent)
	}
	got, err := newService(r.repo, r.dir, &fakeSeen{}, func() time.Time { return t0.Add(time.Hour) }).List(context.Background(), "bob", ListInput{})
	mustNoErr(t, err)
	if len(got.Notifications) != 1 {
		t.Fatalf("listed = %+v", got.Notifications)
	}
	if p := ToProto(got.Notifications[0]); p.Actor != nil || p.ActorCount != 0 || p.Milestone != 250 {
		t.Fatalf("wire = %v", p)
	}

	for name, bad := range map[string]Event{
		"to someone else": {Type: TypeStoryImpact, ActorID: "alice", RecipientIDs: []string{"bob"}, Milestone: 10, At: t0},
		"no milestone":    {Type: TypeStoryImpact, ActorID: "bob", RecipientIDs: []string{"bob"}, At: t0},
	} {
		if validateEvent(bad) == "" {
			t.Errorf("%s: accepted", name)
		}
	}
}

// Raters decide together, so the three notices about a note name nobody either. Each says its thing once: a second
// delivery, or the same outcome reached again days later, adds no row and no push.
func TestStoryNoteNoticesNameNobodyAndComeOnce(t *testing.T) {
	const note = "1000000000000000777"
	for ty, want := range map[Type]struct {
		event Event
		id    string
	}{
		TypeStoryContextOnPost: {Event{PostID: postA}, "story_context_" + postA},
		TypeStoryNotePublished: {Event{PostID: postA, NoteID: note}, "story_note_published_" + note},
		TypeStoryNoteDeclined:  {Event{PostID: postA, NoteID: note}, "story_note_declined_" + note},
	} {
		r := newRig(t, nil)
		r.addDevice("bob", "d1", "tok-b")
		ev := want.event
		ev.Type, ev.ActorID, ev.RecipientIDs = ty, "bob", []string{"bob"}
		for day := range 2 {
			ev.At = t0.AddDate(0, 0, day)
			_, err := r.f.Deliver(context.Background(), ev)
			mustNoErr(t, err)
		}
		row, ok := r.repo.rows["bob"][want.id]
		if !ok || len(r.repo.rows["bob"]) != 1 || row.Actor != (Actor{}) || len(row.ActorIDs) != 0 || row.PostID != postA {
			t.Errorf("%s: rows = %+v", ty, r.repo.rows["bob"])
		}
		if len(r.sender.sent) != 1 {
			t.Fatalf("%s: %d pushes, want 1", ty, len(r.sender.sent))
		}
		if data := buildMessage("tok", r.sender.sent[0].Push).Data; len(data) != 3 || data["postId"] != postA || data["notificationId"] != want.id {
			t.Errorf("%s: push data = %v", ty, data)
		}
		if p := ToProto(row); p.Actor != nil || p.ActorCount != 0 || p.PostId != postA || typeToProto(ty) == 0 {
			t.Errorf("%s: wire = %v", ty, p)
		}
		if ty.needsNote() {
			if ev.NoteID = ""; validateEvent(ev) == "" {
				t.Errorf("%s without a note: accepted", ty)
			}
		}
		if ev.NoteID, ev.PostID = note, ""; validateEvent(ev) == "" {
			t.Errorf("%s without a post: accepted", ty)
		}
	}
}
