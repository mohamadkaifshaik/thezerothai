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
