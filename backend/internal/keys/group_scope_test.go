package keys

import (
	"context"
	"errors"
	"testing"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
)

// TestGroupScope_ReplacesCanMessage: with a group_id, a co-member the one-to-one rules refuse still gets devices and
// key packages (with no conversation id); a non-member of that group is the one CANNOT_MESSAGE.
func TestGroupScope_ReplacesCanMessage(t *testing.T) {
	r := sharedRig(t, true, true, false)
	r.perm.refuse = map[string]error{uidBob: ErrCannotMessage}
	r.perm.groups = map[string]bool{"g1/" + uidBob: true}

	if _, err := r.svc.GetDevices(context.Background(), uidA, []string{uidBob}); !isCannotMessage(err) {
		t.Fatalf("no group: err = %v, want CANNOT_MESSAGE", err)
	}
	got, err := r.svc.GetDevices(WithGroup(context.Background(), "g1"), uidA, []string{uidBob})
	if err != nil || len(got[uidBob]) != 1 || got[uidBob][0].ID != devB2 {
		t.Fatalf("group devices = %v, %v; want bob's active device", got, err)
	}
	if _, err := r.svc.GetDevices(WithGroup(context.Background(), "g2"), uidA, []string{uidBob}); !isCannotMessage(err) {
		t.Fatalf("other group: err = %v, want CANNOT_MESSAGE", err)
	}
	claimed, convID, err := r.svc.Claim(WithGroup(context.Background(), "g1"), uidA, uidBob, "")
	if err != nil || len(claimed) == 0 || convID != "" {
		t.Fatalf("group claim = %v, %q, %v; want packages and no conversation", claimed, convID, err)
	}
}

func isCannotMessage(err error) bool {
	var ae *apierr.Error
	return errors.As(err, &ae) && ae.Code == connect.CodeFailedPrecondition && ae.Reason == commonv1.ErrorReason_ERROR_REASON_CANNOT_MESSAGE
}

func TestValidGroupID(t *testing.T) {
	for gid, want := range map[string]bool{"": false, "abc_DEF-09": true, "a/b": false, string(make([]byte, 129)): false} {
		if ValidGroupID(gid) != want {
			t.Errorf("ValidGroupID(%q) = %v", gid, !want)
		}
	}
}
