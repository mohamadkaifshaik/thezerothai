// Package media owns media/{mediaId} and the SafeSearch counter admin/vision-{yyyymm}. It
// exposes Service (consumed by server.go, the Connect handler), Attacher and AvatarReader (consumed by posts and
// identity through their own consumer-side interfaces), the PostDelete job handler, and the Eraser/Exporter seams
// the account-lifecycle job uses.
//
// The pipeline: CreateUpload reserves 1-4 media ids and signs PUT URLs for a PRIVATE upload bucket;
// the client PUTs straight to GCS (media never passes through the API, the media rule); FinalizeUpload verifies
// size, type, MD5 and magic bytes, screens every image with SafeSearch, and only then
// copies it into the PUBLIC bucket. Unmoderated bytes are therefore never publicly readable. READY_UNSCREENED is no
// longer produced, but documents already in that state stay published.
package media

import (
	"context"
	"errors"
	"io"
	"time"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/objstore"
)

// FlagName is the wire name MediaService checks (FEATURE_MEDIA <-> "media").
const FlagName = "media"

// Status mirrors mediav1.MediaStatus as a plain string stored in the document.
type Status string

const (
	StatusPending         Status = "PENDING"
	StatusReady           Status = "READY"
	StatusReadyUnscreened Status = "READY_UNSCREENED"
	StatusRejected        Status = "REJECTED"
)

// Purpose mirrors mediav1.MediaPurpose.
type Purpose string

const (
	PurposePost Purpose = "POST"
	// PurposeScheduled is a still image reserved exclusively for a scheduled
	// post. The serving bucket is private. Never issue a draft read URL.
	PurposeScheduled      Purpose = "SCHEDULED_POST"
	ScheduledUploadHeader         = "X-Dz-Scheduled"
	PurposeAvatar         Purpose = "AVATAR"
	// PurposeCommunityAvatar is a community's avatar: uploaded like AVATAR (one image, the stricter Racy rule), attached
	// to one community by UpdateCommunity (Doc.CommunityID) and retired by the same job when replaced or removed.
	PurposeCommunityAvatar Purpose = "COMMUNITY_AVATAR"
	// PurposeGroupAvatar is a group chat's photo: as a community's avatar, attached by UpdateGroupSettings (Doc.GroupID).
	PurposeGroupAvatar Purpose = "GROUP_AVATAR"
)

// IsAvatarPurpose reports whether p is a single-image avatar purpose (the profile's, a community's or a group's).
func IsAvatarPurpose(p Purpose) bool {
	return p == PurposeAvatar || p == PurposeCommunityAvatar || p == PurposeGroupAvatar
}

// Content types (adds the GIF). The content-type table lives in this package: posts sees only
// MediaClaim.
const (
	ContentTypeJPEG = "image/jpeg"
	ContentTypeWebP = "image/webp"
	// ContentTypeGIF is accepted for POST media only, behind FEATURE_GIF (GifFlagName).
	ContentTypeGIF = "image/gif"
	ContentTypeMP4 = "video/mp4"
	MaxVideoBytes  = 96 << 20
	// UploadPartBytes is the size of every part of a video uploaded in parts but the last (which holds the rest). A part is
	// the most a dropped connection costs; 8 MiB is 32 s at 2 Mbit/s and a multiple of 256 KiB.
	UploadPartBytes = 8 << 20
	// MaxUploadParts is the most parts a video can have: MaxVideoBytes / UploadPartBytes, well under GCS's 32 sources per
	// compose, so one compose assembles any video.
	MaxUploadParts = MaxVideoBytes / UploadPartBytes
)

// GifFlagName is the wire name of FEATURE_GIF. CreateUpload with image/gif needs it on for the caller on
// top of FlagName; defined here because media must not import config consumers.
const GifFlagName = "gif"

// ContentDisclosureFlagName is the wire name of FEATURE_CONTENT_DISCLOSURE. Setting is_ai_generated on
// UploadItem needs it on for the caller on top of FlagName.
const ContentDisclosureFlagName = "content_disclosure"

// VideoLabelAIGenerated is bit 8 of MediaRef.video_labels (discloses AI-generated video).
const VideoLabelAIGenerated uint32 = 8

// Limits.
const (
	// Separate the post attachment limit from the signed upload batch size.
	MaxPerPost     = 20
	MaxUploadBatch = 4
	// MaxFullBytes and MaxThumbBytes are the signed x-goog-content-length-range upper bounds (POST and AVATAR).
	MaxFullBytes  = 2 << 20
	MaxThumbBytes = 256 << 10
	// MaxDimension bounds the declared width/height (the client resizes to <= 2048 px; this is a sanity bound).
	MaxDimension = 4096
	// MaxPixels bounds width x height of a verified image (FinalizeUpload reads the real size, B14). It is the square of
	// MaxDimension, so it never refuses a size CreateUpload accepted; a tighter cap would have to be declared there too.
	MaxPixels = MaxDimension * MaxDimension
	// MaxPostImageEdge and MaxAvatarEdge are the longest side a still image (JPEG or WebP) may declare for its purpose:
	// what the official client has always produced (posts 1,600 then 2,048 px, app image_processor.dart kPostFullEdge;
	// avatars a 400 px square, kAvatarFullEdge). A larger declaration only comes from a modified client and would publish
	// bytes every viewer downloads and decodes (a 4,096 px avatar shown in every list), so CreateUpload refuses it; verify
	// then holds the real pixels to the declaration (geometryOK). Avatars must also be square. GIFs (GIF_MAX_EDGE) and
	// videos (1,920) keep their own bounds. No aspect-ratio bound: the composer deliberately allows very thin photos.
	MaxPostImageEdge = 2048
	// MaxVideoEdge is the largest width or height of a post video (1080p in either orientation, with headroom).
	MaxVideoEdge  = 1920
	MaxAvatarEdge = 400
	// MaxBlurhashLen is the BlurHash length bound (common.MediaRef.blurhash <= 64 chars).
	MaxBlurhashLen = 64
	// UploadURLTTL is how long a signed PUT URL is valid.
	UploadURLTTL = 10 * time.Minute
	// PendingTTL is how long a PENDING (or REJECTED) document lives before Firestore's TTL removes it; it equals
	// the upload bucket's 2-day lifecycle rule.
	PendingTTL = 48 * time.Hour
)

// Ref is a published image (common.v1.MediaRef without the alt text, which belongs to the post).
type Ref struct {
	ID       string
	URL      string
	ThumbURL string
	Width    int
	Height   int
	Blurhash string
	// ContentType is the full object's type (common.MediaRef.content_type).
	ContentType   string
	VideoLabels   uint32
	IsAIGenerated bool
}

// Errors.
var (
	// ErrNotReady means a media id is missing, owned by someone else, of the wrong purpose, not READY, or already
	// attached to a post: one answer for all of them (no oracle).
	ErrNotReady = errors.New("media: not ready")
	// ErrInvalidID is returned for an id that is not a media id.
	ErrInvalidID = errors.New("media: invalid media id")
	// ErrGifNotSchedulable is returned by LoadForSchedule when an owned, ready,
	// unattached GIF is passed to SchedulePost (VALIDATION media_ids).
	ErrGifNotSchedulable = errors.New("media: gif cannot be scheduled")
)

// Likelihood mirrors Vision's likelihood scale.
type Likelihood int

const (
	LikelihoodUnknown Likelihood = iota
	LikelihoodVeryUnlikely
	LikelihoodUnlikely
	LikelihoodPossible
	LikelihoodLikely
	LikelihoodVeryLikely
)

// SafeSearch is the subset of Vision's SafeSearch annotation the policy uses.
type SafeSearch struct {
	Adult, Violence, Racy Likelihood
}

// Moderator screens images. SafeSearch reads one object of the upload bucket through its gs:// URI, so no image bytes cross
// the API. SafeSearchBytes screens bytes the API built itself: the contact sheet of a GIF's sampled frames;
// a client's upload is never relayed through it.
type Moderator interface {
	SafeSearch(ctx context.Context, object string) (SafeSearch, error)
	SafeSearchBytes(ctx context.Context, image []byte) (SafeSearch, error)
}

// Signer signs a V4 PUT URL for an object of the upload bucket (no GCS call).
type Signer interface {
	SignPut(ctx context.Context, object, contentType, md5b64 string, maxBytes int64, ttl time.Duration, now time.Time) (url string, headers map[string]string, err error)
}

// Objects is the two-bucket object seam FinalizeUpload and the cleanup paths use.
type Objects interface {
	// UploadAttrs and UploadHead read an object of the private upload bucket (1 Class B each).
	UploadAttrs(ctx context.Context, object string) (objstore.Attrs, error)
	// UploadHead with generation != 0 reads exactly that object generation and answers objstore.ErrGenerationChanged when it is
	// no longer live; 0 reads the live object.
	UploadHead(ctx context.Context, object string, n, generation int64) ([]byte, error)
	// WriteUploadTo streams a verified generation into a seekable video input.
	WriteUploadTo(context.Context, string, int64, int64, io.Writer) (int64, error)
	// Publish copies an upload object into the serving bucket with a private Cache-Control no longer than one signed read
	// (servingCacheControl) (1 Class A). The copy is
	// conditional on the source still being srcGeneration (the generation verify recorded): a replaced object answers
	// objstore.ErrGenerationChanged and nothing is published.
	Publish(ctx context.Context, uploadObject string, srcGeneration int64, publicObject, contentType string) error
	// ComposeUpload assembles the parts of a video, in order and pinned to the generations verify read, into one create-only
	// object of the upload bucket (1 Class A) and answers its attributes. A part replaced since, or a destination already
	// there, is objstore.ErrGenerationChanged; a missing part is objstore.ErrObjectNotFound.
	ComposeUpload(ctx context.Context, object, contentType string, parts []objstore.Part) (objstore.Attrs, error)
	// DeleteUpload and DeletePublic remove an object; a missing object is success (free operations).
	DeleteUpload(ctx context.Context, object string) error
	DeletePublic(ctx context.Context, object string) error
}

// Directory is the one thing media needs from identity: the account's creation time (the new-account tier of the
// Vision-units cap and the exhausted-cap policy). Implemented by a consumer-side adapter in apiserver over identity.Directory.
type Directory interface {
	AccountCreatedAt(ctx context.Context, uid string) (time.Time, error)
}

// FlagChecker is *flags.Registry's Enabled.
type FlagChecker interface {
	Enabled(uid, name string) bool
}

// IDGenerator draws media ids (*snowflake.Node).
type IDGenerator interface{ Generate() string }

// UploadItem is one requested image of CreateUpload.
type UploadItem struct {
	ContentType string
	FullBytes   int64
	ThumbBytes  int64
	Width       int
	Height      int
	// FullMD5 and ThumbMD5 are base64 MD5s of the files.
	FullMD5  string
	ThumbMD5 string
	// ThumbContentType is the thumbnail's type: "" means the same as ContentType.
	ThumbContentType string
	VideoLabels      uint32
	IsAIGenerated    bool
	// PartMD5s are the base64 MD5s of a video's UploadPartBytes parts (exactly PartCount(FullBytes) of them) when it is
	// uploaded in parts; FullMD5 is then empty and FullCRC32C (base64, big-endian) is required. Empty = one PUT.
	PartMD5s   []string
	FullCRC32C string
}

// PartCount is how many UploadPartBytes parts a full file of n bytes is cut into.
func PartCount(n int64) int { return int((n + UploadPartBytes - 1) / UploadPartBytes) }

// partSize is the size of part i of a full file of n bytes.
func partSize(n int64, i int) int64 { return min(UploadPartBytes, n-int64(i)*UploadPartBytes) }

// SignedPut is one signed upload URL.
type SignedPut struct {
	URL       string
	Headers   map[string]string
	ExpiresAt time.Time
}

// UploadTarget is the signed pair for one media id.
type UploadTarget struct {
	MediaID string
	// Full is unset when the item is uploaded in parts: Parts then holds one URL per part, in order.
	Full  SignedPut
	Parts []SignedPut
	Thumb SignedPut
}

// FinalizeItem is one image of FinalizeUpload.
type FinalizeItem struct {
	MediaID  string
	Blurhash string
}

// Result is one image's finalize outcome. Ref is set for READY and READY_UNSCREENED.
type Result struct {
	MediaID         string
	Status          Status
	Ref             *Ref
	RejectionReason string
}

// Service is the Connect handler's dependency.
type Service interface {
	// CreateUpload reserves len(items) media ids and signs their PUT URLs. It writes the idempotency record and
	// one media doc per item; a replay writes nothing. It makes no GCS call.
	// A GIF is POST only, exactly one item, full <= 2 MiB, declared edges <= GIF_MAX_EDGE, with a still
	// thumbnail named by UploadItem.ThumbContentType (JPEG or WebP); the Server needs gif on for the caller (checked before any read when
	// off). It writes the same records and makes no GCS call here; the client makes the two PUTs.
	CreateUpload(ctx context.Context, uid string, in CreateUploadInput) ([]UploadTarget, error)
	// FinalizeUpload verifies, screens and publishes the uploaded objects. Idempotent per item. It reads the
	// media docs and the Vision counter (cached 60 s), and writes per item one screening claim and one resolve, or a
	// claim and a release after a failed attempt, plus the Vision counter.
	// Vision units: 1 per image, 2 with VISION_SCREEN_THUMB, spent by one call per image at a
	// time (M-3): calls on one instance share a single flight and all get its result; across instances a
	// screeningUntil claim (30 s) on the PENDING document makes the loser answer the retryable MEDIA_NOT_READY after one
	// read, before any Vision call.
	// A GIF is screened by sampled frames: the API reads the whole private object (1 Class B,
	// <= 2 MiB, on top of the 4 attrs and 512-byte head reads of a photo pair), pre-scans it, and sends a 2 x 2 JPEG contact
	// sheet by bytes plus the thumbnail by URI: always 2 Vision units whatever VISION_SCREEN_THUMB says. Firestore is
	// unchanged. A GIF the pre-scan or sampler refuses (above GIF_MAX_FRAMES / GIF_MAX_EDGE / GIF_MAX_FRAME_AREA_SUM, a
	// frame outside the screen, the 2 s decode deadline, an unparseable stream) is REJECTED with 0 units; a busy GIF slot
	// (another GIF being sampled on this instance for 5 s) answers the retryable MEDIA_NOT_READY with 0 units. At the
	// Vision cap a GIF is REJECTED, never READY_UNSCREENED. Memory is bounded by a per-instance semaphore of 1 (see
	// gifscreen.go). The thumbnail is checked and published with its own type.
	FinalizeUpload(ctx context.Context, uid string, items []FinalizeItem) ([]Result, error)
}

// CreateUploadInput is the CreateUpload request at the domain layer.
type CreateUploadInput struct {
	IdempotencyKey string
	Purpose        Purpose
	Items          []UploadItem
}

// Reader is what other modules' adapters use to turn media ids into published refs.
type Reader interface {
	// ResolveAvatar returns the READY (or READY_UNSCREENED) AVATAR media id owned by uid. ErrNotReady otherwise,
	// a retired image included.
	ResolveAvatar(ctx context.Context, uid, mediaID string) (Ref, error)
}
