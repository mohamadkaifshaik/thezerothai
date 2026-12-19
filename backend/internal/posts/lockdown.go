package posts

import (
	"context"
	"time"

	"cloud.google.com/go/firestore"
	"cloud.google.com/go/firestore/apiv1/firestorepb"
	"connectrpc.com/connect"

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
// When locking, enforces the platform cap of MaxLockedPosts simultaneously locked posts.
func (r *FirestoreRepo) SetPostLockdown(ctx context.Context, postID string, locked bool, reason string, expiresAt time.Time) error {
	if locked {
		q := r.client.Collection(postsCollection).Where("lockdown", "==", true)
		agg, err := q.NewAggregationQuery().WithCount("n").Get(ctx)
		if err == nil {
			if v, ok := agg["n"]; ok {
				if iv, ok := v.(*firestorepb.Value); ok && iv.GetIntegerValue() >= MaxLockedPosts {
					return apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_LIMIT_REACHED,
						"maximum simultaneously locked posts reached").WithMeta("limit", "locked_posts")
				}
			}
		}
		updates := []firestore.Update{
			{Path: "lockdown", Value: true},
			{Path: "lockdownReason", Value: reason},
			{Path: "lockdownExpiresAt", Value: expiresAt.UTC()},
		}
		_, err = r.ref(postID).Update(ctx, updates)
		return err
	}
	updates := []firestore.Update{
		{Path: "lockdown", Value: firestore.Delete},
		{Path: "lockdownReason", Value: firestore.Delete},
		{Path: "lockdownExpiresAt", Value: firestore.Delete},
	}
	_, err := r.ref(postID).Update(ctx, updates)
	return err
}
