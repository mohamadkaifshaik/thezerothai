// prefs.go is F6, notification settings: per type group, push on or off. The preferences live in one document,
// users/{uid}/settings/notifications, read by the fan-out before the FCM send (cached 60 s per instance) and by the
// Get/UpdateNotificationPrefs RPCs. In-app rows are never affected: a muted group still writes its row and moves the
// badge, only the push is skipped. The whole feature is behind FEATURE_NOTIFICATION_PREFS.
package notifications

import (
	"context"
	"errors"
	"fmt"
	"regexp"
	"strconv"
	"time"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/cache"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/idempotency"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// PrefsFlagName is the wire name of FEATURE_NOTIFICATION_PREFS.
const PrefsFlagName = "notification_prefs"

// EthicalEngagementFlagName is the wire name of FEATURE_ETHICAL_ENGAGEMENT (Phase 5).
const EthicalEngagementFlagName = "ethical_engagement"

// DigestMode is the opt-in calm digest cadence stored on users/{uid}/settings/notifications.
// Empty string and DigestOff both mean disabled (opt-in only).
type DigestMode string

const (
	DigestOff    DigestMode = ""
	DigestDaily  DigestMode = "daily"
	DigestWeekly DigestMode = "weekly"
)

const (
	// PrefsCacheTTL is how long the fan-out keeps a recipient's preferences. A change made on another instance takes up
	// to this long to reach a fan-out running elsewhere (the saving instance is evicted at once).
	PrefsCacheTTL = 60 * time.Second
	// PrefsCacheEntries bounds the per-instance cache.
	PrefsCacheEntries = 10000
)

// Group is a notification type group, the unit a user switches push on or off for. The strings are what is stored in the
// settings document's pushOff array, so a group added later defaults to on for every existing document.
type Group string

const (
	GroupPlans           Group = "plans"
	GroupMentionsReplies Group = "mentions_replies"
	GroupLikesReposts    Group = "likes_reposts"
	GroupFollowers       Group = "followers"
	GroupMessages        Group = "messages"
	GroupCommunities     Group = "communities"
)

// Groups lists every group in a stable order.
var Groups = []Group{GroupPlans, GroupMentionsReplies, GroupLikesReposts, GroupFollowers, GroupMessages, GroupCommunities}

// GroupOf maps a notification type to its group ("" for a type no preference governs).
func GroupOf(t Type) Group {
	switch t {
	case TypeBeaconRequest, TypeBeaconAccepted, TypeBeaconCancelled, TypeBeaconUpdated:
		return GroupPlans
	case TypeMention, TypeReply, TypeQuote:
		return GroupMentionsReplies
	case TypeLike, TypeRepost:
		return GroupLikesReposts
	case TypeFollow, TypeFollowRequest, TypeFollowAccepted:
		return GroupFollowers
	case TypeMessage, TypeGroupMessage:
		return GroupMessages
	case TypeCommunityJoinRequest, TypeCommunityJoinApproved, TypeCommunityPostApproved, TypeCommunityPostDeclined:
		// Community activity (join requests a moderator handles, approvals). A change to your own standing (banned,
		// unbanned, removed, moderator added or removed, made owner) stays ungrouped: always worth knowing.
		return GroupCommunities
	case TypeMessageSync, TypeMessageRead, TypeGroupSync:
		// Silent MLS sync & read-receipt nudges are protocol infrastructure,
		// not audible user alerts: never suppress them when message alerts are muted.
		return ""
	}
	return ""
}

// Prefs is the push preference of each group (true = push on), the daily quiet hours and a pause. DefaultPrefs (all on,
// no quiet hours, no pause) is today's behaviour and what a user who never saved anything has. Comparable with ==:
// PausedUntil is always stored and compared in UTC with no monotonic reading.
type Prefs struct {
	Plans, MentionsReplies, LikesReposts, Followers, Messages, Communities bool
	Quiet                                                                  QuietHours
	// PausedUntil holds every visible push until this time (zero = not paused).
	PausedUntil time.Time
	// Digest is the opt-in calm digest cadence (Phase 5, FEATURE_ETHICAL_ENGAGEMENT). Empty = off.
	Digest DigestMode
}

// QuietHours is a daily window with no visible push: [StartMinute, EndMinute) after local midnight in Zone, crossing
// midnight when EndMinute < StartMinute.
type QuietHours struct {
	Enabled                bool
	StartMinute, EndMinute int
	Zone                   string
}

// Limits of the quiet hours and the pause (P1-9).
const (
	minutesPerDay = 24 * 60
	// MaxPause is how far ahead a pause may end.
	MaxPause = 30 * 24 * time.Hour
)

// DefaultPrefs has every group on, no quiet hours and no pause.
func DefaultPrefs() Prefs {
	return Prefs{Plans: true, MentionsReplies: true, LikesReposts: true, Followers: true, Messages: true, Communities: true}
}

// Validate reports the first invalid field ("" when valid), as the field name the API reports.
func (q QuietHours) Validate() (field string, ok bool) {
	if !q.Enabled {
		return "", true
	}
	if q.StartMinute < 0 || q.StartMinute >= minutesPerDay || q.EndMinute < 0 || q.EndMinute >= minutesPerDay || q.StartMinute == q.EndMinute {
		return "quiet_hours", false
	}
	if _, ok := quietZone(q.Zone); !ok {
		return "quiet_hours", false
	}
	return "", true
}

// fixedOffsetZone is the other zone form a client may send: a fixed UTC offset ("UTC+05:30", "UTC-03:00") when it
// cannot name an IANA zone (the app reads only the device's current offset). It does not follow daylight saving.
var fixedOffsetZone = regexp.MustCompile(`^UTC([+-])(0\d|1[0-4]):([0-5]\d)$`)

// quietZone loads q.Zone: an IANA name ("Asia/Kolkata") or a fixed offset (fixedOffsetZone, at most ±14:00).
func quietZone(zone string) (*time.Location, bool) {
	if zone == "" {
		return nil, false
	}
	if m := fixedOffsetZone.FindStringSubmatch(zone); m != nil {
		h, _ := strconv.Atoi(m[2])
		mm, _ := strconv.Atoi(m[3])
		off := h*3600 + mm*60
		if off > 14*3600 {
			return nil, false
		}
		if m[1] == "-" {
			off = -off
		}
		return time.FixedZone(zone, off), true
	}
	loc, err := time.LoadLocation(zone)
	if err != nil || zone == "Local" {
		return nil, false
	}
	return loc, true
}

// Active reports whether now falls inside the quiet hours. A zone that no longer loads is treated as not quiet (the
// push goes out: a settings problem must never drop pushes silently).
func (q QuietHours) Active(now time.Time) bool {
	if !q.Enabled || q.StartMinute == q.EndMinute {
		return false
	}
	loc, ok := quietZone(q.Zone)
	if !ok {
		return false
	}
	local := now.In(loc)
	m := local.Hour()*60 + local.Minute()
	if q.StartMinute < q.EndMinute {
		return m >= q.StartMinute && m < q.EndMinute
	}
	return m >= q.StartMinute || m < q.EndMinute
}

// Held reports whether a visible push is held at now by the pause or the quiet hours.
func (p Prefs) Held(now time.Time) bool {
	return (!p.PausedUntil.IsZero() && now.Before(p.PausedUntil)) || p.Quiet.Active(now)
}

// On reports whether push is on for g. An unknown group is on.
func (p Prefs) On(g Group) bool {
	switch g {
	case GroupPlans:
		return p.Plans
	case GroupMentionsReplies:
		return p.MentionsReplies
	case GroupLikesReposts:
		return p.LikesReposts
	case GroupFollowers:
		return p.Followers
	case GroupMessages:
		return p.Messages
	case GroupCommunities:
		return p.Communities
	}
	return true
}

// PushAllowed reports whether a push of type t may be sent under p at now: its group is on, and, for a visible push,
// neither the pause nor the quiet hours hold it. A silent messaging nudge is never held (it shows nothing, and holding it
// would stall MLS sync).
func (p Prefs) PushAllowed(t Type, now time.Time) bool {
	if t.silentPush() {
		return true
	}
	return p.On(GroupOf(t)) && !p.Held(now)
}

// Off returns the groups that are switched off, in Groups order (the stored form).
func (p Prefs) Off() []string {
	var off []string
	for _, g := range Groups {
		if !p.On(g) {
			off = append(off, string(g))
		}
	}
	return off
}

// PrefsFromOff rebuilds Prefs from the stored pushOff array; names it does not know are ignored.
func PrefsFromOff(off []string) Prefs {
	p := DefaultPrefs()
	for _, name := range off {
		switch Group(name) {
		case GroupPlans:
			p.Plans = false
		case GroupMentionsReplies:
			p.MentionsReplies = false
		case GroupLikesReposts:
			p.LikesReposts = false
		case GroupFollowers:
			p.Followers = false
		case GroupMessages:
			p.Messages = false
		case GroupCommunities:
			p.Communities = false
		}
	}
	return p
}

// PrefsRepo is the storage seam of users/{uid}/settings/notifications. FirestoreRepo implements it.
type PrefsRepo interface {
	// GetPrefs reads the document; a missing document is DefaultPrefs, not an error.
	GetPrefs(ctx context.Context, uid string) (Prefs, error)
	// SetPrefs replaces the document. It reads first and writes nothing when the stored value already equals p
	// (changed=false), so a replay of the same update costs one read.
	SetPrefs(ctx context.Context, uid string, p Prefs, now time.Time) (changed bool, err error)
}

// PrefsReader is what the fan-out needs: the recipient's preferences, cached.
type PrefsReader interface {
	PrefsFor(ctx context.Context, uid string) (Prefs, error)
}

// PrefsService is the service behind GetNotificationPrefs and UpdateNotificationPrefs.
type PrefsService interface {
	// GetPrefs reads the caller's preferences from storage (a settings screen read, not the cache).
	GetPrefs(ctx context.Context, uid string) (Prefs, error)
	// UpdatePrefs replaces the caller's preferences and returns them; the fields u leaves unset keep their stored value.
	// idempotencyKey is format-checked only: the operation is a replace, so a repeat finds the state the first call left.
	UpdatePrefs(ctx context.Context, uid, idempotencyKey string, u PrefsUpdate) (Prefs, error)
}

// PrefsUpdate is one UpdateNotificationPrefs: the five original groups are always sent (a full replace); the fields added
// later are applied only when set, so an older client that does not know them never clears them.
type PrefsUpdate struct {
	Prefs
	HasCommunities, HasQuiet, HasPause, HasDigest bool
}

// merge applies u over cur at now: a pause at or before now clears it.
func (u PrefsUpdate) merge(cur Prefs, now time.Time) Prefs {
	p := u.Prefs
	if !u.HasCommunities {
		p.Communities = cur.Communities
	}
	if !u.HasQuiet {
		p.Quiet = cur.Quiet
	}
	if !u.HasPause {
		p.PausedUntil = cur.PausedUntil
	}
	if !u.HasDigest {
		p.Digest = cur.Digest
	}
	if !p.PausedUntil.IsZero() && !p.PausedUntil.After(now) {
		p.PausedUntil = time.Time{}
	}
	if !p.Quiet.Enabled {
		p.Quiet = QuietHours{}
	}
	return p
}

// PrefsStore combines storage, the 60 s instance cache the fan-out reads through, and the RPC rules.
type PrefsStore struct {
	repo  PrefsRepo
	dir   Directory
	cache *cache.LRU[string, Prefs]
	now   func() time.Time
}

var (
	_ PrefsReader  = (*PrefsStore)(nil)
	_ PrefsService = (*PrefsStore)(nil)
)

// NewPrefsStore builds the store. dir (optional) lets UpdatePrefs refuse a caller who has no profile instead of creating
// a settings document under a user that does not exist.
func NewPrefsStore(repo PrefsRepo, dir Directory) *PrefsStore {
	return &PrefsStore{repo: repo, dir: dir, cache: cache.New[string, Prefs](PrefsCacheEntries, PrefsCacheTTL), now: time.Now}
}

// PrefsFor implements PrefsReader: cached for PrefsCacheTTL, one Firestore read on a miss.
func (s *PrefsStore) PrefsFor(ctx context.Context, uid string) (Prefs, error) {
	if p, ok := s.cache.Get(uid); ok {
		return p, nil
	}
	p, err := s.repo.GetPrefs(ctx, uid)
	if err != nil {
		return Prefs{}, fmt.Errorf("notifications: prefs for %s: %w", logger.HashUID(uid), err)
	}
	s.cache.Set(uid, p)
	return p, nil
}

// GetPrefs implements PrefsService.
func (s *PrefsStore) GetPrefs(ctx context.Context, uid string) (Prefs, error) {
	p, err := s.repo.GetPrefs(ctx, uid)
	if err != nil {
		return Prefs{}, logger.RedactErr(fmt.Errorf("notifications: get prefs: %w", err), uid)
	}
	s.cache.Set(uid, p)
	return p, nil
}

// UpdatePrefs implements PrefsService.
func (s *PrefsStore) UpdatePrefs(ctx context.Context, uid, idempotencyKey string, u PrefsUpdate) (Prefs, error) {
	if !idempotency.KeyFormatValid(idempotencyKey) {
		return Prefs{}, apierr.Validation("idempotency_key", "idempotency_key must be 16-64 characters of [A-Za-z0-9_-]")
	}
	now := s.now().UTC()
	if u.HasQuiet {
		if field, ok := u.Quiet.Validate(); !ok {
			return Prefs{}, apierr.Validation(field, "quiet_hours needs minutes 0-1439, start != end and a known IANA time_zone")
		}
	}
	if u.HasPause && u.PausedUntil.After(now.Add(MaxPause)) {
		return Prefs{}, apierr.Validation("paused_until", "paused_until must be at most 30 days ahead")
	}
	if s.dir != nil {
		profiles, err := s.dir.GetProfiles(ctx, []string{uid})
		if err != nil {
			return Prefs{}, logger.RedactErr(fmt.Errorf("notifications: update prefs profile: %w", err), uid)
		}
		if _, ok := profiles[uid]; !ok {
			return Prefs{}, apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_PROFILE_REQUIRED, "profile required")
		}
	}
	cur := DefaultPrefs()
	if !u.HasCommunities || !u.HasQuiet || !u.HasPause || !u.HasDigest {
		// One read for the fields this update leaves as they are (an older client sends none of them).
		got, err := s.repo.GetPrefs(ctx, uid)
		if err != nil {
			return Prefs{}, logger.RedactErr(fmt.Errorf("notifications: update prefs read: %w", err), uid)
		}
		cur = got
	}
	p := u.merge(cur, now)
	p.PausedUntil = utcMicros(p.PausedUntil)
	if _, err := s.repo.SetPrefs(ctx, uid, p, now.Truncate(time.Microsecond)); err != nil {
		if errors.Is(err, identity.ErrNotFound) {
			return Prefs{}, apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_PROFILE_REQUIRED, "profile required")
		}
		return Prefs{}, logger.RedactErr(fmt.Errorf("notifications: update prefs: %w", err), uid)
	}
	s.cache.Set(uid, p) // this instance's fan-out sees the change at once; others within PrefsCacheTTL
	return p, nil
}

// utcMicros is t in UTC at Firestore's microsecond precision, with no monotonic reading, so a stored and a fresh value
// compare equal with ==. The zero time stays zero.
func utcMicros(t time.Time) time.Time {
	if t.IsZero() {
		return t
	}
	return time.UnixMicro(t.UnixMicro()).UTC()
}
