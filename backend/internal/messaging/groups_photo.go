package messaging

// groups_photo.go is a group's photo: a GROUP_AVATAR image a member uploaded, set by UpdateGroupSettings. The media document
// is read and attached in the group's own transaction, and a photo that is replaced, removed or left behind by a deleted
// group is handed to the profile_media_retired job there too (as a community's avatar).

import (
	"context"
	"errors"
	"fmt"
	"time"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// ErrGroupPhotoNotReady is a media id the caller may not set as a photo (missing, someone else's, of another purpose, not
// published, retired, or already a group's): one answer for every cause.
var ErrGroupPhotoNotReady = errors.New("messaging: group photo not ready")

// GroupPhoto is a photo's media id, who uploaded it, and its public URLs (400 px, 96 px). By names the retire job's user.
type GroupPhoto struct{ MediaID, By, URL, ThumbURL string }

// GroupPhotoLoader is the media-side seam (apiserver adapts *media.Library). LoadGroupPhoto reads the media document
// inside tx (before the transaction's first write) and validates it for uid; every refusal is ErrGroupPhotoNotReady.
// attach appends the write that ties the image to the group.
type GroupPhotoLoader interface {
	LoadGroupPhoto(ctx context.Context, tx *firestore.Transaction, uid, mediaID string) (photo GroupPhoto, attach func(b store.Batch, gid string), err error)
}

// WithGroupPhotos wires the media-side seam (apiserver at startup). Without it setting a photo fails closed; removing
// one still works.
func (r *FirestoreRepo) WithGroupPhotos(l GroupPhotoLoader) *FirestoreRepo {
	r.photos = l
	return r
}

// SetGroupPhotoRetirement installs the writer that stages the retire job of a photo no group shows any more (apiserver,
// only when PROFILE_MEDIA_RETIRE allows it). Without it the image stays published until its uploader's account is erased.
func (r *FirestoreRepo) SetGroupPhotoRetirement(stage func(b store.Batch, gid string, old GroupPhoto, changedAt time.Time) error) {
	r.retirePhoto = stage
}

// photo is the group's photo now (zero when it has none). By is a member once the uploader left.
func (g *GroupDoc) photo() GroupPhoto {
	if g.AvatarMediaID == "" {
		return GroupPhoto{}
	}
	p := GroupPhoto{MediaID: g.AvatarMediaID, By: g.AvatarBy, URL: g.AvatarURL, ThumbURL: g.AvatarThumbURL}
	if p.By == "" && len(g.Members) > 0 {
		p.By = g.Members[0]
	}
	return p
}

// setPhoto names the media id uid wants as the photo ("" removes it). The URLs are filled by the repo, which validates the
// image in the same transaction (moveGroupPhoto).
func (g *GroupDoc) setPhoto(uid, mediaID string) {
	g.AvatarMediaID, g.AvatarBy, g.AvatarURL, g.AvatarThumbURL = mediaID, "", "", ""
	if mediaID != "" {
		g.AvatarBy = uid
	}
}

// moveGroupPhoto finishes a change of photo inside tx: it reads and validates a new one, fills g's URLs, and returns the
// writes to add after the group's own (nil when the photo did not change). It reads, so it must run before the
// transaction's first write.
func (r *FirestoreRepo) moveGroupPhoto(ctx context.Context, tx *firestore.Transaction, gid string, old GroupPhoto, g *GroupDoc) (func(b store.Batch) error, error) {
	if g.AvatarMediaID == old.MediaID {
		return nil, nil
	}
	var attach func(b store.Batch, gid string)
	if g.AvatarMediaID != "" {
		if r.photos == nil {
			return nil, errors.New("messaging: group photos are not wired")
		}
		p, a, err := r.photos.LoadGroupPhoto(ctx, tx, g.AvatarBy, g.AvatarMediaID)
		if err != nil {
			return nil, err
		}
		g.AvatarURL, g.AvatarThumbURL, attach = p.URL, p.ThumbURL, a
	}
	return func(b store.Batch) error {
		if attach != nil {
			attach(b, gid)
		}
		return r.stagePhotoRetirement(b, gid, old)
	}, nil
}

// stagePhotoRetirement hands old to the retire job; nothing when there was none or the job is off.
func (r *FirestoreRepo) stagePhotoRetirement(b store.Batch, gid string, old GroupPhoto) error {
	if old.URL == "" || r.retirePhoto == nil {
		return nil
	}
	return r.retirePhoto(b, gid, old, r.now().UTC())
}

// deleteGroupDoc deletes groups/{gid} and hands its photo to the retire job, in one transaction. A group that is already
// gone is done.
func (r *FirestoreRepo) deleteGroupDoc(ctx context.Context, gid string) error {
	_, err := store.RunTransactionRetry(ctx, r.client, r.groupTxConfig(), func(_ context.Context, tx *firestore.Transaction) error {
		g, found, err := decodeGroup(tx.Get(r.groupRef(gid)))
		if err != nil || !found {
			return err
		}
		b := store.NewFirestoreTxBatch(tx)
		b.Delete(r.groupRef(gid))
		if err := r.stagePhotoRetirement(b, gid, g.photo()); err != nil {
			return err
		}
		return b.Err()
	})
	return err
}

// GroupImageURLs implements media.GroupImages: one fresh read of groups/{gid}, the photo URLs it holds now, empty ones
// omitted. found is false for a missing document.
func (r *FirestoreRepo) GroupImageURLs(ctx context.Context, gid string) ([]string, bool, error) {
	g, found, err := r.GetGroup(ctx, gid)
	if err != nil {
		return nil, false, redactErr(fmt.Errorf("messaging: read group photo: %w", err), gid)
	}
	var urls []string
	for _, u := range []string{g.AvatarURL, g.AvatarThumbURL} {
		if u != "" {
			urls = append(urls, u)
		}
	}
	return urls, found, nil
}
