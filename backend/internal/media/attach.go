// attach.go is media's consumer-facing side for posts and identity: attaching READY images to a post inside the
// CreatePost transaction, and resolving an avatar for UpdateProfile. All answer ErrNotReady for every
// failing case (missing, someone else's, wrong purpose, not READY, already attached): one answer, no oracle.
package media

import (
	"context"
	"errors"
	"fmt"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// Claim is the result of Attacher.LoadForPost: the published refs, in request order, and the documents to mark
// as attached to the post once its id is known.
type Claim struct {
	Refs []Ref
	refs []*firestore.DocumentRef
}

// Attach appends one write per image to b: media/{id}.postId = postID. Call it inside the same transaction that
// created the post. A post's images can therefore never be attached to a second post, and the post-delete job
// knows which post an image belonged to. The same write deletes orphanCheckAt: an attached image is never an orphan-sweep
// candidate again (the post_delete job owns it from now on).
func (c *Claim) Attach(b store.Batch, postID string) {
	for _, r := range c.refs {
		b.Update(r, []firestore.Update{{Path: "postId", Value: postID}, {Path: "orphanCheckAt", Value: firestore.Delete}})
	}
}

// ReserveSchedule binds a one-use upload to its schedule in the same
// transaction. A terminal draft loses its orphan hold. Cancelled or failed
// images are never re-used, even if a client retains their ids.
func (c *Claim) ReserveSchedule(b store.Batch, id string) {
	for _, r := range c.refs {
		b.Update(r, []firestore.Update{{Path: "scheduledId", Value: id}})
	}
}

// Attacher is what posts consumes (through its own consumer-side interface).
type Attacher interface {
	// LoadForPost reads ids inside tx and validates them for uid: every id must exist, be owned by uid, have
	// purpose POST, be READY or READY_UNSCREENED, not be attached to a post yet, and not be marked or claimed by the orphan
	// sweep (the mark and this read serialize on the document, so either the attach or the mark wins). It must be
	// called before the transaction's first write.
	LoadForPost(ctx context.Context, tx *firestore.Transaction, uid string, ids []string) (*Claim, error)
	LoadForSchedule(ctx context.Context, tx *firestore.Transaction, uid string, ids []string, scheduledID string) (*Claim, error)
}

// Library implements Attacher and Reader over the media collection.
type Library struct {
	repo          *FirestoreRepo
	publicBaseURL string
}

// NewLibrary builds the consumer-facing side. publicBaseURL has no trailing slash.
func NewLibrary(repo *FirestoreRepo, publicBaseURL string) *Library {
	return &Library{repo: repo, publicBaseURL: publicBaseURL}
}

var (
	_ Attacher = (*Library)(nil)
	_ Reader   = (*Library)(nil)
)

func (l *Library) ref(d *Doc) Ref {
	return Ref{
		ID: d.ID, URL: l.publicBaseURL + "/" + d.PublicPath, ThumbURL: l.publicBaseURL + "/" + d.ThumbPath,
		Width: d.Width, Height: d.Height, Blurhash: d.Blurhash, ContentType: d.ContentType,
		VideoLabels:   d.VideoLabels,
		IsAIGenerated: d.IsAIGenerated || (d.VideoLabels&VideoLabelAIGenerated) != 0,
	}
}

// LoadForPost implements Attacher.
func (l *Library) LoadForPost(ctx context.Context, tx *firestore.Transaction, uid string, ids []string) (*Claim, error) {
	return l.loadForPost(tx, uid, ids, PurposePost, "")
}

// LoadForSchedule loads unreserved images for a new schedule (empty id)
// or the images already bound to the publishing schedule (nonempty id).
func (l *Library) LoadForSchedule(_ context.Context, tx *firestore.Transaction, uid string, ids []string, scheduledID string) (*Claim, error) {
	return l.loadForPost(tx, uid, ids, PurposeScheduled, scheduledID)
}

func attachable(d *Doc, uid string, purpose Purpose, scheduledID string) bool {
	return d.OwnerID == uid && d.Purpose == string(purpose) && d.Published() &&
		d.PostID == "" && !d.Orphaned() && d.ScheduledID == scheduledID &&
		(purpose != PurposeScheduled || isStill(d.ContentType))
}

func isOwnedReadyGIF(d *Doc, uid string) bool {
	return d.OwnerID == uid && d.Purpose == string(PurposePost) && d.Published() &&
		d.PostID == "" && !d.Orphaned() && d.ScheduledID == "" && d.ContentType == ContentTypeGIF
}

func (l *Library) loadForPost(tx *firestore.Transaction, uid string, ids []string, purpose Purpose, scheduledID string) (*Claim, error) {
	refs := make([]*firestore.DocumentRef, len(ids))
	for i, id := range ids {
		if !mediaIDPattern.MatchString(id) {
			return nil, ErrInvalidID
		}
		refs[i] = l.repo.ref(id)
	}
	snaps, err := tx.GetAll(refs)
	if err != nil {
		return nil, fmt.Errorf("media: load %d media for post: %w", len(ids), err)
	}
	c := &Claim{Refs: make([]Ref, 0, len(ids)), refs: refs}
	hasGIF := false
	for _, s := range snaps {
		if !s.Exists() {
			return nil, ErrNotReady
		}
		d, err := decode(s)
		if err != nil {
			return nil, err
		}
		if !attachable(d, uid, purpose, scheduledID) {
			if purpose == PurposeScheduled && scheduledID == "" && isOwnedReadyGIF(d, uid) {
				hasGIF = true
				continue
			}
			return nil, ErrNotReady
		}
		if d.ContentType == ContentTypeMP4 && len(ids) != 1 {
			return nil, ErrNotReady
		}
		ref := l.ref(d)
		if purpose == PurposeScheduled && scheduledID == "" {
			ref.URL, ref.ThumbURL = "", ""
		}
		c.Refs = append(c.Refs, ref)
	}
	if hasGIF {
		return nil, ErrGifNotSchedulable
	}
	return c, nil
}

// ResolveAvatar implements Reader.
func (l *Library) ResolveAvatar(ctx context.Context, uid, mediaID string) (Ref, error) {
	return l.resolveOwned(ctx, uid, mediaID, PurposeAvatar)
}

// ResolvePostCover previews an owned, unclaimed still image. Publication must
// claim it again inside the root post transaction; this read never attaches.
func (l *Library) ResolvePostCover(ctx context.Context, uid, mediaID string) (Ref, error) {
	if !mediaIDPattern.MatchString(mediaID) {
		return Ref{}, ErrNotReady
	}
	docs, err := l.repo.GetMany(ctx, []string{mediaID})
	if err != nil {
		return Ref{}, err
	}
	d := docs[mediaID]
	if !usablePostCover(d, uid) {
		return Ref{}, ErrNotReady
	}
	return l.ref(d), nil
}
func usablePostCover(d *Doc, uid string) bool {
	return d != nil && d.OwnerID == uid && d.Purpose == string(PurposePost) && d.Published() && d.PostID == "" && d.RetiredAt == nil && !d.Orphaned() && d.ContentType != ContentTypeGIF && d.ContentType != ContentTypeMP4
}

// resolveOwned is the one lookup behind the profile-image resolvers: ErrNotReady unless the document
// exists, is owned by uid, has the given purpose, is published (READY or READY_UNSCREENED) and is not retired
// (a retired image's objects are scheduled for deletion, so it can never be set again), and not marked or claimed by
// the orphan sweep (Doc.Orphaned; a claimed image's objects may already be gone).
func (l *Library) resolveOwned(ctx context.Context, uid, mediaID string, p Purpose) (Ref, error) {
	if !mediaIDPattern.MatchString(mediaID) {
		return Ref{}, ErrNotReady
	}
	docs, err := l.repo.GetMany(ctx, []string{mediaID})
	if err != nil {
		return Ref{}, err
	}
	d, ok := docs[mediaID]
	if !ok || d.OwnerID != uid || d.Purpose != string(p) || !d.Published() || d.RetiredAt != nil || d.Orphaned() {
		return Ref{}, ErrNotReady
	}
	return l.ref(d), nil
}

// AttachedAvatarClaim is a validated COMMUNITY_AVATAR or GROUP_AVATAR read inside the transaction that sets it: its
// published ref, and the write that attaches it to its community or group.
type AttachedAvatarClaim struct {
	Ref   Ref
	doc   *firestore.DocumentRef
	field string
}

// Attach appends the attaching write to b: the holder's id on media/{id} (communityId or groupId), and orphanCheckAt
// removed, so the image is never an orphan-sweep candidate again (the retire step owns it once it is replaced). Call it
// in the transaction that read the claim.
func (c *AttachedAvatarClaim) Attach(b store.Batch, holderID string) {
	b.Update(c.doc, []firestore.Update{{Path: c.field, Value: holderID}, {Path: "orphanCheckAt", Value: firestore.Delete}})
}

// LoadCommunityAvatar reads mediaID inside tx and validates it for uid (loadAttachedAvatar).
func (l *Library) LoadCommunityAvatar(ctx context.Context, tx *firestore.Transaction, uid, mediaID string) (*AttachedAvatarClaim, error) {
	return l.loadAttachedAvatar(ctx, tx, uid, mediaID, PurposeCommunityAvatar, "communityId")
}

// LoadGroupAvatar is LoadCommunityAvatar for a group chat's photo.
func (l *Library) LoadGroupAvatar(ctx context.Context, tx *firestore.Transaction, uid, mediaID string) (*AttachedAvatarClaim, error) {
	return l.loadAttachedAvatar(ctx, tx, uid, mediaID, PurposeGroupAvatar, "groupId")
}

// loadAttachedAvatar reads mediaID inside tx and validates it for uid: it must exist, be owned by uid, have purpose p, be
// published, not be retired, not be attached to a community or group yet, and not be marked or claimed by the orphan
// sweep (the mark and this read serialize on the document). ErrNotReady for every failing case (no oracle). It must be
// called before the transaction's first write.
func (l *Library) loadAttachedAvatar(ctx context.Context, tx *firestore.Transaction, uid, mediaID string, p Purpose, field string) (*AttachedAvatarClaim, error) {
	if !mediaIDPattern.MatchString(mediaID) {
		return nil, ErrInvalidID
	}
	ref := l.repo.ref(mediaID)
	snap, err := tx.Get(ref)
	if err != nil {
		if status.Code(err) == codes.NotFound {
			return nil, ErrNotReady
		}
		return nil, fmt.Errorf("media: load attached avatar: %w", err)
	}
	d, err := decode(snap)
	if err != nil {
		return nil, err
	}
	if d.OwnerID != uid || d.Purpose != string(p) || !d.Published() || d.RetiredAt != nil ||
		d.CommunityID != "" || d.GroupID != "" || d.Orphaned() {
		return nil, ErrNotReady
	}
	return &AttachedAvatarClaim{Ref: l.ref(d), doc: ref, field: field}, nil
}

// IsNotReady reports whether err is ErrNotReady or ErrInvalidID (both map to MEDIA_NOT_READY).
func IsNotReady(err error) bool { return errors.Is(err, ErrNotReady) || errors.Is(err, ErrInvalidID) }

// LoadForArticle is LoadForPost for the images of an article body (articles, inside the root post transaction, before
// any write). The same checks apply, and a GIF is refused: an article shows still images only. Attach claims them for the
// root post exactly as it claims a post's images.
func (l *Library) LoadForArticle(ctx context.Context, tx *firestore.Transaction, uid string, ids []string) (*Claim, error) {
	refs := make([]*firestore.DocumentRef, len(ids))
	for i, id := range ids {
		if !mediaIDPattern.MatchString(id) {
			return nil, ErrInvalidID
		}
		refs[i] = l.repo.ref(id)
	}
	snaps, err := tx.GetAll(refs)
	if err != nil {
		return nil, fmt.Errorf("media: load %d article images: %w", len(ids), err)
	}
	c := &Claim{Refs: make([]Ref, 0, len(ids)), refs: refs}
	for _, s := range snaps {
		if !s.Exists() {
			return nil, ErrNotReady
		}
		d, err := decode(s)
		if err != nil {
			return nil, err
		}
		if d.OwnerID != uid || d.Purpose != string(PurposePost) || !d.Published() || d.PostID != "" || d.Orphaned() || d.ContentType == ContentTypeGIF || d.ContentType == ContentTypeMP4 {
			return nil, ErrNotReady
		}
		c.Refs = append(c.Refs, l.ref(d))
	}
	return c, nil
}

// ResolveArticleImages reads the images an article body names, for a reader or its author, without attaching anything.
// postID "" resolves an unpublished article's images (owned, not yet attached to any post); a published article passes
// its root post, and its images are the ones attached to that post. An id that is missing, not owned by authorID, not
// usable, retired, marked by the orphan sweep, a GIF or attached elsewhere is absent from the answer, so the caller
// shows a placeholder for it. Only infrastructure errors are returned.
func (l *Library) ResolveArticleImages(ctx context.Context, authorID, postID string, ids []string) (map[string]Ref, error) {
	out := make(map[string]Ref, len(ids))
	valid := make([]string, 0, len(ids))
	for _, id := range ids {
		if mediaIDPattern.MatchString(id) {
			valid = append(valid, id)
		}
	}
	if len(valid) == 0 {
		return out, nil
	}
	docs, err := l.repo.GetMany(ctx, valid)
	if err != nil {
		return nil, err
	}
	for id, d := range docs {
		if d == nil || d.OwnerID != authorID || d.Purpose != string(PurposePost) || !d.Published() || d.RetiredAt != nil || d.Orphaned() || d.ContentType == ContentTypeGIF || d.ContentType == ContentTypeMP4 {
			continue
		}
		if d.PostID != postID {
			continue
		}
		out[id] = l.ref(d)
	}
	return out, nil
}
