package media

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"errors"
	"fmt"
	"log/slog"
	"regexp"
	"strings"
	"sync/atomic"
	"time"

	"connectrpc.com/connect"
	"golang.org/x/sync/singleflight"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/idempotency"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ratelimit"
)

// Request-log fields. They ride on the mw.Logging line; values are enums, counts and booleans only: never a uid,
// object path or URL.
const (
	fieldOp                = "media_op"
	fieldPurpose           = "purpose" // POST or AVATAR (enum only)
	fieldOutcome           = "outcome"
	fieldImages            = "media_images"
	fieldContentType       = "content_type" // image/jpeg, image/webp or image/gif (validated or from the stored document)
	fieldReady             = "media_ready"
	fieldRejected          = "media_rejected"
	fieldVisionUnits       = "vision_units"
	fieldAttemptsExhausted = "attempts_exhausted"    // "assessed" or "claims" (A5.4 pre-check)
	fieldConverged         = "finalize_converged"    // a lost finalize race answered with the winner's result
	fieldBusy              = "finalize_busy"         // another call holds the screening claim (M-3): MEDIA_NOT_READY, no Vision units
	fieldJoined            = "finalize_joined"       // answered with the result of a same-instance call already finalizing this image
	fieldScreenOutcome     = "screen_outcome"        // ready, rejected_policy, rejected_invalid, assessed (an attempt consumed), unassessed (a retry consumed) or no_time (a retry consumed: under minVisionBudget of the request was left), deadline_contended (a retry consumed: the GIF decode expired while another screening ran)
	fieldScreenClaims      = "screen_claims"         // the doc's screenAttempts after this call's claim
	fieldScreenAssessed    = "screen_assessed"       // the doc's screenAssessed after this call
	fieldUnitsRefused      = "units_daily_refused"   // media_vision_units_daily refused the call before the claim (A5.5)
	fieldMonthRefused      = "units_monthly_refused" // the monthly Vision ceiling (MEDIA_VISION_UNITS_PER_MONTH) refused the call before any charge
	fieldGifBusy           = "gif_busy"              // the GIF or video slot stayed busy for GifQueueWait: no claim, no write (A5.1)
)

// mediaIDPattern is the media id shape (19-digit zero-padded Snowflake decimal, like post ids).
var mediaIDPattern = regexp.MustCompile(`^[0-9]{19}$`)

// base83 is BlurHash's alphabet.
var blurhashPattern = regexp.MustCompile(`^[0-9A-Za-z#$%*+,\-.:;=?@\[\]^_{|}~]{0,64}$`)

// md5b64Pattern is the base64 of a 16-byte MD5 (22 chars + "==").
var md5b64Pattern = regexp.MustCompile(`^[A-Za-z0-9+/]{22}==$`)

// crc32cB64Pattern is the base64 of a 4-byte CRC32C (6 chars + "==").
var crc32cB64Pattern = regexp.MustCompile(`^[A-Za-z0-9+/]{6}==$`)

// Rejection reasons are safe to show to the user (MediaResult.rejection_reason).
const (
	reasonInvalid  = "This image could not be used. Please choose a different one."
	reasonPolicy   = "This image can't be used because it may break the community rules."
	reasonAttempts = "We couldn't check this image. Remove it and choose another."
	// reasonGifLarge is the pre-scan refusal and the decode deadline.
	reasonGifLarge = "This GIF is too large or too long."
	// reasonLocation is a photo or video that still carries where it was taken (metascan.go). The app strips it before
	// upload, so this mostly reaches older builds and other clients.
	reasonLocation = "This file includes location data, so it can't be posted. Update the app or choose another."
	// reasonIdentifying is a JPEG whose EXIF carries an embedded thumbnail or a serial number or owner name (metascan.go).
	// Like reasonLocation it reaches older builds and other clients only: the app clears all EXIF before upload.
	reasonIdentifying = "This photo includes camera details that could identify it, so it can't be posted. Update the app or choose another."
)

// Deps is everything New needs.
type Deps struct {
	Repo      Repo
	Signer    Signer
	Objects   Objects
	Moderator Moderator
	Directory Directory
	IDs       IDGenerator
	// NameSuffix returns the random suffix of a new upload's public object names; nil means newNameSuffix (crypto/rand).
	// Overridable for tests only.
	NameSuffix func() (string, error)
	// PublicBaseURL is the URL prefix public objects are served from, no trailing slash.
	PublicBaseURL string
	// NewAccountWindow decides the new-account tier of the per-uid Vision-units cap.
	NewAccountWindow time.Duration
	// ScreenThumb is VISION_SCREEN_THUMB: screen the thumbnail too.
	ScreenThumb bool
	// GifMaxEdge is GIF_MAX_EDGE: the largest declared GIF width or height at CreateUpload. 0 means 1,280.
	// GifMaxFrames and GifMaxFrameAreaSum are GIF_MAX_FRAMES and GIF_MAX_FRAME_AREA_SUM, the pre-scan limits of
	// FinalizeUpload's frame-sampled screen (D11). 0 means 300 and 50,000,000 pixels.
	GifMaxEdge         int
	GifMaxFrames       int
	GifMaxFrameAreaSum int64
	// MediaMaxScreenAttempts is MEDIA_MAX_SCREEN_ATTEMPTS: screening claims per media document before it is REJECTED. 0 means 3.
	// MediaMaxScreenAttempts is MEDIA_MAX_SCREEN_ATTEMPTS (revised later): attempts that produced a valid assessment
	// (screenAssessed) before the document is REJECTED. 0 means 3.
	MediaMaxScreenAttempts int
	// MediaMaxScreenRetries is MEDIA_MAX_SCREEN_RETRIES: claimed attempts with no valid assessment. nil means 5; a pointer because 0 is a valid setting.
	// With the attempts it sets the claims ceiling on screenAttempts.
	MediaMaxScreenRetries *int
	// VisionUnitsPerDay and VisionUnitsPerDayNewAccount are MEDIA_VISION_UNITS_PER_DAY and MEDIA_VISION_UNITS_PER_DAY_NEW_ACCOUNT: the per-uid Vision
	// units a day this instance allows (A5.5). 0 means 60 and 12.
	VisionUnitsPerDay           int64
	VisionUnitsPerDayNewAccount int64
	// VisionUnitsPerMonth is MEDIA_VISION_UNITS_PER_MONTH: the project-wide ceiling on the month's Vision units (admin/vision-{yyyymm}),
	// the bill guard the per-uid caps cannot be (they are per instance and per account). 0 turns it off. See monthCeiling.
	VisionUnitsPerMonth int64
	// SharedCaps, when set (RATE_LIMIT_SHARED_DAILY_CAPS), also counts the Vision-units cap across every instance, so it
	// holds per uid per day rather than per instance lifetime. Nil keeps it in memory.
	SharedCaps ratelimit.SharedCounter
	// GifScreenSlots is GIF_SCREEN_SLOTS: GIFs read and sampled at once on this instance (0 = 2). VideoScreenSlots is
	// VIDEO_SCREEN_SLOTS: videos checked at once (0 = 1; the memory budget in gifscreen.go holds one video). A GIF never waits
	// behind a video and the reverse.
	GifScreenSlots   int
	VideoScreenSlots int
	// GifQueueWait is how long a GIF or video waits for its per-instance screening slot before MEDIA_NOT_READY (0 = 5 s) and
	// GifDecodeTimeout the sampler's deadline (0 = 2 s). Overridable for tests.
	GifQueueWait     time.Duration
	GifDecodeTimeout time.Duration
	// Sheets builds the GIF and video contact sheets. Nil means in this process (localSheets, over Objects and this
	// service's screening counters).
	Sheets SheetMaker
	// Now is overridable for tests; nil means time.Now.
	Now func() time.Time
	Log *slog.Logger
}

type service struct {
	Deps
	// flight collapses concurrent FinalizeUpload calls for one media id on this instance (M-3, part a); the
	// screening claim (part b) covers the other instances.
	flight singleflight.Group
	// gifSlot and videoSlot are the screening semaphores (GifScreenSlots and VideoScreenSlots): a GIF holds one gifSlot from its
	// object read until its contact sheet is encoded; a video holds one videoSlot from its clip's write until its contact sheet is
	// encoded and the clip is removed. Each is held by its own kind only.
	gifSlot   chan struct{}
	videoSlot chan struct{}
	// active counts the screenings holding a slot of either kind right now; starts counts every slot acquisition, ever. A GIF's
	// decode is contended when another screening was in flight at its start or a slot was acquired during it (gifSheet).
	active atomic.Int32
	starts atomic.Uint64
	// unitsCap and unitsCapNew are the per-uid Vision-units daily cap (media_vision_units_daily, A5.5), established and new-account tiers; in memory
	// per instance, reset by a restart.
	unitsCap, unitsCapNew *ratelimit.DailyCap
	// month is this instance's cached view of the month's Vision counter, for the monthly ceiling (VisionUnitsPerMonth).
	month monthUsage
	// sheets is Deps.Sheets, or localSheets when that is nil.
	sheets SheetMaker
}

// New builds the media service. Missing dependencies are a programming error caught at startup.
func New(d Deps) (Service, error) {
	switch {
	case d.Repo == nil || d.Signer == nil || d.Objects == nil || d.Moderator == nil || d.Directory == nil || d.IDs == nil:
		return nil, errors.New("media: service needs Repo, Signer, Objects, Moderator, Directory and IDs")
	case d.PublicBaseURL == "":
		return nil, errors.New("media: service needs PublicBaseURL")
	}
	if d.Now == nil {
		d.Now = time.Now
	}
	if d.NameSuffix == nil {
		d.NameSuffix = newNameSuffix
	}
	if d.Log == nil {
		d.Log = slog.Default()
	}
	if d.VisionUnitsPerDay <= 0 {
		d.VisionUnitsPerDay = defaultVisionUnitsPerDay
	}
	if d.VisionUnitsPerDayNewAccount <= 0 {
		d.VisionUnitsPerDayNewAccount = defaultVisionUnitsPerDayNewAccount
	}
	if d.GifScreenSlots <= 0 {
		d.GifScreenSlots = defaultGifScreenSlots
	}
	if d.VideoScreenSlots <= 0 {
		d.VideoScreenSlots = defaultVideoScreenSlots
	}
	s := &service{
		Deps: d, gifSlot: make(chan struct{}, d.GifScreenSlots), videoSlot: make(chan struct{}, d.VideoScreenSlots),
		unitsCap:    ratelimit.NewDailyCap(d.VisionUnitsPerDay).WithClock(d.Now).WithShared(d.SharedCaps, limitVisionUnitsDaily),
		unitsCapNew: ratelimit.NewDailyCap(d.VisionUnitsPerDayNewAccount).WithClock(d.Now).WithShared(d.SharedCaps, limitVisionUnitsDaily+"_new_account"),
	}
	s.sheets = d.Sheets
	if s.sheets == nil {
		s.sheets = &localSheets{objects: d.Objects, active: &s.active, starts: &s.starts}
	}
	return s, nil
}

// extension maps an accepted content type to the object extension.
func extension(contentType string) string {
	switch contentType {
	case ContentTypeMP4:
		return "mp4"
	case ContentTypeWebP:
		return "webp"
	case ContentTypeGIF:
		return "gif"
	}
	return "jpg"
}

// thumbTypeOf is the thumbnail type of an upload item: its own, else the full image's (an older client sends none).
func thumbTypeOf(it UploadItem) string {
	if it.ThumbContentType != "" {
		return it.ThumbContentType
	}
	return it.ContentType
}

// storedThumbType is what the media doc stores: "" when the thumbnail has the full image's type (absent = same).
func storedThumbType(it UploadItem) string {
	if it.ThumbContentType == it.ContentType {
		return ""
	}
	return it.ThumbContentType
}

func uploadObject(uid, id, ext string) string      { return "u/" + uid + "/" + id + "." + ext }
func uploadThumbObject(uid, id, ext string) string { return "u/" + uid + "/" + id + "_t." + ext }

// partObject is part i of a video uploaded in parts, next to the object FinalizeUpload composes it into.
func partObject(uploadPath string, i int) string { return fmt.Sprintf("%s.p%02d", uploadPath, i) }

// uploadObjects is every private object a document may have in the upload bucket: the full file, its parts and the
// thumbnail.
func uploadObjects(d *Doc) []string {
	out := []string{d.UploadPath}
	for i := range d.PartMD5s {
		out = append(out, partObject(d.UploadPath, i))
	}
	return append(out, d.ThumbUploadPath)
}

// nameSuffixLen is the number of random bytes behind a public object name suffix (128 bits).
const nameSuffixLen = 16

// newNameSuffix returns 128 bits from crypto/rand as 32 lowercase hex characters. The serving bucket is private now
// (reads go through signed URLs after an audience check), but a signed URL can be passed on and older objects were
// public-read, so names stay unguessable from the media id: defence in depth, not the access control itself. The alphabet has no "_" and no "-",
// so the suffix can never be confused with the id separator or the thumbnail marker.
func newNameSuffix() (string, error) {
	var b [nameSuffixLen]byte
	if _, err := rand.Read(b[:]); err != nil {
		return "", fmt.Errorf("media: name suffix: %w", err)
	}
	return hex.EncodeToString(b[:]), nil
}

// publicObject is the public full-size object name: "m/{id}-{suffix}.{ext}", or the earlier "m/{id}.{ext}" when
// the document has no nameSuffix (old objects keep their names, founder B1).
func publicObject(id, suffix, ext string) string { return "m/" + id + suffixPart(suffix) + "." + ext }

// publicThumbObject is the thumbnail name: "m/{id}-{suffix}_t.{ext}" or "m/{id}_t.{ext}".
func publicThumbObject(id, suffix, ext string) string {
	return "m/" + id + suffixPart(suffix) + "_t." + ext
}

func suffixPart(suffix string) string {
	if suffix == "" {
		return ""
	}
	return "-" + suffix
}

func joinIDs(ids []string) string { return strings.Join(ids, ",") }

func splitIDs(s string) []string {
	if s == "" {
		return nil
	}
	return strings.Split(s, ",")
}

func idemKeyIssue(key string) error {
	if !idempotency.KeyFormatValid(key) {
		return apierr.Validation("idempotency_key", "idempotency_key must be 16-64 characters of [A-Za-z0-9_-]")
	}
	return nil
}

// capsFor returns the same byte limits for signing and for verification.
func capsFor(contentType string) (full, thumb int64) {
	if contentType == ContentTypeMP4 {
		return MaxVideoBytes, MaxThumbBytes
	}
	return MaxFullBytes, MaxThumbBytes
}

func (s *service) validateUploadItem(i int, p Purpose, it UploadItem) error {
	field := func(name string) string { return fmt.Sprintf("items[%d].%s", i, name) }
	maxFull, maxThumb := capsFor(it.ContentType)
	switch it.ContentType {
	case ContentTypeWebP, ContentTypeJPEG:
	case ContentTypeGIF, ContentTypeMP4:
		if p != PurposePost { // AVATAR refuses
			return apierr.Validation(field("content_type"), "animated media can only be used in a post")
		}
	default:
		return apierr.Validation(field("content_type"), "content_type must be image/webp, image/jpeg, image/gif or video/mp4")
	}
	if err := validateThumbType(field("thumb_content_type"), it); err != nil {
		return err
	}
	switch {
	case it.VideoLabels > 31 || (it.VideoLabels != 0 && it.ContentType != ContentTypeMP4):
		return apierr.Validation(field("video_labels"), "only defined video settings may be set on a video")
	case it.FullBytes <= 0 || it.FullBytes > maxFull:
		return apierr.Validation(field("full_size_bytes"), fmt.Sprintf("the image must be at most %s after compression", byteSize(maxFull)))
	case it.ThumbBytes <= 0 || it.ThumbBytes > maxThumb:
		return apierr.Validation(field("thumb_size_bytes"), fmt.Sprintf("the thumbnail must be at most %s", byteSize(maxThumb)))
	case it.Width <= 0 || it.Height <= 0:
		return apierr.Validation(field("width"), "width and height must be at least 1 pixel")
	case it.Width > s.maxEdge(p, it.ContentType) || it.Height > s.maxEdge(p, it.ContentType):
		return apierr.Validation(field("width"), s.maxEdgeMessage(p, it.ContentType))
	case isStill(it.ContentType) && IsAvatarPurpose(p) && it.Width != it.Height:
		return apierr.Validation(field("width"), s.maxEdgeMessage(p, it.ContentType))
	case len(it.PartMD5s) == 0 && it.FullCRC32C != "":
		return apierr.Validation(field("full_crc32c"), "full_crc32c is only for an upload in parts")
	case len(it.PartMD5s) == 0 && !md5b64Pattern.MatchString(it.FullMD5):
		return apierr.Validation(field("full_md5"), "full_md5 must be the base64 MD5 of the file")
	case !md5b64Pattern.MatchString(it.ThumbMD5):
		return apierr.Validation(field("thumb_md5"), "thumb_md5 must be the base64 MD5 of the file")
	}
	return validateParts(field, it)
}

// validateParts checks an upload in parts: a video only, exactly one MD5 per UploadPartBytes part of full_size_bytes,
// full_md5 empty (a composed object has none) and a full_crc32c to check the composed object against.
func validateParts(field func(string) string, it UploadItem) error {
	if len(it.PartMD5s) == 0 {
		return nil
	}
	switch {
	case it.ContentType != ContentTypeMP4:
		return apierr.Validation(field("full_part_md5s"), "only a video can be uploaded in parts")
	case len(it.PartMD5s) != PartCount(it.FullBytes):
		return apierr.Validation(field("full_part_md5s"), fmt.Sprintf("a file of %d bytes has %d parts of %s", it.FullBytes, PartCount(it.FullBytes), byteSize(UploadPartBytes)))
	case it.FullMD5 != "":
		return apierr.Validation(field("full_md5"), "full_md5 must be empty for an upload in parts")
	case !crc32cB64Pattern.MatchString(it.FullCRC32C):
		return apierr.Validation(field("full_crc32c"), "full_crc32c must be the base64 CRC32C of the file")
	}
	for _, m := range it.PartMD5s {
		if !md5b64Pattern.MatchString(m) {
			return apierr.Validation(field("full_part_md5s"), "each part needs the base64 MD5 of its bytes")
		}
	}
	return nil
}

// validateThumbType checks thumb_content_type: for a GIF it is required and must be a still (JPEG or
// WebP); for JPEG and WebP it must be empty or equal to content_type, so an older client is unchanged.
func validateThumbType(field string, it UploadItem) error {
	t := it.ThumbContentType
	if it.ContentType == ContentTypeGIF || it.ContentType == ContentTypeMP4 {
		if t != ContentTypeJPEG && t != ContentTypeWebP {
			return apierr.Validation(field, "the thumbnail must be image/jpeg or image/webp")
		}
		return nil
	}
	if t != "" && t != it.ContentType {
		return apierr.Validation(field, "thumb_content_type must be empty or equal to content_type")
	}
	return nil
}

// gifMaxEdge is GIF_MAX_EDGE, 1,280 when unset.
// maxEdge is the largest width or height CreateUpload accepts for one item of contentType (already validated) uploaded
// for p, never more than MaxDimension.
func (s *service) maxEdge(p Purpose, contentType string) int {
	switch {
	case contentType == ContentTypeMP4:
		return MaxVideoEdge
	case contentType == ContentTypeGIF:
		return min(s.gifMaxEdge(), MaxDimension)
	case IsAvatarPurpose(p):
		return MaxAvatarEdge
	}
	return MaxPostImageEdge
}

// maxEdgeMessage names the limit maxEdge applies, so a refusal tells the caller the cap that applies to this item
// rather than the 4096 px frame (media audit M-21).
func (s *service) maxEdgeMessage(p Purpose, contentType string) string {
	switch {
	case contentType == ContentTypeMP4:
		return fmt.Sprintf("videos can be up to %d pixels on each side", MaxVideoEdge)
	case contentType == ContentTypeGIF:
		return fmt.Sprintf("a GIF can be at most %d pixels on each side", s.maxEdge(p, contentType))
	case IsAvatarPurpose(p):
		return fmt.Sprintf("an avatar must be a square of at most %d pixels", MaxAvatarEdge)
	}
	return fmt.Sprintf("a photo can be at most %d pixels on each side", MaxPostImageEdge)
}

func (s *service) gifMaxEdge() int {
	if s.GifMaxEdge > 0 {
		return s.GifMaxEdge
	}
	return 1280
}

// byteSize renders a cap for a validation message (1 MiB, 256 KiB).
func byteSize(n int64) string {
	if n >= 1<<20 {
		return fmt.Sprintf("%d MiB", n>>20)
	}
	return fmt.Sprintf("%d KiB", n>>10)
}

// requestHash is the canonical body hash for IDEMPOTENCY_KEY_REUSED (fixed field order).
func requestHash(purpose Purpose, items []UploadItem) string {
	var sb strings.Builder
	fmt.Fprintf(&sb, "v1|purpose=%s", purpose)
	for _, it := range items {
		fmt.Fprintf(&sb, "|%s,%d,%d,%d,%d,%s,%s", it.ContentType, it.FullBytes, it.ThumbBytes, it.Width, it.Height, it.FullMD5, it.ThumbMD5)
		if t := storedThumbType(it); t != "" { // only when it differs, so a pre-W6 request hashes as before
			sb.WriteString(",tt=" + t)
		}
		if it.VideoLabels != 0 {
			fmt.Fprintf(&sb, ",vl=%d", it.VideoLabels)
		}
		if it.IsAIGenerated {
			sb.WriteString(",ai=1")
		}
		if len(it.PartMD5s) > 0 { // only for an upload in parts, so every other request hashes as before
			fmt.Fprintf(&sb, ",parts=%s,crc=%s", strings.Join(it.PartMD5s, ";"), it.FullCRC32C)
		}
	}
	return idempotency.HashRequest(sb.String())
}

// CreateUpload implements Service.
func (s *service) CreateUpload(ctx context.Context, uid string, in CreateUploadInput) (_ []UploadTarget, err error) {
	logger.SetRequestField(ctx, fieldOp, "create_upload")
	defer func() {
		if err != nil {
			noteRejected(ctx, err)
		}
	}()
	if err := idemKeyIssue(in.IdempotencyKey); err != nil {
		return nil, err
	}
	if in.Purpose == PurposeScheduled && hasMotionMedia(in.Items) {
		return nil, apierr.Validation("items", "only still photos can be scheduled")
	}
	if in.Purpose != PurposePost && in.Purpose != PurposeScheduled && !IsAvatarPurpose(in.Purpose) {
		return nil, apierr.Validation("purpose", "purpose must be POST, AVATAR, COMMUNITY_AVATAR or GROUP_AVATAR")
	}
	logger.SetRequestField(ctx, fieldPurpose, string(in.Purpose))
	n := len(in.Items)
	switch {
	case n == 0:
		return nil, apierr.Validation("items", "at least one image is required")
	case n > MaxUploadBatch:
		return nil, apierr.Validation("items", "at most 4 images per upload")
	case IsAvatarPurpose(in.Purpose) && n != 1:
		return nil, apierr.Validation("items", "an avatar is exactly one image")
	}
	if hasMotionMedia(in.Items) && n != 1 { // One GIF per upload, never mixed with other items
		return nil, apierr.Validation("items", "upload a GIF or video on its own")
	}
	for i, it := range in.Items {
		if err := s.validateUploadItem(i, in.Purpose, it); err != nil {
			return nil, err
		}
	}
	// Keep video bit 8 (VideoLabelAIGenerated) and IsAIGenerated in sync on write.
	for i := range in.Items {
		if in.Items[i].ContentType == ContentTypeMP4 {
			if in.Items[i].IsAIGenerated {
				in.Items[i].VideoLabels |= VideoLabelAIGenerated
			} else if (in.Items[i].VideoLabels & VideoLabelAIGenerated) != 0 {
				in.Items[i].IsAIGenerated = true
			}
		}
	}
	logger.SetRequestField(ctx, fieldContentType, in.Items[0].ContentType) // validated above: one of three constants
	logger.SetRequestField(ctx, fieldImages, n)

	now := s.Now().UTC()
	maxFull, maxThumb := capsFor(in.Items[0].ContentType)

	expire := now.Add(PendingTTL)
	docs := make([]Doc, n)
	for i, it := range in.Items {
		id := s.IDs.Generate()
		ext := extension(it.ContentType)
		suffix, err := s.NameSuffix()
		if err != nil {
			return nil, logger.RedactErr(err, uid)
		}
		docs[i] = Doc{
			ID: id, OwnerID: uid, Purpose: string(in.Purpose), Status: string(StatusPending),
			ContentType: it.ContentType, ThumbContentType: storedThumbType(it), Bytes: it.FullBytes, ThumbBytes: it.ThumbBytes, Width: it.Width, Height: it.Height,
			VideoLabels: it.VideoLabels, IsAIGenerated: it.IsAIGenerated,
			FullMD5: it.FullMD5, ThumbMD5: it.ThumbMD5, PartMD5s: it.PartMD5s, FullCRC32C: it.FullCRC32C,
			UploadPath: uploadObject(uid, id, ext), ThumbUploadPath: uploadThumbObject(uid, id, extension(thumbTypeOf(it))),
			NameSuffix: suffix,
			CreatedAt:  now, ExpireAt: &expire,
		}
	}
	res, err := s.Repo.CreateUploads(ctx, CreateUploadsParams{
		UID: uid, IdemKey: idempotency.Key(uid, createRPC, in.IdempotencyKey),
		RequestHash: requestHash(in.Purpose, in.Items), Docs: docs,
	})
	if err != nil {
		if errors.Is(err, ErrKeyReused) {
			return nil, apierr.New(connect.CodeInvalidArgument, commonv1.ErrorReason_ERROR_REASON_IDEMPOTENCY_KEY_REUSED,
				"this idempotency_key was already used for a different request")
		}
		var ae *apierr.Error
		if errors.As(err, &ae) {
			return nil, err
		}
		return nil, logger.RedactErr(fmt.Errorf("media: create upload: %w", err), uid)
	}
	ids := make([]string, n)
	for i := range docs {
		ids[i] = docs[i].ID
	}
	outcome := "created"
	if res.ReplayIDs != nil {
		if len(res.ReplayIDs) != n {
			return nil, logger.RedactErr(fmt.Errorf("media: replay holds %d ids for %d items", len(res.ReplayIDs), n), uid)
		}
		ids = res.ReplayIDs
		outcome = "replay"
	}
	logger.SetRequestField(ctx, fieldOutcome, outcome)

	targets := make([]UploadTarget, n)
	for i, it := range in.Items {
		ext := extension(it.ContentType)
		var full SignedPut
		var parts []SignedPut
		if len(it.PartMD5s) == 0 {
			full, err = s.sign(ctx, uploadObject(uid, ids[i], ext), it.ContentType, it.FullMD5, maxFull, now)
			if err != nil {
				return nil, logger.RedactErr(fmt.Errorf("media: sign full: %w", err), uid)
			}
		}
		// A replay signs the parts afresh too, so a client resumes a long upload by replaying the key for new URLs.
		for p, md5 := range it.PartMD5s {
			part, err := s.sign(ctx, partObject(uploadObject(uid, ids[i], ext), p), it.ContentType, md5, UploadPartBytes, now)
			if err != nil {
				return nil, logger.RedactErr(fmt.Errorf("media: sign part: %w", err), uid)
			}
			parts = append(parts, part)
		}
		thumb, err := s.sign(ctx, uploadThumbObject(uid, ids[i], extension(thumbTypeOf(it))), thumbTypeOf(it), it.ThumbMD5, maxThumb, now)
		if err != nil {
			return nil, logger.RedactErr(fmt.Errorf("media: sign thumb: %w", err), uid)
		}
		targets[i] = UploadTarget{MediaID: ids[i], Full: full, Parts: parts, Thumb: thumb}
	}
	return targets, nil
}

func (s *service) sign(ctx context.Context, object, contentType, md5b64 string, max int64, now time.Time) (SignedPut, error) {
	u, h, err := s.Signer.SignPut(ctx, object, contentType, md5b64, max, UploadURLTTL, now)
	if err != nil {
		return SignedPut{}, err
	}
	return SignedPut{URL: u, Headers: h, ExpiresAt: now.Add(UploadURLTTL)}, nil
}

func (s *service) refOf(d *Doc) *Ref {
	return &Ref{
		ID: d.ID, URL: s.PublicBaseURL + "/" + d.PublicPath, ThumbURL: s.PublicBaseURL + "/" + d.ThumbPath,
		Width: d.Width, Height: d.Height, Blurhash: d.Blurhash, ContentType: d.ContentType,
		VideoLabels:   d.VideoLabels,
		IsAIGenerated: d.IsAIGenerated || (d.VideoLabels&VideoLabelAIGenerated) != 0,
	}
}

func (s *service) resultOf(d *Doc) Result {
	r := Result{MediaID: d.ID, Status: Status(d.Status), RejectionReason: d.RejectionReason}
	if d.Published() {
		r.Ref = s.refOf(d)
		// Includes retries and concurrent finalize calls. Only the published
		// post may supply a signed read URL for a scheduled image.
		if d.Purpose == string(PurposeScheduled) {
			r.Ref.URL, r.Ref.ThumbURL = "", ""
		}
	}
	return r
}

// notFound is the one answer for a media id that does not exist or is not the caller's.
func notFound() error {
	return apierr.New(connect.CodeNotFound, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "media not found")
}

// sniffImage returns the content type the first bytes of an image file claim, or "".
func sniffImage(head []byte) string {
	switch {
	case len(head) >= 12 && string(head[4:8]) == "ftyp":
		return ContentTypeMP4
	case len(head) >= 3 && head[0] == 0xFF && head[1] == 0xD8 && head[2] == 0xFF:
		return "image/jpeg"
	case len(head) >= 12 && string(head[0:4]) == "RIFF" && string(head[8:12]) == "WEBP":
		return "image/webp"
	case len(head) >= 6 && (string(head[0:6]) == "GIF87a" || string(head[0:6]) == "GIF89a"):
		return ContentTypeGIF
	}
	return ""
}

// isStill reports whether contentType is a still image (JPEG or WebP).
func isStill(contentType string) bool {
	return contentType == ContentTypeJPEG || contentType == ContentTypeWebP
}

// Motion media is reserved one item per upload.
func hasMotionMedia(items []UploadItem) bool {
	for _, it := range items {
		if it.ContentType == ContentTypeGIF || it.ContentType == ContentTypeMP4 {
			return true
		}
	}
	return false
}
