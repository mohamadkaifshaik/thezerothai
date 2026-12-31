package media

import (
	"context"
	"crypto/md5"
	"encoding/base64"
	"errors"
	"fmt"
	"hash/crc32"
	"io"
	"sort"
	"sync"
	"time"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/objstore"
)

// fakeRepo is an in-memory Repo. It is the unit-test stand-in for the Firestore repo.
type fakeRepo struct {
	mu     sync.Mutex
	docs   map[string]*Doc
	idem   map[string]fakeIdem
	vision map[string]int64
	// visionAdds counts AddVisionUnits calls, failed or not; visionReads counts VisionUnits calls.
	visionAdds  int
	visionReads int
	resolves    int
	claims      int // ClaimScreening calls, won or lost
	releases    int // ReleaseScreening calls
	getMany     int // GetMany calls
	retires     int // Retire calls, won or lost
	// failures
	createErr     error
	addVisionErr  error // AddVisionUnits fails (the usage counter write: it must never block or publish anything)
	readVisionErr error // VisionUnits fails (the monthly ceiling then admits on the last answer it has, or on none)
	retireErr     error
	resolveFn     func(id string) error
	claimFn       func(id string) error // ClaimScreening answers this error first (a lost claim race), counted in claims
}

type fakeIdem struct {
	hash string
	ids  []string
}

func newFakeRepo() *fakeRepo {
	return &fakeRepo{docs: map[string]*Doc{}, idem: map[string]fakeIdem{}, vision: map[string]int64{}}
}

func (r *fakeRepo) CreateUploads(_ context.Context, p CreateUploadsParams) (CreateUploadsResult, error) {
	r.mu.Lock()
	defer r.mu.Unlock()
	if r.createErr != nil {
		return CreateUploadsResult{}, r.createErr
	}
	if rec, ok := r.idem[p.IdemKey]; ok {
		if rec.hash != p.RequestHash {
			return CreateUploadsResult{}, ErrKeyReused
		}
		return CreateUploadsResult{ReplayIDs: rec.ids}, nil
	}
	ids := make([]string, len(p.Docs))
	for i := range p.Docs {
		d := p.Docs[i]
		d.UpdateTime = time.Unix(1, 0)
		r.docs[d.ID] = &d
		ids[i] = d.ID
	}
	r.idem[p.IdemKey] = fakeIdem{hash: p.RequestHash, ids: ids}
	return CreateUploadsResult{}, nil
}

func (r *fakeRepo) GetMany(_ context.Context, ids []string) (map[string]*Doc, error) {
	r.mu.Lock()
	defer r.mu.Unlock()
	r.getMany++
	out := map[string]*Doc{}
	for _, id := range ids {
		if d, ok := r.docs[id]; ok {
			c := *d
			out[id] = &c
		}
	}
	return out, nil
}

func (r *fakeRepo) Resolve(_ context.Context, id string, updateTime time.Time, res Resolution) error {
	r.mu.Lock()
	defer r.mu.Unlock()
	r.resolves++
	if r.resolveFn != nil {
		if err := r.resolveFn(id); err != nil {
			return err
		}
	}
	d, ok := r.docs[id]
	if !ok || !d.UpdateTime.Equal(updateTime) {
		return ErrConflict
	}
	d.Status, d.PublicPath, d.ThumbPath = string(res.Status), res.PublicPath, res.ThumbPath
	d.ScreeningUntil = nil
	d.Blurhash, d.RejectionReason = res.Blurhash, res.RejectionReason
	if res.ExpireAt.IsZero() {
		d.ExpireAt = nil
	} else {
		e := res.ExpireAt
		d.ExpireAt = &e
	}
	if res.OrphanCheckAt.IsZero() {
		d.OrphanCheckAt = nil
	} else {
		o := res.OrphanCheckAt
		d.OrphanCheckAt = &o
	}
	d.UpdateTime = d.UpdateTime.Add(time.Second)
	return nil
}

// ClaimScreening mirrors FirestoreRepo: the UpdateTime precondition makes exactly one concurrent caller win.
func (r *fakeRepo) ClaimScreening(_ context.Context, id string, updateTime, until time.Time) (time.Time, error) {
	r.mu.Lock()
	defer r.mu.Unlock()
	r.claims++
	if r.claimFn != nil {
		if err := r.claimFn(id); err != nil {
			return time.Time{}, err
		}
	}
	d, ok := r.docs[id]
	if !ok || !d.UpdateTime.Equal(updateTime) {
		return time.Time{}, ErrConflict
	}
	u := until
	d.ScreeningUntil = &u
	d.ScreenAttempts++
	d.UpdateTime = d.UpdateTime.Add(time.Second)
	return d.UpdateTime, nil
}

func (r *fakeRepo) ReleaseScreening(_ context.Context, id string, updateTime time.Time, assessed bool) error {
	r.mu.Lock()
	defer r.mu.Unlock()
	r.releases++
	d, ok := r.docs[id]
	if !ok || !d.UpdateTime.Equal(updateTime) {
		return ErrConflict
	}
	d.ScreeningUntil = nil
	if assessed {
		d.ScreenAssessed++
	}
	d.UpdateTime = d.UpdateTime.Add(time.Second)
	return nil
}

// Retire mirrors FirestoreRepo: the UpdateTime precondition, and retiredAt plus expireAt written together.
func (r *fakeRepo) Retire(_ context.Context, id string, updateTime, retiredAt, expireAt time.Time) error {
	r.mu.Lock()
	defer r.mu.Unlock()
	r.retires++
	if r.retireErr != nil {
		return r.retireErr
	}
	d, ok := r.docs[id]
	if !ok || !d.UpdateTime.Equal(updateTime) {
		return ErrConflict
	}
	d.RetiredAt, d.ExpireAt = &retiredAt, &expireAt
	d.UpdateTime = d.UpdateTime.Add(time.Second)
	return nil
}

func (r *fakeRepo) AddVisionUnits(ctx context.Context, month string, n int64) error {
	if err := ctx.Err(); err != nil { // like Firestore: a cancelled request context fails the write
		return err
	}
	r.mu.Lock()
	defer r.mu.Unlock()
	r.visionAdds++
	if r.addVisionErr != nil {
		return r.addVisionErr
	}
	r.vision[month] += n
	return nil
}

func (r *fakeRepo) VisionUnits(ctx context.Context, month string) (int64, error) {
	if err := ctx.Err(); err != nil {
		return 0, err
	}
	r.mu.Lock()
	defer r.mu.Unlock()
	r.visionReads++
	if r.readVisionErr != nil {
		return 0, r.readVisionErr
	}
	return r.vision[month], nil
}

func (r *fakeRepo) ListByOwner(_ context.Context, uid, after string, limit int) ([]*Doc, error) {
	r.mu.Lock()
	defer r.mu.Unlock()
	var ids []string
	for id, d := range r.docs {
		if d.OwnerID == uid && id > after {
			ids = append(ids, id)
		}
	}
	sort.Strings(ids)
	if len(ids) > limit {
		ids = ids[:limit]
	}
	out := make([]*Doc, len(ids))
	for i, id := range ids {
		c := *r.docs[id]
		out[i] = &c
	}
	return out, nil
}

func (r *fakeRepo) DeleteDocs(_ context.Context, ids []string) error {
	r.mu.Lock()
	defer r.mu.Unlock()
	for _, id := range ids {
		delete(r.docs, id)
	}
	return nil
}

// fakeObjects models both buckets.
type fakeObjects struct {
	mu        sync.Mutex
	upload    map[string]fakeObject
	public    map[string]string // object -> content type
	deleted   []string
	publishes int
	// failures
	attrsErr   error
	publishErr error
	deletePub  error
	// publishHook, when set, runs once at the start of the next Publish whose source is `publishOn` (a mid-call
	// hook modelling a concurrent finalize); it is cleared before it runs.
	publishHook func()
	publishOn   string
	// composes counts ComposeUpload calls; composeErr fails the next ones.
	composes   int
	composeErr error
}

type fakeObject struct {
	data        []byte
	contentType string
	// attrsMD5 overrides the stored MD5 (to model a corrupt upload); nil means md5(data).
	attrsMD5 []byte
	size     int64 // 0 means len(data)
	// gen is the object generation; 0 means 1. A re-PUT of the signed URL is modelled by storing a copy with a higher gen.
	gen int64
	// composed marks an object ComposeUpload wrote: like GCS, it has a CRC32C and no MD5.
	composed bool
}

func newFakeObjects() *fakeObjects {
	return &fakeObjects{upload: map[string]fakeObject{}, public: map[string]string{}}
}

// genOf is the live generation of a fake object (0 = 1, like a freshly created object).
func (f fakeObject) genOf() int64 {
	if f.gen == 0 {
		return 1
	}
	return f.gen
}

func (o *fakeObjects) UploadAttrs(_ context.Context, object string) (objstore.Attrs, error) {
	o.mu.Lock()
	defer o.mu.Unlock()
	if o.attrsErr != nil {
		return objstore.Attrs{}, o.attrsErr
	}
	f, ok := o.upload[object]
	if !ok {
		return objstore.Attrs{}, objstore.ErrObjectNotFound
	}
	sum := md5.Sum(f.data)
	m := sum[:]
	if f.attrsMD5 != nil {
		m = f.attrsMD5
	}
	if f.composed {
		m = nil
	}
	size := int64(len(f.data))
	if f.size != 0 {
		size = f.size
	}
	return objstore.Attrs{Size: size, ContentType: f.contentType, MD5: m, CRC32C: crc32.Checksum(f.data, crc32.MakeTable(crc32.Castagnoli)), Generation: f.genOf()}, nil
}

func (o *fakeObjects) ComposeUpload(_ context.Context, object, contentType string, parts []objstore.Part) (objstore.Attrs, error) {
	o.mu.Lock()
	defer o.mu.Unlock()
	o.composes++
	if o.composeErr != nil {
		return objstore.Attrs{}, o.composeErr
	}
	if _, ok := o.upload[object]; ok {
		return objstore.Attrs{}, objstore.ErrGenerationChanged // create-only destination
	}
	var data []byte
	for _, p := range parts {
		f, ok := o.upload[p.Object]
		if !ok {
			return objstore.Attrs{}, objstore.ErrObjectNotFound
		}
		if f.genOf() != p.Generation {
			return objstore.Attrs{}, objstore.ErrGenerationChanged
		}
		data = append(data, f.data...)
	}
	o.upload[object] = fakeObject{data: data, contentType: contentType, composed: true}
	return objstore.Attrs{Size: int64(len(data)), ContentType: contentType, CRC32C: crc32.Checksum(data, crc32.MakeTable(crc32.Castagnoli)), Generation: 1}, nil
}

func (o *fakeObjects) UploadHead(_ context.Context, object string, n, generation int64) ([]byte, error) {
	o.mu.Lock()
	defer o.mu.Unlock()
	f, ok := o.upload[object]
	if !ok {
		return nil, objstore.ErrObjectNotFound // like the real store: a pinned read of a missing object is a 404, not "changed"
	}
	if generation != 0 && f.genOf() != generation {
		return nil, objstore.ErrGenerationChanged
	}
	if int64(len(f.data)) < n {
		n = int64(len(f.data))
	}
	return f.data[:n], nil
}

func (o *fakeObjects) Publish(_ context.Context, uploadObject string, srcGeneration int64, publicObject, contentType string) error {
	o.mu.Lock()
	if hook := o.publishHook; hook != nil && (o.publishOn == "" || o.publishOn == uploadObject) {
		o.publishHook = nil
		o.mu.Unlock()
		hook()
		o.mu.Lock()
	}
	defer o.mu.Unlock()
	if o.publishErr != nil {
		return o.publishErr
	}
	f, ok := o.upload[uploadObject]
	if !ok {
		return objstore.ErrObjectNotFound
	}
	if srcGeneration != 0 && f.genOf() != srcGeneration {
		return objstore.ErrGenerationChanged // ifSourceGenerationMatch failed: the bytes are not the ones screened
	}
	o.publishes++
	o.public[publicObject] = contentType
	return nil
}

func (o *fakeObjects) DeleteUpload(_ context.Context, object string) error {
	o.mu.Lock()
	defer o.mu.Unlock()
	delete(o.upload, object)
	o.deleted = append(o.deleted, "u:"+object)
	return nil
}

func (o *fakeObjects) DeletePublic(_ context.Context, object string) error {
	o.mu.Lock()
	defer o.mu.Unlock()
	if o.deletePub != nil {
		return o.deletePub
	}
	delete(o.public, object)
	o.deleted = append(o.deleted, "p:"+object)
	return nil
}

// fakeSigner returns a URL naming the object.
type fakeSigner struct{ calls int }

func (s *fakeSigner) SignPut(_ context.Context, object, contentType, md5b64 string, maxBytes int64, ttl time.Duration, now time.Time) (string, map[string]string, error) {
	s.calls++
	return "https://upload.test/" + object, map[string]string{
		"Content-Type": contentType, "Content-MD5": md5b64,
		"x-goog-content-length-range": fmt.Sprintf("0,%d", maxBytes),
		objstore.CreateOnlyHeader:     objstore.CreateOnlyValue,
	}, nil
}

// fakeModerator scripts SafeSearch answers per object.
type fakeModerator struct {
	mu    sync.Mutex
	calls []string
	by    map[string]SafeSearch
	err   error
	// onCall, when set, runs once inside the next SafeSearch (a concurrent finalize resolving the doc and deleting
	// the private objects while Vision is in flight); a non-nil result is returned as the call's error.
	onCall func() error
	// byteCalls records SafeSearchBytes arguments (a GIF's contact sheet); bytesBy scripts the verdict (nil = all zero).
	byteCalls [][]byte
	bytesBy   func([]byte) SafeSearch
	bytesErr  error
	// errBy scripts a per-object SafeSearch error (the other objects still answer).
	errBy map[string]error
	// honorCtx makes SafeSearch fail like the real client does when its context ends during the call.
	honorCtx bool
}

func (m *fakeModerator) SafeSearchBytes(_ context.Context, image []byte) (SafeSearch, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	m.byteCalls = append(m.byteCalls, image)
	if m.bytesErr != nil {
		return SafeSearch{}, m.bytesErr
	}
	if m.bytesBy != nil {
		return m.bytesBy(image), nil
	}
	return SafeSearch{}, nil
}

func (m *fakeModerator) SafeSearch(ctx context.Context, object string) (SafeSearch, error) {
	m.mu.Lock()
	m.calls = append(m.calls, object)
	hook := m.onCall
	m.onCall = nil
	m.mu.Unlock()
	// The hook runs outside the lock so it may drive another FinalizeUpload (a second instance) that would itself
	// reach SafeSearch if the screening claim failed to stop it; the test then fails on the call count, not by hanging.
	if hook != nil {
		if err := hook(); err != nil {
			return SafeSearch{}, err
		}
	}
	if m.honorCtx && ctx.Err() != nil {
		return SafeSearch{}, ctx.Err()
	}
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.err != nil {
		return SafeSearch{}, m.err
	}
	if err := m.errBy[object]; err != nil {
		return SafeSearch{}, err
	}
	return m.by[object], nil
}

type fakeDirectory struct {
	created time.Time
	err     error
}

func (d fakeDirectory) AccountCreatedAt(context.Context, string) (time.Time, error) {
	return d.created, d.err
}

type seqIDs struct {
	mu sync.Mutex
	n  int
}

func (s *seqIDs) Generate() string {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.n++
	return fmt.Sprintf("%019d", 1000+s.n)
}

func md5b64(data []byte) string {
	sum := md5.Sum(data)
	return base64.StdEncoding.EncodeToString(sum[:])
}

// jpegBytes and webpBytes are minimal file headers of the size item() declares (1200 x 800), carrying tag so every
// file has its own MD5. verify reads the real pixel size (B14), so a fixture for another declared size uses
// jpegSized / webpSized.
func jpegBytes(tag string) []byte { return jpegSized(tag, 1200, 800) }
func webpBytes(tag string) []byte { return webpSized(tag, 1200, 800) }

// jpegSegment is one JPEG marker segment (the 16-bit length counts itself).
func jpegSegment(marker byte, payload []byte) []byte {
	n := len(payload) + 2
	return append([]byte{0xFF, marker, byte(n >> 8), byte(n)}, payload...)
}

// jpegSized is SOI, a JFIF APP0, a COM segment holding tag, and a baseline grayscale SOF0 of w x h: what
// image/jpeg.DecodeConfig needs to report the size (no pixel data follows).
func jpegSized(tag string, w, h int) []byte {
	b := []byte{0xFF, 0xD8}
	b = append(b, jpegSegment(0xE0, []byte("JFIF\x00\x01\x01\x00\x00\x01\x00\x01\x00\x00"))...)
	b = append(b, jpegSegment(0xFE, []byte(tag))...)
	return append(b, jpegSegment(0xC0, []byte{8, byte(h >> 8), byte(h), byte(w >> 8), byte(w), 1, 1, 0x11, 0})...)
}

// vp8Frame is the start of a lossy VP8 key frame of w x h: frame tag (key frame, shown), start code, 14-bit sizes.
func vp8Frame(w, h int) []byte {
	return []byte{0x10, 0x00, 0x00, 0x9d, 0x01, 0x2a, byte(w), byte(w>>8) & 0x3f, byte(h), byte(h>>8) & 0x3f}
}

// vp8lHeader is the start of a lossless VP8L bitstream of w x h: the 0x2f signature, then w-1 and h-1 in 14 bits each.
func vp8lHeader(w, h int) []byte {
	bits := uint32(w-1)&0x3fff | (uint32(h-1)&0x3fff)<<14
	return []byte{0x2f, byte(bits), byte(bits >> 8), byte(bits >> 16), byte(bits >> 24)}
}

// webpSized is a simple lossy WebP of w x h whose VP8 chunk carries tag after the frame header.
func webpSized(tag string, w, h int) []byte {
	return riff(chunk("VP8 ", append(vp8Frame(w, h), tag...)))
}

type fakeFlags map[string]bool

func (f fakeFlags) Enabled(_, name string) bool { return f[name] }

// fakePosts answers PostGone from a set of live posts.
type fakePosts struct {
	live map[string]bool
	err  error
}

func (p fakePosts) PostGone(_ context.Context, id string) (bool, error) {
	return !p.live[id], p.err
}

type fakePublisher struct {
	msgs [][]byte
	err  error
}

func (p *fakePublisher) Publish(_ context.Context, data []byte) error {
	p.msgs = append(p.msgs, data)
	return p.err
}

// fakeTagger records every customTime patch of the public bucket.
type fakeTagger struct {
	mu    sync.Mutex
	calls []taggedObject
	err   error
	// failOn, when non-empty, fails the patch of that one object (a partial failure between the two objects).
	failOn string
}

type taggedObject struct {
	object string
	at     time.Time
}

func (t *fakeTagger) SetPublicCustomTime(_ context.Context, object string, at time.Time) error {
	t.mu.Lock()
	defer t.mu.Unlock()
	if t.err != nil || (t.failOn != "" && t.failOn == object) {
		if t.err != nil {
			return t.err
		}
		return errors.New("tag failed")
	}
	t.calls = append(t.calls, taggedObject{object: object, at: at})
	return nil
}

// fakeProfileImages answers the fresh users/{uid} read: the URLs each uid's profile holds now.
type fakeProfileImages struct {
	mu    sync.Mutex
	urls  map[string][]string
	reads int
	err   error
}

func (f *fakeProfileImages) ProfileImageURLs(_ context.Context, uid string) ([]string, bool, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.reads++
	if f.err != nil {
		return nil, false, f.err
	}
	u, ok := f.urls[uid]
	return u, ok, nil
}

// IDsByPost answers the post's attached documents from the fake's docs (the post_delete job's read).
func (r *fakeRepo) IDsByPost(_ context.Context, postID string, limit int) ([]string, error) {
	r.mu.Lock()
	defer r.mu.Unlock()
	var out []string
	for id, d := range r.docs {
		if d.PostID == postID && len(out) < limit {
			out = append(out, id)
		}
	}
	return out, nil
}

func (o *fakeObjects) WriteUploadTo(ctx context.Context, object string, n, generation int64, w io.Writer) (int64, error) {
	b, err := o.UploadHead(ctx, object, n, generation)
	if err != nil {
		return 0, err
	}
	written, err := w.Write(b)
	return int64(written), err
}
