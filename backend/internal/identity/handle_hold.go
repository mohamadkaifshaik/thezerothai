package identity

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"time"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// HandleReleaseHold is how long a handle given up by ChangeHandle stays unavailable to every other account. During
// the hold handles/{old} is a held document: it resolves to nobody (GetProfile by the old handle, mentions and
// links answer NOT_FOUND), CheckHandleAvailability and SuggestHandles report it taken, and only the account that gave
// it up can take it back (subject to the normal handle-change cooldown; CheckHandleAvailability tells that account it is
// available). Without the hold, anyone could claim an old
// handle the moment it was released and receive every shared link and bookmark that named it.
const HandleReleaseHold = 14 * 24 * time.Hour

// DeletedHandleHold is how long the handle of a deleted account stays unavailable to every account (owner decision,
// 2026-12-14: 14 days, the same as a rename). The deletion's identity step replaces handles/{h} with a held document
// that nobody can reclaim (deletedAccountHeldFor), so old links and mentions resolve to nobody instead of to whoever
// claims the handle first; the handles TTL policy on expireAt removes it when the hold ends.
const DeletedHandleHold = 14 * 24 * time.Hour

// deletedAccountHeldFor is the heldFor of a deleted account's hold. It is not a hash, so it never equals any uid's
// owner key and no account can reclaim the handle early.
const deletedAccountHeldFor = "deleted-account"

// ErrHandleHeld is FirestoreRepo.ResolveHandle's answer for a handle in its release hold. It is not ErrNotFound: the
// handle is not free, but it names no account either.
var ErrHandleHeld = errors.New("identity: handle is held after a rename")

// heldHandleError is ErrHandleHeld with the hold's owner key, for the check that tells its owner the handle is theirs.
type heldHandleError struct{ heldFor string }

func (e *heldHandleError) Error() string        { return ErrHandleHeld.Error() }
func (e *heldHandleError) Is(target error) bool { return target == ErrHandleHeld }

// heldForCaller reports whether err is a hold that ctx's caller can take back.
func heldForCaller(ctx context.Context, err error) bool {
	var held *heldHandleError
	uid, ok := authn.UIDFromContext(ctx)
	return ok && uid != "" && errors.As(err, &held) && heldBy(held.heldFor, uid)
}

// HeldHandleOwner is the uid Repo.ResolveHandles reports for a handle in its release hold: present (taken) but
// naming no account. Callers must neither cache it as an owner nor treat the handle as free.
const HeldHandleOwner = ""

// heldForKey is the held document's owner key: logger.HashHandleHold of the uid that released the handle (keyed with
// CURSOR_HMAC_KEY), so the document identifies the previous owner well enough to let them reclaim it without storing
// their uid, and a reader who knows a uid cannot find the handle it gave up (an account erased during the hold leaves no
// uid behind; the TTL policy on expireAt removes the document itself). A process without the real key (a test, a
// tool) writes the legacy unkeyed hash, since a random key would match on no other instance.
func heldForKey(uid string) string {
	if logger.ConversationKeySet() {
		return logger.HashHandleHold(uid)
	}
	return legacyHeldForKey(uid)
}

// legacyHeldForKey is the hex SHA-256 of the uid, the owner key holds were written with before the keyed hash. Holds
// written that way stay reclaimable by their owner until they expire (at most HandleReleaseHold after this change).
func legacyHeldForKey(uid string) string {
	sum := sha256.Sum256([]byte(uid))
	return hex.EncodeToString(sum[:])
}

// heldBy reports whether a hold's owner key names uid, under the keyed hash or the legacy one.
func heldBy(heldFor, uid string) bool {
	if heldFor == "" || heldFor == deletedAccountHeldFor {
		return false
	}
	if heldFor == legacyHeldForKey(uid) {
		return true
	}
	return logger.ConversationKeySet() && heldFor == logger.HashHandleHold(uid)
}

// heldHandleDoc is the handles/{old} document ChangeHandle writes in place of a delete.
func heldHandleDoc(uid string, now time.Time) handleDoc {
	until := now.Add(HandleReleaseHold)
	return handleDoc{CreatedAt: now, HeldFor: heldForKey(uid), ExpireAt: &until}
}

// deletedHandleDoc is the handles/{h} document the deletion's identity step writes in place of a delete: held for
// DeletedHandleHold, reclaimable by nobody.
func deletedHandleDoc(now time.Time) handleDoc {
	until := now.Add(DeletedHandleHold)
	return handleDoc{CreatedAt: now, HeldFor: deletedAccountHeldFor, ExpireAt: &until}
}

// handleClaim is what a handles/{h} document means at now for a caller that wants to claim h as uid.
type handleClaim int

const (
	claimFree  handleClaim = iota // no live claim: an expired hold (the TTL sweep has not run yet)
	claimOwn                      // already uid's: an owned document, or uid's own hold (a reclaim)
	claimTaken                    // another account's handle, or another account's live hold
)

// held reports whether d is a release-hold document (no owner uid).
func (d handleDoc) held() bool { return d.UID == "" && d.HeldFor != "" }

// heldAt reports whether d is a hold that is still in force at now.
func (d handleDoc) heldAt(now time.Time) bool {
	return d.held() && d.ExpireAt != nil && now.Before(*d.ExpireAt)
}

// claimBy classifies d for a claim by uid at now.
func (d handleDoc) claimBy(uid string, now time.Time) handleClaim {
	switch {
	case !d.held():
		if d.UID == uid {
			return claimOwn
		}
		return claimTaken
	case heldBy(d.HeldFor, uid):
		return claimOwn
	case d.heldAt(now):
		return claimTaken
	default:
		return claimFree
	}
}

// cooldownText words the configured handle-change cooldown (HANDLE_CHANGE_COOLDOWN) for the LIMIT_REACHED message, so
// the text never disagrees with the limit actually enforced: whole days when it is at least a day, else whole hours
// (at least 1).
func cooldownText(d time.Duration) string {
	if days := int(d / (24 * time.Hour)); days >= 1 {
		if days == 1 {
			return "day"
		}
		return fmt.Sprintf("%d days", days)
	}
	hours := int(d / time.Hour)
	if hours <= 1 {
		return "hour"
	}
	return fmt.Sprintf("%d hours", hours)
}
