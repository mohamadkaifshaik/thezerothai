package notifications

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"log/slog"
	"strconv"
	"strings"
	"testing"
	"time"
)

func TestPrepare(t *testing.T) {
	tests := []struct {
		name  string
		ev    Event
		flags FlagChecker
		want  [][]string // recipients per chunk; nil = nothing to send
	}{
		{"plain follow", Event{Type: TypeFollow, ActorID: "a", RecipientIDs: []string{"b"}}, allFlags{}, [][]string{{"b"}}},
		{"self dropped", Event{Type: TypeFollow, ActorID: "a", RecipientIDs: []string{"a"}}, allFlags{}, nil},
		{"duplicates and empties dropped", Event{Type: TypeFollow, ActorID: "a", RecipientIDs: []string{"b", "", "b"}}, allFlags{}, [][]string{{"b"}}},
		{"flag off for some recipients", Event{Type: TypeMention, ActorID: "a", PostID: postA, RecipientIDs: []string{"b", "c"}}, fakeFlags{"c": true}, [][]string{{"c"}}},
		{"flag off for everyone", Event{Type: TypeFollow, ActorID: "a", RecipientIDs: []string{"b"}}, fakeFlags{}, nil},
		{"nil flag checker means on", Event{Type: TypeFollow, ActorID: "a", RecipientIDs: []string{"b"}}, nil, [][]string{{"b"}}},
		{"split into chunks of 10, in order", Event{Type: TypeMention, ActorID: "a", PostID: postA, RecipientIDs: strings.Split("b1,b2,b3,b4,b5,b6,b7,b8,b9,b10,b11,b12", ",")}, allFlags{},
			[][]string{strings.Split("b1,b2,b3,b4,b5,b6,b7,b8,b9,b10", ","), {"b11", "b12"}}},
		{"exactly 10 is one chunk", Event{Type: TypeMention, ActorID: "a", PostID: postA, RecipientIDs: strings.Split("b1,b2,b3,b4,b5,b6,b7,b8,b9,b10", ",")}, allFlags{},
			[][]string{strings.Split("b1,b2,b3,b4,b5,b6,b7,b8,b9,b10", ",")}},
		{"post required for mention", Event{Type: TypeMention, ActorID: "a", RecipientIDs: []string{"b"}}, allFlags{}, nil},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			got, truncated := prepare(tt.ev, tt.flags, t0)
			if truncated {
				t.Error("truncated = true, want false")
			}
			if len(got) != len(tt.want) {
				t.Fatalf("chunks = %d (%v), want %d", len(got), got, len(tt.want))
			}
			for i, c := range got {
				if strings.Join(c.RecipientIDs, ",") != strings.Join(tt.want[i], ",") {
					t.Errorf("chunk %d recipients = %v, want %v", i, c.RecipientIDs, tt.want[i])
				}
				if tt.ev.At.IsZero() && !c.At.Equal(t0) {
					t.Errorf("chunk %d At = %v, want the emitter clock", i, c.At)
				}
				if c.Type != tt.ev.Type || c.ActorID != tt.ev.ActorID || c.PostID != tt.ev.PostID {
					t.Errorf("chunk %d = %+v, want the event's other fields", i, c)
				}
			}
		})
	}
}

// groupOf returns n distinct valid-looking uids g1..gn.
func groupOf(n int) []string {
	out := make([]string, n)
	for i := range out {
		out[i] = "g" + strconv.Itoa(i+1)
	}
	return out
}

// TestPrepare_CutsAtMaxRecipientsPerEmit: past MaxRecipientsPerEmit the list is cut (reported), never silently at 10.
func TestPrepare_CutsAtMaxRecipientsPerEmit(t *testing.T) {
	ev := Event{Type: TypeGroupSync, ActorID: "a", RecipientIDs: groupOf(MaxRecipientsPerEmit + 5), ConversationID: convA}
	chunks, truncated := prepare(ev, messagingFlags{}, t0)
	if !truncated {
		t.Error("truncated = false, want true")
	}
	n := 0
	for _, c := range chunks {
		n += len(c.RecipientIDs)
	}
	if n != MaxRecipientsPerEmit || len(chunks) != MaxRecipientsPerEmit/MaxRecipientsPerEvent {
		t.Errorf("recipients = %d in %d chunks, want %d", n, len(chunks), MaxRecipientsPerEmit)
	}
}

// TestPubSubEmitter_GroupSyncReachesEveryMember (P0-4): a 32-member group's sync nudge used to reach 10 members.
// Every member now gets one, in chunks of at most MaxRecipientsPerEvent, each one valid for the fan-out.
func TestPubSubEmitter_GroupSyncReachesEveryMember(t *testing.T) {
	pub := &fakePublisher{}
	members := append([]string{"a"}, groupOf(31)...) // the actor's own devices are a recipient of a sync nudge
	mustNoErr(t, NewPubSubEmitter(pub, messagingFlags{}, nil).Emit(context.Background(),
		Event{Type: TypeGroupSync, ActorID: "a", RecipientIDs: members, ConversationID: convA, At: t0}))
	if len(pub.data) != 4 {
		t.Fatalf("publishes = %d, want 4 (10+10+10+2)", len(pub.data))
	}
	got := map[string]bool{}
	for _, d := range pub.data {
		var m wireEvent
		mustNoErr(t, json.Unmarshal(d, &m))
		if len(m.RecipientIDs) > MaxRecipientsPerEvent || m.Type != TypeGroupSync || m.ConversationID != convA {
			t.Errorf("chunk = %+v", m)
		}
		for _, r := range m.RecipientIDs {
			if got[r] {
				t.Errorf("%s in two chunks", r)
			}
			got[r] = true
		}
	}
	for _, r := range members {
		if !got[r] {
			t.Errorf("member %s got no nudge", r)
		}
	}
}

// TestPubSubEmitter_ChunksPublishIndependently: a failed chunk does not stop the others, and the error is returned.
func TestPubSubEmitter_ChunksPublishIndependently(t *testing.T) {
	pub := &fakePublisher{failFirst: 1}
	err := NewPubSubEmitter(pub, allFlags{}, slog.New(slog.NewJSONHandler(&bytes.Buffer{}, nil))).Emit(context.Background(),
		Event{Type: TypeCommunityJoinRequest, ActorID: "a", RecipientIDs: groupOf(11), CommunityID: postA, At: t0})
	if !errors.Is(err, errBoom) {
		t.Fatalf("err = %v, want the failed chunk's error", err)
	}
	if len(pub.data) != 1 {
		t.Errorf("published = %d, want the second chunk", len(pub.data))
	}
}

// TestPubSubEmitter_LogsTruncation: a list past MaxRecipientsPerEmit is logged (hashed actor), not silently cut.
func TestPubSubEmitter_LogsTruncation(t *testing.T) {
	var buf bytes.Buffer
	pub := &fakePublisher{}
	mustNoErr(t, NewPubSubEmitter(pub, messagingFlags{}, slog.New(slog.NewJSONHandler(&buf, nil))).Emit(context.Background(),
		Event{Type: TypeGroupSync, ActorID: "alice", RecipientIDs: groupOf(MaxRecipientsPerEmit + 1), ConversationID: convA, At: t0}))
	if !strings.Contains(buf.String(), "notification_recipients_truncated") || strings.Contains(buf.String(), `"alice"`) {
		t.Errorf("log = %s", buf.String())
	}
}

// TestInlineEmitter_DeliversEveryChunk: inline delivery splits the same way.
func TestInlineEmitter_DeliversEveryChunk(t *testing.T) {
	r := newRig(t, nil)
	recips := groupOf(12)
	for _, uid := range recips {
		r.dir.profiles[uid] = newDirectory(uid).profiles[uid]
	}
	em := NewInlineEmitter(r.f, allFlags{}, nil)
	mustNoErr(t, em.Emit(context.Background(), Event{Type: TypeMention, ActorID: "alice", PostID: postA, RecipientIDs: recips, At: t0}))
	em.Wait()
	for _, uid := range recips {
		if len(r.repo.rows[uid]) != 1 {
			t.Errorf("%s rows = %v, want one mention row", uid, r.repo.rows[uid])
		}
	}
}

func TestPubSubEmitter(t *testing.T) {
	t.Run("publishes one compact message", func(t *testing.T) {
		pub := &fakePublisher{}
		em := NewPubSubEmitter(pub, allFlags{}, nil)
		em.now = func() time.Time { return t0 }
		mustNoErr(t, em.Emit(context.Background(), Event{Type: TypeMention, ActorID: "alice", RecipientIDs: []string{"bob", "carol"}, PostID: postA}))
		if len(pub.data) != 1 {
			t.Fatalf("publishes = %d", len(pub.data))
		}
		if len(pub.data[0]) > 400 {
			t.Errorf("message is %d bytes, want < 400", len(pub.data[0]))
		}
		var m wireEvent
		mustNoErr(t, json.Unmarshal(pub.data[0], &m))
		if m.V != eventVersion || m.Type != TypeMention || m.ActorID != "alice" || len(m.RecipientIDs) != 2 || m.PostID != postA || m.AtMillis != t0.UnixMilli() {
			t.Errorf("message = %+v", m)
		}
		if strings.Contains(string(pub.data[0]), "text") {
			t.Errorf("the event must carry no post text: %s", pub.data[0])
		}
	})
	t.Run("nothing eligible publishes nothing", func(t *testing.T) {
		pub := &fakePublisher{}
		em := NewPubSubEmitter(pub, fakeFlags{}, nil)
		mustNoErr(t, em.Emit(context.Background(), Event{Type: TypeFollow, ActorID: "alice", RecipientIDs: []string{"bob"}}))
		if len(pub.data) != 0 {
			t.Errorf("publishes = %d, want 0 (flag off)", len(pub.data))
		}
	})
	t.Run("a publish failure is logged and returned", func(t *testing.T) {
		var buf bytes.Buffer
		em := NewPubSubEmitter(&fakePublisher{err: errBoom}, allFlags{}, slog.New(slog.NewJSONHandler(&buf, nil)))
		err := em.Emit(context.Background(), Event{Type: TypeFollow, ActorID: "alice", RecipientIDs: []string{"bob"}})
		if !errors.Is(err, errBoom) {
			t.Fatalf("err = %v", err)
		}
		if !strings.Contains(buf.String(), "notification_publish_failed") || strings.Contains(buf.String(), `"alice"`) {
			t.Errorf("log = %s (want the failure line, with a hashed actor)", buf.String())
		}
	})
	t.Run("a publish error naming the actor is scrubbed", func(t *testing.T) {
		const actor = "ActorUidAbCdEfGhIjKl1234"
		var buf bytes.Buffer
		pubErr := errors.New("rpc error: documents/users/" + actor + " publish " + actor)
		em := NewPubSubEmitter(&fakePublisher{err: pubErr}, allFlags{}, slog.New(slog.NewJSONHandler(&buf, nil)))
		if err := em.Emit(context.Background(), Event{Type: TypeFollow, ActorID: actor, RecipientIDs: []string{"bob"}}); !errors.Is(err, pubErr) {
			t.Fatalf("err = %v", err)
		}
		if strings.Contains(buf.String(), actor) || !strings.Contains(buf.String(), "rpc error: <redacted>") {
			t.Errorf("log = %s (want the scrubbed cause, no raw actor uid)", buf.String())
		}
	})
}

func TestInlineEmitter(t *testing.T) {
	t.Run("delivers in process", func(t *testing.T) {
		r := newRig(t, nil)
		em := NewInlineEmitter(r.f, allFlags{}, nil)
		mustNoErr(t, em.Emit(context.Background(), Event{Type: TypeFollow, ActorID: "alice", RecipientIDs: []string{"bob"}, At: t0}))
		em.Wait()
		if _, ok := r.repo.rows["bob"]["follow_alice"]; !ok {
			t.Fatalf("rows = %+v", r.repo.rows)
		}
	})
	t.Run("the delivery outlives the producer's cancelled context", func(t *testing.T) {
		r := newRig(t, nil)
		ctx, cancel := context.WithCancel(context.Background())
		cancel() // the request that produced the event is already over
		em := NewInlineEmitter(r.f, allFlags{}, nil)
		mustNoErr(t, em.Emit(ctx, Event{Type: TypeFollow, ActorID: "alice", RecipientIDs: []string{"bob"}, At: t0}))
		em.Wait()
		if _, ok := r.repo.rows["bob"]["follow_alice"]; !ok {
			t.Fatalf("a cancelled producer context ended the delivery: rows = %+v", r.repo.rows)
		}
	})
	t.Run("work is bounded: a full emitter drops instead of spawning", func(t *testing.T) {
		r := newRig(t, nil)
		var buf bytes.Buffer
		em := NewInlineEmitter(r.f, allFlags{}, slog.New(slog.NewJSONHandler(&buf, nil)))
		for i := 0; i < maxInlineDeliveries; i++ {
			em.sem <- struct{}{}
		}
		mustNoErr(t, em.Emit(context.Background(), Event{Type: TypeFollow, ActorID: "alice", RecipientIDs: []string{"bob"}, At: t0}))
		em.Wait()
		if len(r.repo.rows) != 0 || !strings.Contains(buf.String(), "notification_inline_dropped") {
			t.Errorf("rows = %v log = %s", r.repo.rows, buf.String())
		}
	})
}

func TestNopEmitter(t *testing.T) {
	if err := (NopEmitter{}).Emit(context.Background(), Event{}); err != nil {
		t.Fatal(err)
	}
}

func TestType(t *testing.T) {
	for _, ty := range []Type{TypeFollow, TypeMention, TypeReply, TypeLike, TypeRepost, TypeQuote, TypeFollowRequest, TypeFollowAccepted, TypeMessage, TypeBeaconRequest, TypeBeaconAccepted, TypeBeaconCancelled, TypeBeaconUpdated} {
		if !ty.Valid() {
			t.Errorf("%s not valid", ty)
		}
		if got, want := ty.needsPost(), ty != TypeFollow && ty != TypeFollowRequest && ty != TypeFollowAccepted && ty != TypeMessage && !ty.needsBeacon(); got != want {
			t.Errorf("%s needsPost = %v", ty, got)
		}
		if got, want := ty.needsBeacon(), ty == TypeBeaconRequest || ty == TypeBeaconAccepted || ty == TypeBeaconCancelled || ty == TypeBeaconUpdated; got != want {
			t.Errorf("%s needsBeacon = %v", ty, got)
		}
	}
	if Type("").Valid() || Type("poke").Valid() {
		t.Error("unknown types must be invalid")
	}
}

// TestRecipientCap_Exemptions (B07, F28, P0-3): an over-cap actor's beacon_cancelled and beacon_updated events and every
// push-only messaging event are published and not charged; every other type, including the other beacon types, is still
// capped.
func TestRecipientCap_Exemptions(t *testing.T) {
	for _, tt := range []struct {
		ev   Event
		want bool
	}{
		{Event{Type: TypeBeaconCancelled, ActorID: "alice", RecipientIDs: []string{"bob"}, BeaconID: beaconA}, true},
		{Event{Type: TypeBeaconUpdated, ActorID: "alice", RecipientIDs: []string{"bob"}, BeaconID: beaconA}, true},
		{Event{Type: TypeMessage, ActorID: "alice", RecipientIDs: []string{"bob"}, ConversationID: convA}, true},
		{Event{Type: TypeGroupMessage, ActorID: "alice", RecipientIDs: []string{"bob"}, ConversationID: convA}, true},
		{Event{Type: TypeMessageSync, ActorID: "alice", RecipientIDs: []string{"bob"}, ConversationID: convA}, true},
		{Event{Type: TypeMessageRead, ActorID: "alice", RecipientIDs: []string{"bob"}, ConversationID: convA}, true},
		{Event{Type: TypeGroupSync, ActorID: "alice", RecipientIDs: []string{"bob"}, ConversationID: convA}, true},
		{Event{Type: TypeBeaconRequest, ActorID: "alice", RecipientIDs: []string{"bob"}, BeaconID: beaconA}, false},
		{Event{Type: TypeBeaconAccepted, ActorID: "alice", RecipientIDs: []string{"bob"}, BeaconID: beaconA}, false},
		{Event{Type: TypeMention, ActorID: "alice", RecipientIDs: []string{"bob"}, PostID: postA}, false},
		{Event{Type: TypeFollow, ActorID: "alice", RecipientIDs: []string{"bob"}}, false},
	} {
		t.Run(string(tt.ev.Type), func(t *testing.T) {
			c := NewRecipientCap(1, 1, nil)
			if ok, _, _ := c.Admit("alice", 1); !ok {
				t.Fatal("pre-spend refused")
			}
			pub := &fakePublisher{}
			mustNoErr(t, NewPubSubEmitter(pub, messagingFlags{}, nil).WithRecipientCap(c).Emit(context.Background(), tt.ev))
			if got := len(pub.data) == 1; got != tt.want {
				t.Errorf("published = %v, want %v", got, tt.want)
			}
		})
	}
}
