package identity

import (
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"time"
)

// HandleReleaseHold is how long a handle given up by ChangeHandle stays unavailable to every other account. During
// the hold handles/{old} is a held document: it resolves to nobody (GetProfile by the old handle, mentions and
// links answer NOT_FOUND), CheckHandleAvailability and SuggestHandles report it taken, and only the account that gave
// it up can take it back (subject to the normal handle-change cooldown). Without the hold, anyone could claim an old
// handle the moment it was released and receive every shared link and bookmark that named it.
const HandleReleaseHold = 14 * 24 * time.Hour

// ErrHandleHeld is FirestoreRepo.ResolveHandle's answer for a handle in its release hold. It is not ErrNotFound: the
// handle is not free, but it names no account either.
var ErrHandleHeld = errors.New("identity: handle is held after a rename")

// HeldHandleOwner is the uid Repo.ResolveHandles reports for a handle in its release hold: present (taken) but
// naming no account. Callers must neither cache it as an owner nor treat the handle as free.
const HeldHandleOwner = ""

// heldForKey is the held document's owner key: the hex SHA-256 of the uid that released the handle, so the document
// identifies the previous owner well enough to let them reclaim it without storing their uid (an account erased during
// the hold leaves no uid behind; the TTL policy on expireAt removes the document itself).
func heldForKey(uid string) string {
	sum := sha256.Sum256([]byte(uid))
	return hex.EncodeToString(sum[:])
}

// heldHandleDoc is the handles/{old} document ChangeHandle writes in place of a delete.
func heldHandleDoc(uid string, now time.Time) handleDoc {
	until := now.Add(HandleReleaseHold)
	return handleDoc{CreatedAt: now, HeldFor: heldForKey(uid), ExpireAt: &until}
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
	case d.HeldFor == heldForKey(uid):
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
