package posts

import (
	"context"
	"fmt"
	"slices"
	"time"

	"cloud.google.com/go/firestore"
	"connectrpc.com/connect"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
)

// Content lockdown bounds (Phase 2, FEATURE_REPORT_INTEGRITY).
const (
	DefaultLockdownDuration        = 24 * time.Hour
	MaxLockdownDuration            = 72 * time.Hour
	MaxLockedPosts                 = 20
	MaxPendingRepliesPerLockedPost = 50

	ReplyModStatePendingApproval = "PENDING_APPROVAL"
	ReplyModStateApproved        = "APPROVED"
	ReplyModStateRejected        = "REJECTED"
)

// IsLockedDown reports whether p is currently under an active content lockdown at now.
func (p *Post) IsLockedDown(now time.Time) bool {
	if p == nil || !p.Lockdown {
		return false
	}
	return p.LockdownExpiresAt.IsZero() || now.Before(p.LockdownExpiresAt)
}

// ClampLockdownDuration clamps durationHours into [1, 72] hours (default 24h).
func ClampLockdownDuration(durationHours int32) time.Duration {
	if durationHours <= 0 {
		return DefaultLockdownDuration
	}
	d := time.Duration(durationHours) * time.Hour
	if d > MaxLockdownDuration {
		return MaxLockdownDuration
	}
	return d
}

// SetPostLockdown places or lifts content lockdown on posts/{postID}.
// When locking, enforces the platform cap of MaxLockedPosts simultaneously locked posts; a count that cannot be read
// refuses. A lockdown that ran out no longer counts, and locking a locked post again only changes it. ErrNotFound when
// there is no such post.
func (r *FirestoreRepo) SetPostLockdown(ctx context.Context, postID string, locked bool, reason string, expiresAt time.Time) error {
	if locked {
		// Every lockdown has an end, and lifting one deletes it, so the end alone says which hold (and needs no
		// composite index). Counted and written in one transaction, so two that arrive together cannot both take the last place.
		held := r.client.Collection(postsCollection).Where("lockdownExpiresAt", ">", time.Now().UTC()).Select().Limit(MaxLockedPosts + 1)
		err := r.client.RunTransaction(ctx, func(_ context.Context, tx *firestore.Transaction) error {
			active, err := tx.Documents(held).GetAll()
			if err != nil {
				return fmt.Errorf("posts: count lockdowns: %w", err)
			}
			others := slices.DeleteFunc(active, func(d *firestore.DocumentSnapshot) bool { return d.Ref.ID == postID })
			if len(others) >= MaxLockedPosts {
				return apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_LIMIT_REACHED,
					"maximum simultaneously locked posts reached").WithMeta("limit", "locked_posts")
			}
			return tx.Update(r.ref(postID), []firestore.Update{
				{Path: "lockdown", Value: true},
				{Path: "lockdownReason", Value: reason},
				{Path: "lockdownExpiresAt", Value: expiresAt.UTC()},
			})
		})
		return lockdownErr(err)
	}
	updates := []firestore.Update{
		{Path: "lockdown", Value: firestore.Delete},
		{Path: "lockdownReason", Value: firestore.Delete},
		{Path: "lockdownExpiresAt", Value: firestore.Delete},
	}
	_, err := r.ref(postID).Update(ctx, updates)
	return lockdownErr(err)
}

func lockdownErr(err error) error {
	if status.Code(err) == codes.NotFound {
		return ErrNotFound
	}
	return err
}
