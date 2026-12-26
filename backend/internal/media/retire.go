// retire.go is the `profile_media_retired` job: when a profile's avatar, a community's avatar (purpose
// COMMUNITY_AVATAR, the message names the community and the fresh read is communities/{cid}) or a group chat's photo
// (GROUP_AVATAR, groups/{gid}) is replaced or removed, the old image's public objects (full and thumbnail) are scheduled for deletion after a grace of at least
// 24 h. It rides the shared `jobs` Pub/Sub topic like `post_delete` (no new topic, Scheduler job, collection or index):
// identity.Lifecycle routes messages of this kind to RetireHandler.
//
// Publish: after an UpdateProfile commit that changed or cleared an image, identity calls ProfileImageReplaced (through
// identity.MediaRetirer) with the old URLs it already read, so the request path adds no read.
//
// Handle (Retire): the message is never trusted on its own word, so the step re-reads. In order, cheapest refusal first:
//
//	validate the message (a legacy BANNER one too) dropped:invalid_message
//	PROFILE_MEDIA_RETIRE does not allow it       disabled
//	parse the media id from the object names     unparseable
//	users/{uid}, fresh: old image still current  still_current
//	media/{id}: missing or already retired       duplicate
//	            not this owner, purpose, or published   refused
//	customTime = changedAt on both objects (objects first), then
//	media/{id}.retiredAt + expireAt (document last, LastUpdateTime precondition)    retired
//
// A crash between the two last steps leaves tagged objects and an unretired document; the redelivery repeats the tag
// (same value, accepted by Cloud Storage) and writes the document, so it converges. A redelivery after completion finds
// retiredAt and does nothing: no write, no GCS call. The objects are deleted by the media bucket's lifecycle rule
// (delete when daysSinceCustomTime >= 1, infra/terraform/modules/media-buckets) 24-48 h after changedAt, and nothing
// else in the application ever sets customTime (TestCustomTimeIsSetOnlyByTheRetireStep). Until the document's own TTL
// (changedAt + RetiredDocTTL) removes it, it keeps the image inside the account eraser and the export.
package media

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"net/url"
	"regexp"
	"strings"
	"time"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/config"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ids"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// JobKindProfileMediaRetired is the JobMessage.Kind of this job.
const JobKindProfileMediaRetired = "profile_media_retired"

// RetiredDocTTL is how long a retired media document lives after retiredAt (its expireAt, the TTL field the PENDING
// path already uses). It is longer than the deletion lag of the lifecycle rule (24-48 h), so the objects are gone first.
const RetiredDocTTL = 72 * time.Hour

// groupIDPattern is a group chat's id (messaging's: 32 lower-case hex).
var groupIDPattern = regexp.MustCompile(`^[0-9a-f]{32}$`)

// maxImageURLLen bounds a URL in a message; a real one is about 100 characters.
const maxImageURLLen = 512

// RetireMessage is the payload of a profile_media_retired job. Purpose is the stored purpose name ("AVATAR"; a message
// for the removed "BANNER" still in flight is dropped as invalid). The
// URLs are the old users/{uid} values; the thumbnail may be empty. ChangedAt is the commit time of the profile change,
// the start of the grace.
type RetireMessage struct {
	Kind        string    `json:"kind"`
	UID         string    `json:"uid"`
	Purpose     string    `json:"purpose"`
	OldURL      string    `json:"oldUrl"`
	OldThumbURL string    `json:"oldThumbUrl,omitempty"`
	ChangedAt   time.Time `json:"changedAt"`
	// CommunityID is set for a COMMUNITY_AVATAR (and only then): the community whose avatar was replaced or removed. UID
	// is then the owner who changed it, not necessarily the uploader.
	CommunityID string `json:"communityId,omitempty"`
	// GroupID is set for a GROUP_AVATAR (and only then): the group whose photo was replaced or removed. UID is then the
	// member who uploaded it.
	GroupID string `json:"groupId,omitempty"`
}

// PublicTagger sets customTime on an object of the public bucket (1 Class A each; a missing object is success).
// *Buckets implements it. It is a seam of its own so that opsctl and the tests need no upload bucket.
type PublicTagger interface {
	SetPublicCustomTime(ctx context.Context, object string, t time.Time) error
}

// ProfileImages reports, from a fresh read that bypasses every cache, the image URLs users/{uid} holds right now: the
// avatar and its thumbnail, empty ones omitted. found is false when the document
// does not exist. *identity.FirestoreRepo implements it (a job never acts on a message's word alone).
type ProfileImages interface {
	ProfileImageURLs(ctx context.Context, uid string) (urls []string, found bool, err error)
}

// CommunityImages reports, from a fresh read that bypasses every cache, the avatar URLs communities/{cid} holds right
// now (empty ones omitted). found is false when the document does not exist. *communities.FirestoreRepo implements it.
type CommunityImages interface {
	CommunityImageURLs(ctx context.Context, communityID string) (urls []string, found bool, err error)
}

// GroupImages is CommunityImages for the photo groups/{gid} holds. *messaging.FirestoreRepo implements it.
type GroupImages interface {
	GroupImageURLs(ctx context.Context, groupID string) (urls []string, found bool, err error)
}

// RetireDeps is what the retire step needs on top of the post_delete job's. Mode is PROFILE_MEDIA_RETIRE; its zero value
// is off, so a Jobs built without the step deletes nothing. Now nil means time.Now. Communities and Groups may be nil:
// their messages then fail (nacked) until they are wired.
type RetireDeps struct {
	Mode        config.ProfileMediaRetire
	Users       ProfileImages
	Communities CommunityImages
	Groups      GroupImages
	Tagger      PublicTagger
	Now         func() time.Time
}

// WithProfileRetire enables the profile_media_retired step on j and returns it.
func (j *Jobs) WithProfileRetire(d RetireDeps) *Jobs {
	if d.Now == nil {
		d.Now = time.Now
	}
	j.retire = d
	return j
}

// WithCommunityImages wires the fresh community read of the COMMUNITY_AVATAR retire step (apiserver, once the
// communities repo exists; it is built after media). Call it at startup, before the job serves.
func (j *Jobs) WithCommunityImages(c CommunityImages) *Jobs {
	j.retire.Communities = c
	return j
}

// WithGroupImages is WithCommunityImages for the GROUP_AVATAR retire step.
func (j *Jobs) WithGroupImages(g GroupImages) *Jobs {
	j.retire.Groups = g
	return j
}

// ProfileImageReplaced publishes the retire job for an avatar that was replaced or removed. It is called after
// the profile change committed, with the old URLs identity already read, so it reads nothing. PROFILE_MEDIA_RETIRE is checked first,
// in memory: a switch that does not allow the purpose publishes nothing and returns nil. An error means the image falls
// back to the account eraser (it is deleted with the account), so the caller logs it at ERROR.
func (j *Jobs) ProfileImageReplaced(ctx context.Context, uid string, purpose Purpose, oldURL, oldThumbURL string, changedAt time.Time) error {
	if !j.retire.Mode.Allows(string(purpose)) {
		return nil
	}
	if j.pub == nil {
		return errors.New("media: no job publisher configured")
	}
	data, err := json.Marshal(RetireMessage{
		Kind: JobKindProfileMediaRetired, UID: uid, Purpose: string(purpose),
		OldURL: oldURL, OldThumbURL: oldThumbURL, ChangedAt: changedAt.UTC(),
	})
	if err != nil {
		return fmt.Errorf("media: encode profile_media_retired job: %w", err)
	}
	return j.pub.Publish(ctx, data)
}

// RetireHandler is the identity.JobHandler of the profile_media_retired kind (Jobs.Handle is post_delete's).
type RetireHandler struct{ j *Jobs }

// RetireHandler returns the handler apiserver registers with identity.Lifecycle.RegisterJobHandler.
func (j *Jobs) RetireHandler() *RetireHandler { return &RetireHandler{j: j} }

// Handle decodes one delivery and runs Retire. A malformed message is acknowledged and dropped, because no retry can fix it:
// it never reaches the DLQ, and the dropped:* outcome on the delivery log line is its only trace. A Firestore or GCS error
// nacks so Pub/Sub redelivers.
func (h *RetireHandler) Handle(ctx context.Context, data []byte) (string, error) {
	var m RetireMessage
	if err := json.Unmarshal(data, &m); err != nil {
		return "dropped:malformed_message", nil
	}
	if m.Kind != JobKindProfileMediaRetired {
		return "dropped:invalid_message", nil
	}
	return h.j.Retire(ctx, m)
}

// Retire is the step itself, shared by the Pub/Sub handler and `opsctl clear-profile-fields` (called in process, no
// Pub/Sub). It returns the outcome named in the file comment. It reads users/{uid} fresh and media/{id} as far as the outcome
// needs, and writes only for "retired" (retiredAt and expireAt, one field-level Update with a LastUpdateTime
// precondition); it sets customTime on both objects for "retired", none otherwise. A redelivery after completion is
// "duplicate": no write, no GCS call. A changedAt in
// the future is clamped to now, because Cloud Storage never lets customTime move back and a far-future value would
// outlive the document's TTL and escape the account eraser.
func (j *Jobs) Retire(ctx context.Context, m RetireMessage) (string, error) {
	community, group := m.Purpose == string(PurposeCommunityAvatar), m.Purpose == string(PurposeGroupAvatar)
	if !ids.ValidUID(m.UID) || !IsAvatarPurpose(Purpose(m.Purpose)) ||
		community != mediaIDPattern.MatchString(m.CommunityID) || (!community && m.CommunityID != "") ||
		group != groupIDPattern.MatchString(m.GroupID) || (!group && m.GroupID != "") ||
		m.OldURL == "" || len(m.OldURL) > maxImageURLLen || len(m.OldThumbURL) > maxImageURLLen || m.ChangedAt.IsZero() {
		return "dropped:invalid_message", nil
	}
	if !j.retire.Mode.Allows(m.Purpose) {
		return "disabled", nil
	}
	id, ok := parseRetiredImage(m.OldURL, m.OldThumbURL)
	if !ok {
		return "unparseable", nil // an object name media does not own: left to the account eraser
	}
	if j.retire.Users == nil || j.retire.Tagger == nil || (community && j.retire.Communities == nil) || (group && j.retire.Groups == nil) {
		return "", errors.New("media: profile_media_retired: the step is not wired")
	}
	// Microseconds: Firestore timestamps carry no finer precision, and the same value goes on the objects and the document.
	changedAt := m.ChangedAt.UTC().Truncate(time.Microsecond)
	if now := j.retire.Now().UTC().Truncate(time.Microsecond); changedAt.After(now) {
		changedAt = now
	}

	var urls []string
	var err error
	switch {
	case community:
		urls, _, err = j.retire.Communities.CommunityImageURLs(ctx, m.CommunityID)
	case group:
		urls, _, err = j.retire.Groups.GroupImageURLs(ctx, m.GroupID)
	default:
		urls, _, err = j.retire.Users.ProfileImageURLs(ctx, m.UID)
	}
	if err != nil {
		return "", logger.RedactErr(fmt.Errorf("media: profile_media_retired: read holder: %w", err), m.UID)
	}
	for _, u := range urls {
		if cur, ok := ParseImageURL(u); ok && cur.ID == id {
			return "still_current", nil // a message never retires an image its profile, community or group shows
		}
	}

	docs, err := j.repo.GetMany(ctx, []string{id})
	if err != nil {
		return "", logger.RedactErr(fmt.Errorf("media: profile_media_retired: load: %w", err), m.UID)
	}
	d, ok := docs[id]
	switch {
	case !ok || d.RetiredAt != nil:
		return "duplicate", nil // already retired, or gone with its account
	case d.Purpose != m.Purpose || !d.Published(),
		!community && !group && d.OwnerID != m.UID,
		community && d.CommunityID != m.CommunityID,
		group && d.GroupID != m.GroupID:
		return "refused", nil // not this user's (or this community's or group's) image of this purpose: never touched on a message's word
	}

	// Objects first, from the document's own names (never from the message's URLs), document last.
	for _, name := range publicNames(d) {
		if err := j.retire.Tagger.SetPublicCustomTime(ctx, name, changedAt); err != nil {
			return "", logger.RedactErr(fmt.Errorf("media: profile_media_retired: tag objects: %w", err), m.UID)
		}
	}
	if err := j.repo.Retire(ctx, id, d.UpdateTime, changedAt, changedAt.Add(RetiredDocTTL)); err != nil {
		// ErrConflict: the document moved since it was read (a concurrent delivery, or the eraser). Nack; the
		// redelivery decides from a fresh read.
		return "", logger.RedactErr(fmt.Errorf("media: profile_media_retired: mark retired: %w", err), m.UID)
	}
	return "retired", nil
}

// ImageObject is a public profile-image object name taken apart.
type ImageObject struct {
	// Name is the object name, "m/{id}.{ext}", "m/{id}_t.{ext}" or, for uploads from then on, "m/{id}-{suffix}.{ext}" / "m/{id}-{suffix}_t.{ext}".
	Name string
	// ID is the media id (19 digits).
	ID string
	// Suffix is the 32-hex-character random part of a name, "" for an older name.
	Suffix string
	// Ext is "jpg" or "webp" (profile images only; extension() also returns "gif" for post media, which this parser never sees).
	Ext string
	// Thumb is true for the "_t" thumbnail object.
	Thumb bool
}

var imageObjectPattern = regexp.MustCompile(`^m/([0-9]{19})(?:-([0-9a-f]{32}))?(_t)?\.(jpg|webp)$`)

// ParseObjectName parses an object name of the public bucket. It is the one place that knows the names media writes
// (publicObject and publicThumbObject); any other name is not an image this module owns.
func ParseObjectName(name string) (ImageObject, bool) {
	m := imageObjectPattern.FindStringSubmatch(name)
	if m == nil {
		return ImageObject{}, false
	}
	return ImageObject{Name: name, ID: m[1], Suffix: m[2], Ext: m[4], Thumb: m[3] != ""}, true
}

// ObjectNameFromURL returns the public-bucket object name ("m/<tail>") a profile image URL points at, or "" when the URL
// has no such tail. The public base URL in front of it is deployment config that media's callers (the job in another
// revision, opsctl) may not share, so it keys on the last "/m/" path segment. The name is not validated here: use
// ParseObjectName or ParseImageURL for that.
func ObjectNameFromURL(raw string) string {
	u, err := url.Parse(raw)
	if err != nil {
		return ""
	}
	i := strings.LastIndex(u.Path, "/m/")
	if i < 0 {
		return ""
	}
	name := u.Path[i+1:]
	if len(name) <= len("m/") || strings.Contains(name[len("m/"):], "/") {
		return ""
	}
	return name
}

// ParseImageURL is ParseObjectName(ObjectNameFromURL(raw)).
func ParseImageURL(raw string) (ImageObject, bool) {
	return ParseObjectName(ObjectNameFromURL(raw))
}

// parseRetiredImage returns the media id behind a message's URLs: the full URL must name a full object, and a thumbnail
// URL, when present, a thumbnail object of the same id and extension. Anything else is unparseable.
func parseRetiredImage(oldURL, oldThumbURL string) (string, bool) {
	full, ok := ParseImageURL(oldURL)
	if !ok || full.Thumb {
		return "", false
	}
	if oldThumbURL != "" {
		th, ok := ParseImageURL(oldThumbURL)
		if !ok || !th.Thumb || th.ID != full.ID || th.Suffix != full.Suffix || th.Ext != full.Ext {
			return "", false
		}
	}
	return full.ID, true
}
