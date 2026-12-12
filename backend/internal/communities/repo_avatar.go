package communities

import (
	"context"
	"errors"
	"fmt"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// AvatarLoader is the media-side seam of a community avatar (apiserver adapts *media.Library). LoadCommunityAvatar reads
// the media document inside tx (before the transaction's first write) and validates it for uid; every refusal is
// ErrAvatarNotReady. attach appends the write that ties the image to the community, in the same transaction.
type AvatarLoader interface {
	LoadCommunityAvatar(ctx context.Context, tx *firestore.Transaction, uid, mediaID string) (img Avatar, attach func(b store.Batch, communityID string), err error)
}

// SetAvatarRetirement installs the transaction-side writer that stages the retire job of a replaced or removed avatar
// (apiserver at startup, only when PROFILE_MEDIA_RETIRE allows community avatars). Without it a replaced avatar stays
// published until its uploader's account is erased.
func (r *FirestoreRepo) SetAvatarRetirement(stage func(b store.Batch, uid, communityID string, old Avatar, changedAt time.Time) error) {
	r.retireAvatar = stage
}

// WithAvatars wires the media-side avatar seam (apiserver at startup; the integration tests). Without it a request that
// sets an avatar fails closed; removing one still works.
func (r *FirestoreRepo) WithAvatars(a AvatarLoader) *FirestoreRepo {
	r.avatars = a
	return r
}

// avatarUpdates returns the field updates that move c's avatar to mediaID ("" removes it), the new avatar and the attach
// write to add once the batch exists (nil when none). Same id as now: no updates. It reads media/{id} in tx, so it must
// run before the transaction's first write.
func (r *FirestoreRepo) avatarUpdates(ctx context.Context, tx *firestore.Transaction, uid string, c Community, mediaID string) ([]firestore.Update, Avatar, func(store.Batch, string), error) {
	if mediaID == c.Avatar.MediaID {
		return nil, c.Avatar, nil, nil
	}
	if mediaID == "" {
		return []firestore.Update{
			{Path: "avatarMediaId", Value: firestore.Delete},
			{Path: "avatarUrl", Value: firestore.Delete},
			{Path: "avatarThumbUrl", Value: firestore.Delete},
		}, Avatar{}, nil, nil
	}
	if r.avatars == nil {
		return nil, Avatar{}, nil, errors.New("communities: avatar seam not wired")
	}
	img, attach, err := r.avatars.LoadCommunityAvatar(ctx, tx, uid, mediaID)
	if err != nil {
		return nil, Avatar{}, nil, err
	}
	return []firestore.Update{
		{Path: "avatarMediaId", Value: img.MediaID},
		{Path: "avatarUrl", Value: img.URL},
		{Path: "avatarThumbUrl", Value: img.ThumbURL},
	}, img, attach, nil
}

// CommunityImageURLs implements media.CommunityImages: one fresh point read of communities/{cid} (never the cache), the
// avatar URLs it holds now, empty ones omitted. found is false for a missing document.
func (r *FirestoreRepo) CommunityImageURLs(ctx context.Context, communityID string) ([]string, bool, error) {
	if r == nil || r.client == nil {
		return nil, false, errors.New("communities: repo has no firestore client")
	}
	snap, err := r.ref(communityID).Get(ctx)
	if err != nil {
		if status.Code(err) == codes.NotFound {
			return nil, false, nil
		}
		return nil, false, logger.RedactErr(fmt.Errorf("communities: read community images: %w", err), communityID)
	}
	var d communityDoc
	if err := snap.DataTo(&d); err != nil {
		return nil, true, logger.RedactErr(fmt.Errorf("communities: decode community images: %w", err), communityID)
	}
	var urls []string
	for _, u := range []string{d.AvatarURL, d.AvatarThumbURL} {
		if u != "" {
			urls = append(urls, u)
		}
	}
	return urls, true, nil
}
