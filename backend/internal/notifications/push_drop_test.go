package notifications

import (
	"context"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
)

// TestDeviceDoc_WhoseSignIn: a cut drops what registered before it, ending one sign-in drops what may be its own, and a
// registration that does not say whose it is goes with either.
func TestDeviceDoc_WhoseSignIn(t *testing.T) {
	ended := time.Date(2026, 12, 1, 9, 0, 0, 0, time.UTC)
	for _, tc := range []struct {
		name            string
		signedIn, wrote time.Time
		before, of      bool
	}{
		{"the ended one", ended, ended.Add(time.Hour), false, true},
		{"not known", time.Time{}, ended.Add(time.Hour), true, true},
		{"another device in use", ended.Add(-time.Hour), ended.Add(time.Hour), true, false},
		{"a later sign-in", ended.Add(time.Hour), ended.Add(time.Hour), false, false},
		{"signed in again there, not registered since", ended.Add(-time.Hour), ended.Add(-time.Minute), true, true},
	} {
		d := deviceDoc{SignedInAt: tc.signedIn, UpdatedAt: tc.wrote}
		if got := d.signedInBefore(ended); got != tc.before {
			t.Errorf("%s: signedInBefore = %v, want %v", tc.name, got, tc.before)
		}
		if got := d.mayBeOf(ended); got != tc.of {
			t.Errorf("%s: mayBeOf = %v, want %v", tc.name, got, tc.of)
		}
	}
}

// TestRegisterDevice_KeepsTheSignIn: the registration names the caller's sign-in, in whole seconds.
func TestRegisterDevice_KeepsTheSignIn(t *testing.T) {
	at := time.Date(2026, 12, 1, 9, 0, 0, 0, time.UTC)
	repo := newFakeRepo()
	ctx := authn.WithClaims(context.Background(), authn.Claims{UID: "me", AuthTime: at.Add(300 * time.Millisecond)})
	in := DeviceInput{IdempotencyKey: goodKey, DeviceID: "device-0123456789", Token: "fcm:APA91bH-token", Platform: PlatformAndroid}
	mustNoErr(t, newService(repo, newDirectory(), &fakeSeen{}, nil).RegisterDevice(ctx, "me", in))
	if got := repo.devices["me"]; len(got) != 1 || !got[0].SignedInAt.Equal(at) {
		t.Fatalf("devices = %+v, want one signed in at %v", got, at)
	}
}
