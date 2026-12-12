//go:build integration

package communities

import (
	"context"
	"slices"
	"testing"

	"errors"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
)

func apiCode(err error) connect.Code {
	var ae *apierr.Error
	if errors.As(err, &ae) {
		return ae.Code
	}
	return connect.CodeOf(err)
}

const modPostD = "0000000000000000814"

func (e *env) pin(uid string, n int, post string, pinned bool) (View, error) {
	return e.svc.SetCommunityPin(context.Background(), uid, PinInput{Key: key(n), CommunityID: modCID, PostID: post, Pinned: pinned})
}

// TestSetPin_PinOrderCapLogAndUnpin: owner and moderators pin listed root posts, newest first, up to MaxPins; each change logs PIN or
// UNPIN; a repeat writes nothing; a replay answers the stored community.
func TestSetPin_PinOrderCapLogAndUnpin(t *testing.T) {
	e := newModEnv(t)
	e.seedPost(t, modPostD, modCID, true)
	for i, p := range []string{modPostA, modPostB, modPostC} {
		uid := []string{"owner", "mod1", "mod2"}[i]
		if _, err := e.pin(uid, i+1, p, true); err != nil {
			t.Fatalf("pin %s by %s: %v", p, uid, err)
		}
	}
	c := e.community(t, modCID)
	if want := []string{modPostC, modPostB, modPostA}; !slices.Equal(c.PinnedPostIDs, want) {
		t.Fatalf("pins = %v, want newest first %v", c.PinnedPostIDs, want)
	}
	if len(c.Modlog) != 3 || c.Modlog[2].Action != ActionPin || c.Modlog[2].PostID != modPostC || c.Modlog[2].Actor != "mod2" {
		t.Errorf("modlog = %+v", c.Modlog)
	}
	// a fourth pin
	_, err := e.pin("owner", 4, modPostD, true)
	wantAPIErr(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_LIMIT_REACHED, map[string]string{"limit": LimitPins})
	// pinning one already pinned: the idempotency doc only
	if _, err := e.pin("owner", 5, modPostB, true); err != nil {
		t.Fatal(err)
	}
	if c = e.community(t, modCID); len(c.Modlog) != 3 {
		t.Errorf("a repeated pin logged: %d entries", len(c.Modlog))
	}
	// unpin, then the fourth fits
	v, err := e.pin("mod1", 6, modPostB, false)
	if err != nil || !slices.Equal(v.Community.PinnedPostIDs, []string{modPostC, modPostA}) || v.Role != RoleModerator {
		t.Fatalf("unpin = %+v, %v", v, err)
	}
	if _, err := e.pin("owner", 7, modPostD, true); err != nil {
		t.Fatal(err)
	}
	c = e.community(t, modCID)
	if !slices.Equal(c.PinnedPostIDs, []string{modPostD, modPostC, modPostA}) || c.Modlog[3].Action != ActionUnpin {
		t.Errorf("pins %v, log %+v", c.PinnedPostIDs, c.Modlog)
	}
	// a replay of the unpin answers the community as stored now
	v, err = e.pin("mod1", 6, modPostB, false)
	if err != nil || !slices.Equal(v.Community.PinnedPostIDs, c.PinnedPostIDs) {
		t.Errorf("replay = %v, %v, want the stored pins %v", v.Community.PinnedPostIDs, err, c.PinnedPostIDs)
	}
}

// TestSetPin_Refusals: a member, a hidden post, a post of another community and an ARCHIVED community are refused and write nothing.
func TestSetPin_Refusals(t *testing.T) {
	e := newModEnv(t)
	_, err := e.pin("member", 1, modPostA, true)
	wantReason(t, err, connect.CodePermissionDenied, commonv1.ErrorReason_ERROR_REASON_FORBIDDEN, "not_moderator")
	for i, p := range []string{modOutPst, "0000000000000000888"} {
		_, err = e.pin("owner", 2+i, p, true)
		if apiCode(err) != connect.CodeNotFound {
			t.Errorf("pin %s = %v, want NOT_FOUND", p, err)
		}
	}
	if err := e.hide(context.Background(), "owner", 5, modPostA); err != nil {
		t.Fatal(err)
	}
	if _, err = e.pin("owner", 6, modPostA, true); apiCode(err) != connect.CodeNotFound {
		t.Errorf("pin of a hidden post = %v, want NOT_FOUND", err)
	}
	if c := e.community(t, modCID); len(c.PinnedPostIDs) != 0 {
		t.Errorf("pins after refusals = %v", c.PinnedPostIDs)
	}
}

// TestHide_UnpinsAPinnedPost: a hide of a pinned post drops it from the pins in the hide's own write (one HIDE log entry, no UNPIN);
// a restore does not pin it again.
func TestHide_UnpinsAPinnedPost(t *testing.T) {
	e := newModEnv(t)
	for i, p := range []string{modPostA, modPostB} {
		if _, err := e.pin("owner", i+1, p, true); err != nil {
			t.Fatal(err)
		}
	}
	if err := e.hide(context.Background(), "mod1", 3, modPostA); err != nil {
		t.Fatal(err)
	}
	c := e.community(t, modCID)
	if !slices.Equal(c.PinnedPostIDs, []string{modPostB}) || c.Modlog[len(c.Modlog)-1].Action != ActionHide {
		t.Errorf("after the hide: pins %v, last log %+v", c.PinnedPostIDs, c.Modlog[len(c.Modlog)-1])
	}
	if got, _ := e.svc.Get(context.Background(), modCID); !slices.Equal(got.PinnedPostIDs, []string{modPostB}) {
		t.Errorf("cached pins = %v", got.PinnedPostIDs)
	}
	if err := e.restore(context.Background(), "owner", 4, modPostA); err != nil {
		t.Fatal(err)
	}
	if c = e.community(t, modCID); !slices.Equal(c.PinnedPostIDs, []string{modPostB}) {
		t.Errorf("after the restore: pins %v, want unchanged", c.PinnedPostIDs)
	}
}
