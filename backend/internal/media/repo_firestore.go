// repo_firestore.go is the Firestore side of media (`media/{mediaId}`, `admin/vision-{yyyymm}`).
//
// CreateUploads is one transaction:
//
//	reads : idempotency/{hash} (1)
//	writes: Create idempotency doc, Create media/{id} per image   (1 + n)
//
// A replay reads only the idempotency doc and writes nothing. Every query has a Limit (the query-limit rule).
package media

import (
	"context"
	"errors"
	"fmt"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/idempotency"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

const (
	mediaCollection = "media"
	// adminCollection holds the SafeSearch counter, admin/vision-{yyyymm}.
	adminCollection = "admin"
	createTxTimeout = 5 * time.Second
	createRPC       = "CreateUpload"
	// idemMediaIDs is the idempotency Record.Result key holding the reserved ids, comma-joined.
	idemMediaIDs = "mediaIds"
	// opsPage is the page of the purge and export queries and the batch bound (Firestore's 500 writes).
	opsPage = 100
)

// Doc is media/{mediaId}: the stored shape and the domain type in one (media owns its collection; nothing else
// reads it directly). UpdateTime is Firestore's, for the status-change precondition.
type Doc struct {
	ID string `firestore:"-"`
	// UpdateTime is set on reads only.
	UpdateTime time.Time `firestore:"-"`

	OwnerID     string `firestore:"ownerId"`
	Purpose     string `firestore:"purpose"`
	Status      string `firestore:"status"`
	ContentType string `firestore:"contentType"`
	// ThumbContentType is the thumbnail's type; absent = ContentType (every document before W6, and every
	// JPEG or WebP upload without thumb_content_type). Read it through ThumbType.
	ThumbContentType string `firestore:"thumbContentType,omitempty"`
	VideoLabels      uint32 `firestore:"videoLabels,omitempty"`
	IsAIGenerated    bool   `firestore:"isAiGenerated,omitempty"`
	Bytes            int64  `firestore:"bytes"`
	ThumbBytes       int64  `firestore:"thumbBytes"`
	Width            int    `firestore:"w"`
	Height           int    `firestore:"h"`
	FullMD5          string `firestore:"fullMd5"`
	ThumbMD5         string `firestore:"thumbMd5"`
	// PartMD5s and FullCRC32C are set on a video uploaded in parts (UploadItem.PartMD5s): FullMD5 is then empty, the parts are
	// u/{uid}/{id}.mp4.pNN (partObject) and FinalizeUpload composes them into UploadPath first.
	PartMD5s        []string `firestore:"partMd5s,omitempty"`
	FullCRC32C      string   `firestore:"fullCrc32c,omitempty"`
	Blurhash        string   `firestore:"blurhash,omitempty"`
	UploadPath      string   `firestore:"uploadPath"`
	ThumbUploadPath string   `firestore:"thumbUploadPath"`
	PublicPath      string   `firestore:"publicPath,omitempty"`
	ThumbPath       string   `firestore:"thumbPath,omitempty"`
	// NameSuffix is the random part of the public object names : 32 lowercase hex characters
	// chosen at CreateUpload and written with the document. Empty on documents created earlier, whose objects keep
	// the old "m/{id}.{ext}" names (founder B1). Finalize, the converge path, the retire step, the eraser and post_delete
	// all derive every name from the document, so the suffix is never sent in a message or logged.
	NameSuffix      string `firestore:"nameSuffix,omitempty"`
	RejectionReason string `firestore:"rejectionReason,omitempty"`
	ScheduledID     string `firestore:"scheduledId,omitempty"`
	PostID          string `firestore:"postId,omitempty"`
	// CommunityID is the community a COMMUNITY_AVATAR is attached to (UpdateCommunity, in its transaction). Set once,
	// never cleared: a replaced avatar keeps it, so the retire step can tell it belonged to that community.
	CommunityID string `firestore:"communityId,omitempty"`
	// GroupID is the group chat a GROUP_AVATAR is attached to (UpdateGroupSettings), as CommunityID.
	GroupID   string     `firestore:"groupId,omitempty"`
	CreatedAt time.Time  `firestore:"createdAt"`
	ExpireAt  *time.Time `firestore:"expireAt,omitempty"`
	// ScreeningUntil is the screening claim (M-3): while it is in the future, one FinalizeUpload owns the
	// SafeSearch spend for this PENDING document and every other call answers MEDIA_NOT_READY. Set by ClaimScreening,
	// cleared by ReleaseScreening and by Resolve. A claim a crashed call left behind simply expires.
	ScreeningUntil *time.Time `firestore:"screeningUntil,omitempty"`
	// ScreenAttempts counts the screening claims this document has taken (security H-3): ClaimScreening increments it in
	// the claim write itself. At MediaMaxScreenAttempts the next FinalizeUpload REJECTS the document without a Vision call.
	ScreenAttempts int64 `firestore:"screenAttempts,omitempty"`
	// ScreenAssessed counts the claimed attempts that produced a valid assessment and did not end the document.
	// ReleaseScreening increments it in the release write it already makes. Retries = ScreenAttempts - ScreenAssessed.
	ScreenAssessed int64 `firestore:"screenAssessed,omitempty"`
	// RetiredAt is set by the profile_media_retired step once the document's replaced or removed
	// AVATAR objects have been tagged for deletion (customTime = RetiredAt; the bucket lifecycle rule deletes
	// them a day later). The resolvers refuse a retired document, so a retired image can never be set again. ExpireAt is
	// set with it (RetiredAt + RetiredDocTTL): until then the document keeps the image inside the account eraser and the
	// export.
	RetiredAt *time.Time `firestore:"retiredAt,omitempty"`
	// OrphanCheckAt is when the orphan sweep (orphan_sweep.go) next looks at this document. FinalizeUpload sets it to
	// readyAt + OrphanAfter on every READY document; Claim.Attach deletes it in the CreatePost transaction, so an
	// attached image is never a candidate. Absent = not a candidate. It is NOT a TTL field: Firestore never deletes on it,
	// the sweep does (objects first, document last). Indexed by the automatic single-field index (no override).
	OrphanCheckAt *time.Time `firestore:"orphanCheckAt,omitempty"`
	// OrphanedAt is the sweep's mark: set when a candidate was found held by nothing. From then on LoadForPost and the
	// resolvers refuse the document, so nothing new can attach it; the sweep deletes it on a run at least OrphanGrace later,
	// after checking the holders again, or removes the mark when something holds it after all.
	OrphanedAt *time.Time `firestore:"orphanedAt,omitempty"`
	// OrphanDeletingAt is the sweep's claim: phase 2 writes it before it deletes any object, and nothing ever removes it
	// (SetOrphanState cannot). A claimed document's objects may already be gone, so it is never restored: every later run
	// in delete mode finishes the delete, and LoadForPost and the resolvers refuse it as they refuse a mark.
	OrphanDeletingAt *time.Time `firestore:"orphanDeletingAt,omitempty"`
}

// Orphaned reports whether the orphan sweep has marked or claimed the document for deletion: nothing new may attach it.
func (d *Doc) Orphaned() bool { return d.OrphanedAt != nil || d.OrphanDeletingAt != nil }

// Deleting reports whether the orphan sweep has claimed the document (its objects may be gone): never restored.
func (d *Doc) Deleting() bool { return d.OrphanDeletingAt != nil }

// ThumbType is the content type of the thumbnail objects: ThumbContentType, else ContentType.
func (d *Doc) ThumbType() string {
	if d.ThumbContentType != "" {
		return d.ThumbContentType
	}
	return d.ContentType
}

// Published reports whether the document is publicly served (READY or READY_UNSCREENED).
func (d *Doc) Published() bool {
	return d.Status == string(StatusReady) || d.Status == string(StatusReadyUnscreened)
}

// CreateUploadsParams is everything the CreateUpload transaction needs.
type CreateUploadsParams struct {
	UID         string
	IdemKey     string
	RequestHash string
	// Docs are the media documents to create (IDs set); Created is stamped by the caller.
	Docs []Doc
}

// CreateUploadsResult is the outcome of CreateUploads. For a replay, ReplayIDs are the ids the first call reserved.
type CreateUploadsResult struct {
	ReplayIDs []string
	Attempts  int
}

// Resolution is the final state of a PENDING document.
type Resolution struct {
	Status          Status
	PublicPath      string
	ThumbPath       string
	Blurhash        string
	RejectionReason string
	// ExpireAt, when non-zero, keeps a TTL on the document (REJECTED docs); zero removes the field (published).
	ExpireAt time.Time
	// OrphanCheckAt, when non-zero, makes the published document an orphan-sweep candidate from that time on (READY:
	// readyAt + OrphanAfter); zero removes the field (REJECTED).
	OrphanCheckAt time.Time
}

// Repo is media's storage seam.
type Repo interface {
	// CreateUploads runs the CreateUpload transaction. ErrKeyReused is returned for a key used with another
	// request.
	CreateUploads(ctx context.Context, p CreateUploadsParams) (CreateUploadsResult, error)
	// GetMany reads media/{id} for every id in one GetAll; missing ids are absent.
	GetMany(ctx context.Context, ids []string) (map[string]*Doc, error)
	// ClaimScreening stamps screeningUntil = until and increments screenAttempts on a PENDING document, conditional on its UpdateTime (ErrConflict
	// when another call changed it first, so exactly one of several concurrent callers wins), and returns the new
	// UpdateTime the winner must use for Resolve and ReleaseScreening.
	ClaimScreening(ctx context.Context, id string, updateTime, until time.Time) (time.Time, error)
	// ReleaseScreening removes the claim ClaimScreening made, conditional on the UpdateTime it returned (ErrConflict
	// when the document moved on, which is fine: the claim is gone either way). When assessed, the same write also increments
	// screenAssessed (the attempt produced a valid assessment and consumed one of MEDIA_MAX_SCREEN_ATTEMPTS).
	ReleaseScreening(ctx context.Context, id string, updateTime time.Time, assessed bool) error
	// Resolve moves a PENDING document to its final state, conditional on its UpdateTime (ErrConflict when
	// another call changed it first) and clears any screening claim.
	Resolve(ctx context.Context, id string, updateTime time.Time, r Resolution) error
	// AddVisionUnits adds n units to the month's counter (scripts/cost-vision.sh reads it, and so does the monthly ceiling).
	AddVisionUnits(ctx context.Context, month string, n int64) error
	// VisionUnits reads the month's counter: 0 when it has no document or no units yet. It backs the project-wide
	// monthly ceiling (MEDIA_VISION_UNITS_PER_MONTH), which caches the answer per instance (1 read a minute at most).
	VisionUnits(ctx context.Context, month string) (int64, error)
	// Retire marks a published document retired: retiredAt and expireAt are written together by one field-level Update
	// (never a Set), conditional on the document's UpdateTime (ErrConflict when it changed since it was read, or is gone).
	Retire(ctx context.Context, id string, updateTime, retiredAt, expireAt time.Time) error
	// ListByOwner returns up to limit of uid's media documents (any order), resuming after the document id
	// `after` ("" = from the start).
	ListByOwner(ctx context.Context, uid, after string, limit int) ([]*Doc, error)
	// DeleteDocs deletes the documents in one batch (<= 500).
	DeleteDocs(ctx context.Context, ids []string) error
	// IDsByPost returns the ids of up to limit media documents attached to postID (any owner, any order). The post_delete
	// job reads it: an article's inline images are attached to its root post but are not in the post's media list.
	IDsByPost(ctx context.Context, postID string, limit int) ([]string, error)
}

// Errors of the repo.
var (
	// ErrKeyReused is returned by CreateUploads when the idempotency key was used with a different request.
	ErrKeyReused = errors.New("media: idempotency key reused with a different request")
	// ErrConflict means Resolve lost its UpdateTime precondition: another call finalized the document first.
	ErrConflict = errors.New("media: media document changed concurrently")
)

// WriteDeps are the cross-module collaborators of the CreateUpload transaction.
type WriteDeps struct {
	Idempotency *idempotency.Store
}

// FirestoreRepo implements Repo against the shared Firestore client.
type FirestoreRepo struct {
	client *firestore.Client
	w      WriteDeps
}

var _ Repo = (*FirestoreRepo)(nil)

// NewFirestoreRepo builds the repo on the process-wide Firestore client.
func NewFirestoreRepo(client *firestore.Client, w WriteDeps) *FirestoreRepo {
	return &FirestoreRepo{client: client, w: w}
}

func (r *FirestoreRepo) ref(id string) *firestore.DocumentRef {
	return r.client.Collection(mediaCollection).Doc(id)
}

func (r *FirestoreRepo) visionRef(month string) *firestore.DocumentRef {
	return r.client.Collection(adminCollection).Doc("vision-" + month)
}

// CreateUploads implements Repo.
func (r *FirestoreRepo) CreateUploads(ctx context.Context, p CreateUploadsParams) (CreateUploadsResult, error) {
	if r.w.Idempotency == nil {
		return CreateUploadsResult{}, errors.New("media: repo has no CreateUpload writers configured")
	}
	ctx, cancel := context.WithTimeout(ctx, createTxTimeout)
	defer cancel()
	var (
		res      CreateUploadsResult
		attempts int
	)
	_, err := store.RunTransaction(ctx, r.client, func(ctx context.Context, tx *firestore.Transaction) error {
		attempts++
		var err error
		res, err = r.createAttempt(ctx, tx, p)
		return err
	})
	res.Attempts = attempts
	if err != nil {
		return CreateUploadsResult{Attempts: attempts}, err
	}
	return res, nil
}

func (r *FirestoreRepo) createAttempt(ctx context.Context, tx *firestore.Transaction, p CreateUploadsParams) (CreateUploadsResult, error) {
	rec, err := r.w.Idempotency.Get(ctx, tx, p.IdemKey)
	switch {
	case err == nil:
		if rec.RequestHash != p.RequestHash {
			return CreateUploadsResult{}, ErrKeyReused
		}
		ids := splitIDs(rec.Result[idemMediaIDs])
		if len(ids) == 0 {
			return CreateUploadsResult{}, fmt.Errorf("media: idempotency record %s has no media ids", p.IdemKey)
		}
		return CreateUploadsResult{ReplayIDs: ids}, nil
	case !errors.Is(err, idempotency.ErrNotFound):
		return CreateUploadsResult{}, fmt.Errorf("media: idempotency lookup: %w", err)
	}
	b := store.NewFirestoreTxBatch(tx)
	ids := make([]string, len(p.Docs))
	for i := range p.Docs {
		d := p.Docs[i]
		ids[i] = d.ID
		b.Create(r.ref(d.ID), d)
	}
	r.w.Idempotency.Put(b, p.IdemKey, idempotency.Record{
		UID: p.UID, RPC: createRPC, RequestHash: p.RequestHash,
		Result:   map[string]string{idemMediaIDs: joinIDs(ids)},
		ExpireAt: time.Now().Add(idempotency.TTL),
	})
	if err := b.Err(); err != nil {
		return CreateUploadsResult{}, err
	}
	return CreateUploadsResult{}, nil
}

// GetMany implements Repo.
func (r *FirestoreRepo) GetMany(ctx context.Context, ids []string) (map[string]*Doc, error) {
	out := make(map[string]*Doc, len(ids))
	if len(ids) == 0 {
		return out, nil
	}
	refs := make([]*firestore.DocumentRef, len(ids))
	for i, id := range ids {
		refs[i] = r.ref(id)
	}
	snaps, err := r.client.GetAll(ctx, refs)
	if err != nil {
		return nil, fmt.Errorf("media: get %d media docs: %w", len(ids), err)
	}
	for _, s := range snaps {
		if !s.Exists() {
			continue
		}
		d, err := decode(s)
		if err != nil {
			return nil, err
		}
		out[s.Ref.ID] = d
	}
	return out, nil
}

func decode(s *firestore.DocumentSnapshot) (*Doc, error) {
	var d Doc
	if err := s.DataTo(&d); err != nil {
		return nil, fmt.Errorf("media: decode media %s: %w", s.Ref.ID, err)
	}
	d.ID, d.UpdateTime = s.Ref.ID, s.UpdateTime
	return &d, nil
}

// updateAt is the one UpdateTime-preconditioned field-level Update of a media document: never a Set (a write
// after the account eraser cannot recreate the document). A failed precondition and a missing document are both
// ErrConflict: the document is not in the state the caller read. what names the caller in the wrapped error.
func (r *FirestoreRepo) updateAt(ctx context.Context, id string, updates []firestore.Update, updateTime time.Time, what string) (time.Time, error) {
	wr, err := r.ref(id).Update(ctx, updates, firestore.LastUpdateTime(updateTime))
	switch status.Code(err) {
	case codes.OK:
		return wr.UpdateTime, nil
	case codes.FailedPrecondition, codes.NotFound:
		return time.Time{}, ErrConflict
	}
	return time.Time{}, fmt.Errorf("media: %s: %w", what, err)
}

// ClaimScreening implements Repo.
func (r *FirestoreRepo) ClaimScreening(ctx context.Context, id string, updateTime, until time.Time) (time.Time, error) {
	return r.updateAt(ctx, id, []firestore.Update{{Path: "screeningUntil", Value: until}, {Path: "screenAttempts", Value: firestore.Increment(1)}}, updateTime, "claim screening")
}

// ReleaseScreening implements Repo.
func (r *FirestoreRepo) ReleaseScreening(ctx context.Context, id string, updateTime time.Time, assessed bool) error {
	updates := []firestore.Update{{Path: "screeningUntil", Value: firestore.Delete}}
	if assessed {
		updates = append(updates, firestore.Update{Path: "screenAssessed", Value: firestore.Increment(1)})
	}
	_, err := r.updateAt(ctx, id, updates, updateTime, "release screening")
	return err
}

// Resolve implements Repo.
func (r *FirestoreRepo) Resolve(ctx context.Context, id string, updateTime time.Time, res Resolution) error {
	updates := []firestore.Update{
		{Path: "status", Value: string(res.Status)},
		{Path: "screeningUntil", Value: firestore.Delete},
		{Path: "publicPath", Value: orDelete(res.PublicPath)},
		{Path: "thumbPath", Value: orDelete(res.ThumbPath)},
		{Path: "blurhash", Value: orDelete(res.Blurhash)},
		{Path: "rejectionReason", Value: orDelete(res.RejectionReason)},
	}
	if res.ExpireAt.IsZero() {
		updates = append(updates, firestore.Update{Path: "expireAt", Value: firestore.Delete})
	} else {
		updates = append(updates, firestore.Update{Path: "expireAt", Value: res.ExpireAt})
	}
	if res.OrphanCheckAt.IsZero() {
		updates = append(updates, firestore.Update{Path: "orphanCheckAt", Value: firestore.Delete})
	} else {
		updates = append(updates, firestore.Update{Path: "orphanCheckAt", Value: res.OrphanCheckAt})
	}
	_, err := r.updateAt(ctx, id, updates, updateTime, "resolve media")
	return err
}

// Retire implements Repo: retiredAt and expireAt in one field-level Update.
func (r *FirestoreRepo) Retire(ctx context.Context, id string, updateTime, retiredAt, expireAt time.Time) error {
	_, err := r.updateAt(ctx, id, []firestore.Update{
		{Path: "retiredAt", Value: retiredAt},
		{Path: "expireAt", Value: expireAt},
	}, updateTime, "retire media")
	return err
}

func orDelete(s string) any {
	if s == "" {
		return firestore.Delete
	}
	return s
}

// AddVisionUnits implements Repo.
func (r *FirestoreRepo) AddVisionUnits(ctx context.Context, month string, n int64) error {
	_, err := r.visionRef(month).Set(ctx, map[string]any{
		"units":     firestore.Increment(n),
		"updatedAt": firestore.ServerTimestamp,
	}, firestore.MergeAll)
	if err != nil {
		return fmt.Errorf("media: add vision units: %w", err)
	}
	return nil
}

// VisionUnits implements Repo.
func (r *FirestoreRepo) VisionUnits(ctx context.Context, month string) (int64, error) {
	snap, err := r.visionRef(month).Get(ctx)
	if status.Code(err) == codes.NotFound {
		return 0, nil
	}
	if err != nil {
		return 0, fmt.Errorf("media: read vision units: %w", err)
	}
	var c struct {
		Units int64 `firestore:"units"`
	}
	if err := snap.DataTo(&c); err != nil {
		return 0, fmt.Errorf("media: decode vision units: %w", err)
	}
	return c.Units, nil
}

// ListByOwner implements Repo.
func (r *FirestoreRepo) ListByOwner(ctx context.Context, uid, after string, limit int) ([]*Doc, error) {
	return r.listWhere(ctx, "ownerId", uid, after, limit, "list by owner")
}

// listWhere returns up to limit media documents whose field equals value, after the document id after, in id order.
func (r *FirestoreRepo) listWhere(ctx context.Context, field, value, after string, limit int, what string) ([]*Doc, error) {
	q := r.client.Collection(mediaCollection).Where(field, "==", value).OrderBy(firestore.DocumentID, firestore.Asc)
	if after != "" {
		q = q.StartAfter(r.ref(after))
	}
	snaps, err := q.Limit(limit).Documents(ctx).GetAll()
	if err != nil {
		return nil, fmt.Errorf("media: %s: %w", what, err)
	}
	out := make([]*Doc, 0, len(snaps))
	for _, s := range snaps {
		d, err := decode(s)
		if err != nil {
			return nil, err
		}
		out = append(out, d)
	}
	return out, nil
}

// DeleteDocs implements Repo.
func (r *FirestoreRepo) DeleteDocs(ctx context.Context, ids []string) error {
	if len(ids) == 0 {
		return nil
	}
	b := store.NewFirestoreBatch(r.client)
	for _, id := range ids {
		b.Delete(r.ref(id))
	}
	return b.Commit(ctx)
}

// IDsByPost implements Repo: one equality query on postId (automatic single-field index), ids only.
func (r *FirestoreRepo) IDsByPost(ctx context.Context, postID string, limit int) ([]string, error) {
	docs, err := r.client.Collection(mediaCollection).Where("postId", "==", postID).Select().Limit(limit).Documents(ctx).GetAll()
	if err != nil {
		return nil, fmt.Errorf("media: ids by post: %w", err)
	}
	out := make([]string, 0, len(docs))
	for _, d := range docs {
		out = append(out, d.Ref.ID)
	}
	return out, nil
}
