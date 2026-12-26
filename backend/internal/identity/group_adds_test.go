package identity

import (
	"context"
	"encoding/json"
	"strings"
	"testing"
)

// "Let people add you to groups": Profile.group_adds_off and UpdateProfile.group_adds_off, never gated.
func TestUpdateProfile_GroupAddsOff(t *testing.T) {
	e := newExtrasEnv(t, nil)
	ctx := context.Background()
	before := e.repo.updateWrites
	if _, err := e.update(ctx, UpdateProfileParams{GroupAddsOff: boolPtr(false)}); err != nil || e.repo.updateWrites != before {
		t.Fatalf("setting the default: %v, writes +%d", err, e.repo.updateWrites-before)
	}
	p, err := e.update(ctx, UpdateProfileParams{GroupAddsOff: boolPtr(true)})
	if err != nil || !p.GroupAddsOff || !e.repo.profiles[extrasUID].GroupAddsOff {
		t.Fatalf("off: %+v, %v", p, err)
	}
	// Another change leaves it alone.
	if p, err = e.update(ctx, UpdateProfileParams{Bio: new("hello")}); err != nil || !p.GroupAddsOff {
		t.Fatalf("after another change: %+v, %v", p, err)
	}

	self, err := e.svc.GetProfile(ctx, extrasUID, ProfileTarget{UserID: extrasUID})
	if err != nil || !self.GroupAddsOff {
		t.Fatalf("owner view: %+v, %v", self, err)
	}
	other, err := e.svc.GetProfile(ctx, "viewer", ProfileTarget{UserID: extrasUID})
	if err != nil || other.GroupAddsOff {
		t.Errorf("another user sees the setting: %+v, %v", other, err)
	}

	if p, err = e.update(ctx, UpdateProfileParams{GroupAddsOff: boolPtr(false)}); err != nil || p.GroupAddsOff {
		t.Errorf("on again: %+v, %v", p, err)
	}
}

func TestGroupAddsOff_StoredSentAndExported(t *testing.T) {
	for _, off := range []bool{true, false} {
		p := Profile{UserID: "u", GroupAddsOff: off}
		if d := profileToDoc(p); d.GroupAddsOff != off || d.toProfile("u").GroupAddsOff != off {
			t.Errorf("%v: doc = %+v", off, d)
		}
		if toProtoProfile(p).GetGroupAddsOff() != off {
			t.Errorf("%v: missing from the wire profile", off)
		}
		raw, err := json.Marshal(profileSection(p))
		if err != nil {
			t.Fatal(err)
		}
		if got := strings.Contains(string(raw), `"groupAddsOff":true`); got != off {
			t.Errorf("%v: export %s", off, raw)
		}
	}
}
