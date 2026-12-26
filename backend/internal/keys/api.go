// Package keys is the Keys module (proto/dzeroth/keys/v1): the key directory for end-to-end encrypted direct messages.
// Each encryption device publishes a public signature key and a pool of opaque key packages; the server stores and hands
// out opaque bytes and never parses a key package or sees message content.
//
// It owns users/{uid}/keyDevices/{deviceId} and its keyPackages subcollection, and the removed marks
// users/{uid}/keyDeviceRemovals/{deviceId} (a REMOTE RemoveKeyDevice; TTL expireAt). The flag gates (Guard, GuardNotOff) are the
// handler's, before the service runs. Other modules reach it through the interfaces in this package only.
package keys

import (
	"context"
	"errors"
	"time"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// FlagName is the wire name of FEATURE_E2EE_DM, the `feature` metadata of FEATURE_DISABLED and the string in
// GetMe.enabled_features.
const FlagName = "e2ee_dm"

// DeviceSignOutFlag is the wire name of FEATURE_DEVICE_SIGN_OUT (security audit H2). On for the remover, a REMOTE removal
// with a recent sign-in cuts the account's other sessions (SessionCutter). The composition root also gives it to the authn
// session-cut interceptor, which enforces a stored cut unless the flag is globally off.
const DeviceSignOutFlag = "device_sign_out"

// SessionCutter is the seam to identity's session cut (identity.SessionCuts); the composition root fills it, keys never
// imports identity. EndSessionsBefore ends every session of uid that signed in before t; it is idempotent (keeps the
// maximum) and a failure is an error.
type SessionCutter interface {
	EndSessionsBefore(ctx context.Context, uid string, t time.Time) error
}

// SessionRevoker is the seam to identity's refresh-token revoke (identity's SessionRevokes interface, security audit H1); the composition root (apiserver/keys_wiring.go) fills it from the same identity service as SessionCutter.
// RevokeSessionsAt revokes every Firebase refresh token of uid, the caller's own included, once the account carries a cut
// at or after cut; keys calls it only after the cut is written. ErrNoCutToRevoke (possibly wrapped) means there is no cut
// on the account any more (cleared by an operator, or no profile): the removal skips the revoke and finishes.
// ErrRevokeRefused (possibly wrapped) is any other C1 refusal: not retried inline, the retryable UNAVAILABLE. Any other
// failure gets one inline retry, then the retryable UNAVAILABLE.
type SessionRevoker interface {
	RevokeSessionsAt(ctx context.Context, uid string, cut time.Time) error
}

// SignInTrust is the seam to identity's sign-in method trust check (identity's SignInTrust interface); the composition
// root (apiserver/keys_wiring.go) fills it, keys never imports identity. SignInMethodTrusted reports whether the
// caller's signing method is confirmed in the account's authBaseline; false refuses a REMOTE RemoveDevice before
// MarkRemovedCut with FAILED_PRECONDITION + ERROR_REASON_SIGN_IN_METHOD_UNCONFIRMED.
type SignInTrust interface {
	SignInMethodTrusted(ctx context.Context) (bool, error)
}

// ErrNoCutToRevoke is the SessionRevoker answer "the account carries no cut to revoke for" (the composition root maps
// identity's own sentinel to it; keys never imports identity).
var ErrNoCutToRevoke = errors.New("keys: no session cut to revoke for")

// ErrRevokeRefused is the SessionRevoker answer "identity refused the revoke" (its C1 check, logged there at ERROR). An
// inline retry would only read the same document and log a second ERROR, so keys does not retry it inline.
var ErrRevokeRefused = errors.New("keys: session revoke refused")

// PushRegistrations is the seam to notifications' push registrations (users/{uid}/devices and their deviceTokens
// entries); the composition root fills it, keys never imports notifications (removal-server design Q9, lane D PR 5).
// DropPushRegistrationsBefore deletes the push registrations of uid's sign-ins before cut and answers how many it deleted.
// It is idempotent (an account without registrations is 0, nil) and keeps the user's push preferences. Honest devices
// register again after their next sign-in; the caller's own registration is from the cut, so it stays.
type PushRegistrations interface {
	DropPushRegistrationsBefore(ctx context.Context, uid string, cut time.Time) (int, error)
}

// GroupDevices is messaging's encrypted-group membership of key devices (messaging.FirestoreRepo.RemoveGroupDevice,
// injected by the composition root; keys never imports messaging). RemoveGroupDevice takes the device out of every
// encrypted group of uid and queues it for an MLS removal commit (audit P0, PR 1.2), answering how many groups changed.
// It is idempotent: a retry after a partial failure finishes the rest and rewrites nothing.
type GroupDevices interface {
	RemoveGroupDevice(ctx context.Context, uid, deviceID string) (int, error)
}

// PushDropReasoner is implemented by a DropPushRegistrationsBefore error that names the stage that failed (notifications'
// DropError: "query", "token_index", "commit" or "raced"). keys logs that fixed word, never the error text; an error
// without it logs "unknown", and a drop that ran out of its deadline logs "deadline".
type PushDropReasoner interface {
	PushDropReason() string
}

// Permission is the seam to the messaging send rules; the composition root fills it.
type Permission interface {
	// CanMessage answers whether caller may message target by the messaging send rules. A refusal is
	// ErrCannotMessage (possibly wrapped); it never says why. Any other error is a failure to decide, not a refusal.
	CanMessage(ctx context.Context, callerUID, targetUID string) error
	// SharesEncryptedConversation reports whether the two users are the participants of an ACCEPTED conversation whose
	// encryption is MLS. One cache-first conversation read (up to 60 s stale); writes nothing. No conversation, a
	// plaintext one, a conversation still in the request state (for both participants), an invalid or equal uid, or a
	// conversation whose other participant is not targetUID => false, nil.
	// A failed read is an error (uids and conversation id hashed), never false.
	SharesEncryptedConversation(ctx context.Context, callerUID, targetUID string) (bool, error)
}

// GroupPermission is an optional extension of Permission (the composition root's adapter implements it): with a
// request's group_id set, it replaces CanMessage as the permission check of GetKeyDevices and ClaimKeyPackages. True
// means caller and target are both current members of that end-to-end encrypted group; false, nil (or a Permission
// without this method) is the same CANNOT_MESSAGE as a CanMessage refusal; any error is a failure to decide.
type GroupPermission interface {
	SharesEncryptedGroup(ctx context.Context, callerUID, targetUID, groupID string) (bool, error)
}

// DeviceDirectory is the server-internal device lookup another module uses through the composition root (messaging: the
// welcome-device check of mls_init, and later ListWelcomes / AckWelcomes). It is NOT an RPC and runs without any check:
// no permission (Permission.CanMessage), no FEATURE_E2EE_DM gate for the caller or the target, and nothing on the request
// line (it runs inside another module's RPC). The caller of this interface has already applied its own rules. Each method
// is one query of at most MaxDevicesPerUser device documents and writes nothing; a read failure is an error (with the
// uid hashed), never an empty answer. Device ids are returned for comparison only: they are never logged. The service
// built by New implements it; the composition root type-asserts it, like messaging.Permission.
type DeviceDirectory interface {
	// ActiveDeviceIDs returns the ids of uid's ACTIVE devices (seen within InactiveAfter), oldest first, at most
	// MaxDevicesPerUser.
	ActiveDeviceIDs(ctx context.Context, uid string) ([]string, error)
	// DeviceIDs returns the ids of every registered device of uid, active or not, oldest first, at most MaxDevicesPerUser.
	DeviceIDs(ctx context.Context, uid string) ([]string, error)
}

// ErrCannotMessage is Permission's refusal: an unknown or non-ACTIVE target, a block in either direction or any other
// refusal by the messaging send rules. The service answers every one with the same CANNOT_MESSAGE.
var ErrCannotMessage = errors.New("keys: cannot message")

// FlagChecker is the seam to pkg/platform/flags.Registry (*flags.Registry satisfies it).
type FlagChecker interface {
	Enabled(uid, name string) bool
	GloballyOff(name string) bool
}

// ClientFloor is the consumer-side seam to the app version floor (plan 6 section 3.1): BelowFloor reports whether the
// request's app build (the x-dz-client header the apiserver stamped into ctx) is older than its platform's floor.
// Implemented by pkg/platform/clientinfo.Floors; 0 reads. Not a security control (a client can send any header).
type ClientFloor interface {
	BelowFloor(ctx context.Context) bool
}

// Guard is the on-for-the-caller gate (RegisterKeyDevice, UploadKeyPackages, ClaimKeyPackages): before any Firestore
// access. Disabled is FAILED_PRECONDITION + FEATURE_DISABLED with metadata feature=e2ee_dm. A nil checker is off
// for everyone.
func Guard(ctx context.Context, fc FlagChecker, uid string) error {
	return guard(ctx, func(uid, name string) bool { return fc != nil && fc.Enabled(uid, name) }, uid)
}

// GuardNotOff is the not-globally-off gate (ListMyKeyDevices, RemoveKeyDevice, GetKeyDevices), so a user dropped from an
// allowlist can still see and remove their devices and look up a peer they share an accepted encrypted conversation with
// (the service answers an empty success for every other peer of a flag-off caller). Same error shape as Guard. A nil checker
// is off for everyone.
func GuardNotOff(ctx context.Context, fc FlagChecker, uid string) error {
	return guard(ctx, func(_, name string) bool { return fc != nil && !fc.GloballyOff(name) }, uid)
}

// guard runs flags.Guard for FlagName and stamps the request line and the error metadata with the feature.
func guard(ctx context.Context, enabled func(uid, name string) bool, uid string) error {
	err := flags.Guard(ctx, enabled, uid, FlagName)
	if err == nil {
		return nil
	}
	logger.SetRequestField(ctx, "feature", FlagName)
	var ae *apierr.Error
	if errors.As(err, &ae) {
		return ae.WithMeta("feature", FlagName)
	}
	return err
}

// GuardHold is ApproveKeyDevice's gate: FlagName on for the caller (Guard), then DeviceHoldFlag on for the caller, else
// FAILED_PRECONDITION + FEATURE_DISABLED with metadata feature=device_hold.
func GuardHold(ctx context.Context, fc FlagChecker, uid string) error {
	return guardAlso(ctx, fc, uid, DeviceHoldFlag)
}

// GuardPrune is ListMyKeyPackages's gate: FlagName on for the caller (Guard), then PruneFlagName, else
// FAILED_PRECONDITION + FEATURE_DISABLED with metadata feature=key_prune.
func GuardPrune(ctx context.Context, fc FlagChecker, uid string) error {
	return guardAlso(ctx, fc, uid, PruneFlagName)
}

// guardAlso is Guard and then flag on for the caller too.
func guardAlso(ctx context.Context, fc FlagChecker, uid, flag string) error {
	if err := Guard(ctx, fc, uid); err != nil {
		return err
	}
	err := flags.Guard(ctx, func(uid, name string) bool { return fc != nil && fc.Enabled(uid, name) }, uid, flag)
	if err == nil {
		return nil
	}
	logger.SetRequestField(ctx, "feature", flag)
	var ae *apierr.Error
	if errors.As(err, &ae) {
		return ae.WithMeta("feature", flag)
	}
	return err
}
