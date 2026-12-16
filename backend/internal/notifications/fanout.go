package notifications

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"log/slog"
	"net/http"
	"strconv"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/graph"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ids"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/pubsubpush"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ratelimit"
)

// eventVersion is the wire version of the Pub/Sub message. Unknown versions are acknowledged and dropped.
const eventVersion = 1

// handlerBudget bounds one push delivery (Cloud Run request deadline is far above; Pub/Sub ack deadline is 10 s+).
const handlerBudget = 8 * time.Second

// fanoutRPC is the rpc label of the delivery log line (the handler is not a Connect procedure).
const fanoutRPC = "internal.NotificationsFanout"

// wireEvent is the Pub/Sub message body (< 400 bytes with 10 recipients).
type wireEvent struct {
	V            int      `json:"v"`
	Type         Type     `json:"type"`
	ActorID      string   `json:"actorId"`
	RecipientIDs []string `json:"recipientIds"`
	PostID       string   `json:"postId,omitempty"`
	// ConversationID is additive: an older revision ignores the field and drops the unknown type.
	ConversationID string `json:"conversationId,omitempty"`
	// MessageID is additive in the same way (TypeMessage only).
	MessageID string `json:"messageId,omitempty"`
	// BeaconID is additive in the same way (the beacon types).
	BeaconID string `json:"beaconId,omitempty"`
	// CommunityID is additive in the same way (the community types).
	CommunityID string `json:"communityId,omitempty"`
	AtMillis    int64  `json:"at"`
}

func encodeEvent(e Event) ([]byte, error) {
	return json.Marshal(wireEvent{V: eventVersion, Type: e.Type, ActorID: e.ActorID, RecipientIDs: e.RecipientIDs, PostID: e.PostID, ConversationID: e.ConversationID, MessageID: e.MessageID, BeaconID: e.BeaconID, CommunityID: e.CommunityID, AtMillis: e.At.UnixMilli()})
}

// validateEvent reports why e can never become deliverable ("" when it is valid).
func validateEvent(e Event) string {
	switch {
	case !e.Type.Valid():
		return "unknown_type"
	case !ids.ValidUID(e.ActorID):
		return "invalid_actor"
	case len(e.RecipientIDs) == 0 || len(e.RecipientIDs) > MaxRecipientsPerEvent:
		return "invalid_recipients"
	case e.Type.needsPost() && !ids.ValidPostID(e.PostID):
		return "invalid_post"
	case e.Type.pushOnly() && !validConversationID(e.ConversationID):
		return "invalid_conversation"
	case e.Type.needsBeacon() && !ids.ValidBeaconID(e.BeaconID):
		return "invalid_beacon"
	case e.Type.needsCommunity() && !ids.ValidPostID(e.CommunityID):
		return "invalid_community"
	}
	for _, r := range e.RecipientIDs {
		if !ids.ValidUID(r) {
			return "invalid_recipient"
		}
	}
	return ""
}

// pushMessageID is the message id a push may carry: a TypeMessage event's 32-hex id, else "".
func (e Event) pushMessageID() string {
	if e.Type != TypeMessage || !validConversationID(e.MessageID) {
		return ""
	}
	return e.MessageID
}

// validConversationID reports whether s is a messaging conversation id: 32 lower-case hex characters.
func validConversationID(s string) bool {
	if len(s) != 32 {
		return false
	}
	for i := 0; i < len(s); i++ {
		if c := s[i]; (c < '0' || c > '9') && (c < 'a' || c > 'f') {
			return false
		}
	}
	return true
}

// actorFromProfile is the denormalized actor snapshot stored on a row: the thumbnail avatar when there is one.
func actorFromProfile(p identity.Profile) Actor {
	a := Actor{UserID: p.UserID, Handle: p.Handle, DisplayName: p.DisplayName, AvatarURL: p.AvatarThumbURL, Verified: p.Verified}
	if a.AvatarURL == "" {
		a.AvatarURL = p.AvatarURL
	}
	return a
}

// subject is the id the row id is keyed on: the post for post types, the beacon for beacon types, the community for
// community types.
func (e Event) subject() string {
	if e.Type.needsBeacon() {
		return e.BeaconID
	}
	if e.Type.needsCommunity() {
		return e.CommunityID
	}
	return e.PostID
}

// notificationID is the deterministic row id: the natural key that makes redelivery a no-op. subject is the post id
// or, for the beacon types, the beacon id.
func notificationID(t Type, actorID, subject string, at time.Time) string {
	switch t {
	case TypeFollow:
		return "follow_" + actorID
	case TypeFollowRequest:
		return "follow_request_" + actorID // the requester; a withdraw and re-request within the TTL is AlreadyExists: no second row or push
	case TypeFollowAccepted:
		return "follow_accepted_" + actorID // the target that accepted
	case TypeMention, TypeReply, TypeQuote:
		return string(t) + "_" + subject
	case TypeRepost:
		return "repost_" + subject + "_" + actorID
	case TypeLike:
		return "like_" + subject + "_" + at.UTC().Format("2006010215")
	case TypeBeaconRequest:
		return "beacon_request_" + subject + "_" + actorID // one row per requester per beacon; a re-request inside the TTL is AlreadyExists
	case TypeBeaconAccepted, TypeBeaconCancelled:
		return string(t) + "_" + subject // one per beacon in the recipient's own subtree
	case TypeCommunityJoinRequest:
		return string(t) + "_" + subject + "_" + at.UTC().Format("2006010215") // one per community per hour
	case TypeBeaconUpdated, TypeCommunityBanned, TypeCommunityUnbanned, TypeCommunityModeratorAdded, TypeCommunityModeratorRemoved,
		TypeCommunityRemoved, TypeCommunityOwner, TypeCommunityJoinApproved, TypeCommunityPostApproved, TypeCommunityPostDeclined:
		// One per edit or role change: its commit time (the beacon's updatedAt, the community's role-change commit) is in
		// the id, so a redelivery of the same change is AlreadyExists while a later one (an unban, then a second ban) is a
		// new row.
		return string(t) + "_" + subject + "_" + strconv.FormatInt(at.UTC().UnixMilli(), 10)
	}
	return ""
}

// FanoutDeps are the handler's collaborators.
type FanoutDeps struct {
	Repo      Repo
	Directory Directory
	Social    Social
	Sender    PushSender
	Flags     FlagChecker
	Log       *slog.Logger
	ProjectID string
	// ReadOnly makes the handler acknowledge and drop every event (DEGRADED_MODE=readonly: no Firestore writes).
	ReadOnly bool
	// Audience decides whether a recipient may see the actor of a post-bearing event. Nil disables the
	// check (tests, and a build where the protected set is not wired).
	Audience AudienceChecker
	// PushLimit is the per-recipient inbound push token bucket for engagement social types (like/repost/follow;
	// NewPushLimiter builds the shipped one). Nil means unlimited. A throttled push still has its row written;
	// only the FCM send is skipped.
	PushLimit *ratelimit.Limiter
	// DirectPushLimit is the per-recipient inbound push token bucket for high-intent direct social types
	// (reply/mention/quote/follow_request/follow_accepted/beacon_*), separate from PushLimit so engagement bursts
	// cannot starve replies or mentions. When nil, falls back to PushLimit. Keyed uid|direct.
	DirectPushLimit *ratelimit.Limiter
	// MessagePushLimit is the push-only message type's own per-recipient bucket (MESSAGES_PUSHES_PER_RECIPIENT_PER_HOUR),
	// separate from PushLimit so a chatty thread cannot starve follow or reply pushes and vice versa.
	// Nil means unlimited. Keyed uid|message.
	MessagePushLimit *ratelimit.Limiter
	// MentionRowLimit caps the mention rows one actor can write into one recipient's inbox (NewMentionRowLimiter).
	// Push limits alone left the rows unbounded: each post that names someone is a new mention_{postId} row, so one
	// account could fill another's inbox. Keyed actor|recipient. Nil means unlimited.
	MentionRowLimit *ratelimit.Limiter
	// Prefs (F6) is the recipient's push preference lookup, cached 60 s (PrefsStore). It is consulted only for a
	// recipient with FEATURE_NOTIFICATION_PREFS on, before the push limiter, and only when a push would be sent. Nil
	// disables the check. A lookup error fails open (the push goes out): a settings blip must not drop pushes, and a
	// redelivery would not resend them anyway.
	Prefs PrefsReader
	// LikeFoldWindow coalesces the like folds of one collapsed row on this instance: the duplicate likes of a row that
	// arrive within the window fold in one transaction (DefaultLikeFoldWindow in deployed builds). 0 folds each like
	// in its own transaction.
	LikeFoldWindow time.Duration
	Now            func() time.Time
}

// pushLimiterIdleTTL keeps an idle recipient's bucket longer than its refill window so an eviction can never refill
// it early (ratelimit.NewLimiterWindow requires idleTTL >= window).
const pushLimiterIdleTTL = 2 * time.Hour

// NewPushLimiter builds the per-recipient push limiter: perHour pushes per recipient per hour (burst perHour),
// in memory per instance (the same accepted approximation as every in-memory limiter here). perHour <= 0 returns
// nil, which FanoutDeps treats as unlimited (config.Load rejects a non-positive value in deployed builds).
func NewPushLimiter(perHour int) *ratelimit.Limiter {
	if perHour <= 0 {
		return nil
	}
	return ratelimit.NewLimiterWindow(perHour, time.Hour, pushLimiterIdleTTL)
}

// MentionRowsPerActorPerRecipientPerDay is how many mention rows one actor can create in one recipient's inbox per
// day (per instance, the same approximation as the push limiters). Well above what a real conversation produces;
// beyond it the mention still lives in the post, it just raises no new row.
const MentionRowsPerActorPerRecipientPerDay = 10

// mentionRowWindow is the refill window of the mention row cap.
const mentionRowWindow = 24 * time.Hour

// NewMentionRowLimiter builds the per (actor, recipient) mention row cap: perDay rows per pair per day. perDay <= 0
// returns nil (unlimited).
func NewMentionRowLimiter(perDay int) *ratelimit.Limiter {
	if perDay <= 0 {
		return nil
	}
	return ratelimit.NewLimiterWindow(perDay, mentionRowWindow, mentionRowWindow+time.Hour)
}

// mentionRowKey is the key of an (actor, recipient) pair in the mention row bucket.
func mentionRowKey(actorID, recipient string) string { return actorID + "|" + recipient + "|mention" }

// messageLimitKey is the key of a recipient in the message bucket (uid|message).
func messageLimitKey(uid string) string { return uid + "|" + string(TypeMessage) }

// directLimitKey is the key of a recipient in the direct social bucket (uid|direct).
func directLimitKey(uid string) string { return uid + "|direct" }

// Fanout turns one event into rows and pushes. It is both the Pub/Sub push handler and, in local dev, called inline.
type Fanout struct {
	d     FanoutDeps
	folds *foldCoalescer
}

// NewFanout builds the fan-out. Sender may be nil (no push, rows only).
func NewFanout(d FanoutDeps) *Fanout {
	if d.Now == nil {
		d.Now = time.Now
	}
	if d.Log == nil {
		d.Log = slog.Default()
	}
	return &Fanout{d: d, folds: newFoldCoalescer(d.Repo, d.LikeFoldWindow)}
}

// foldLike folds a duplicate like's actor into its collapsed row: through the coalescer when it has a window, else at
// once on the fan-out's current Repo (as before coalescing), so a Repo swapped in after NewFanout is the one written.
func (f *Fanout) foldLike(ctx context.Context, recipient, id string, a Actor, at time.Time) error {
	if f.folds == nil || f.folds.window <= 0 {
		return f.d.Repo.AddActor(ctx, recipient, id, a, at)
	}
	return f.folds.add(ctx, recipient, id, a, at)
}

// Outcome counts what one delivery did, for the one log line per delivery.
type Outcome struct {
	Created, Duplicate, Suppressed, Dropped, Pushed, Pruned int
	// SuppressedProtected counts rows dropped because the recipient may not see a protected actor (post-bearing types).
	SuppressedProtected int
	// Throttled counts recipients whose push was skipped by the per-recipient hourly limit (the row was written).
	Throttled int
	// MentionCapped counts recipients that got no mention row because the actor reached MentionRowLimit for them.
	MentionCapped int
	// PrefSuppressed counts pushes skipped because the recipient switched that type group's push off (F6). The row, if
	// the type has one, was written.
	PrefSuppressed int
}

// Deliver processes one event idempotently. A non-nil error means "retry": at least one recipient hit
// a transient failure; the recipients that succeeded are unaffected by the redelivery (natural keys).
//
// The actor and recipients are evicted from the profile cache first so the ACTIVE check is fresh (see
// below), then one GetAll (R <= 10 recipients). Per recipient: graph snapshot (cached
// 60 s; the actor's graph is also read when the recipient's blockedBy overflowed), one write for the row, devices (at
// most 5); a like folded into an existing row is one transaction that writes nothing when that actor is already in the
// row: a redelivery is write-free. A recipient over the hourly push limit
// (N-2) gets no device read and no FCM call: the limiter is consulted before Repo.Devices.
//
// Right to delete: the fresh status read narrows the race with an account purge from "the profile
// cache TTL plus any redelivery delay" to the milliseconds between that read and the Create. It cannot be zero
// without a transaction across users/{uid} and the row, so a row written in that window outlives the purge
// until its 90-day TTL; the purge cannot find it by uid afterwards (the account-lifecycle backstop keys on
// users/{uid}, deleted last).
func (f *Fanout) Deliver(ctx context.Context, e Event) (Outcome, error) {
	var out Outcome
	if reason := validateEvent(e); reason != "" {
		out.Dropped++
		return out, nil
	}
	if f.d.ReadOnly {
		out.Dropped++
		return out, nil
	}
	recipients := make([]string, 0, len(e.RecipientIDs))
	seen := map[string]bool{}
	for _, r := range e.RecipientIDs {
		if (r == e.ActorID && !e.Type.allowsSelfRecipient()) || seen[r] {
			continue // self-actions never notify (except self-device sync nudges)
		}
		seen[r] = true
		if !recipientFlagsOn(f.d.Flags, r, e.Type) {
			continue
		}
		recipients = append(recipients, r)
	}
	if len(recipients) == 0 {
		return out, nil
	}

	// A purge starts by flipping the account to DELETING, and a cached ACTIVE profile (60 s, longer across Pub/Sub
	// redeliveries) would let this delivery write into a subtree the purge has already swept. Evict, then read.
	f.d.Directory.Forget(append([]string{e.ActorID}, recipients...)...)
	profiles, err := f.d.Directory.GetProfiles(ctx, append([]string{e.ActorID}, recipients...))
	if err != nil {
		return out, fmt.Errorf("notifications: load profiles: %w", err)
	}
	ap, ok := profiles[e.ActorID]
	if !ok {
		out.Dropped++ // the actor is gone, suspended or being deleted: nothing to say
		return out, nil
	}
	actor := actorFromProfile(ap)

	// The collapse bucket comes from the event time, so a redelivery that crosses an hour boundary still folds into
	// the same row; createdAt is the commit time (D3), taken per recipient immediately before its write so that
	// slow work for an earlier recipient can never stamp a row older than its commit and slip behind a since token.
	bucketAt := e.At
	if bucketAt.IsZero() {
		bucketAt = f.d.Now()
	}
	type pending struct {
		uid string
		p   Push
	}
	var toPush []pending
	var createdFor []string
	var errs []error
	for _, r := range recipients {
		if _, ok := profiles[r]; !ok {
			out.Dropped++ // recipient is gone, suspended or being deleted: never write into their subtree
			continue
		}
		if r == e.ActorID && e.Type.pushOnly() {
			// Self-device sync nudge (e.g., CommitConversation adding another own device): skip graph block/mute check.
			toPush = append(toPush, pending{r, Push{Type: e.Type, ConversationID: e.ConversationID, MessageID: e.pushMessageID()}})
			continue
		}
		snap, err := f.d.Social.Snapshot(ctx, r)
		if err != nil {
			errs = append(errs, fmt.Errorf("snapshot: %w", err))
			continue
		}
		suppressed := snap.Blocked[e.ActorID] || snap.Muted[e.ActorID]
		if !suppressed {
			// graph.IsBlockedBy semantics: trust the recipient's blockedBy unless it overflowed its cap, then
			// also read the actor's own blocked list.
			blocked, err := f.blockedBy(ctx, r, e.ActorID, snap)
			if err != nil {
				errs = append(errs, fmt.Errorf("block check: %w", err))
				continue
			}
			suppressed = blocked
		}
		if suppressed {
			out.Suppressed++
			continue
		}
		if e.Type.postBearing() && f.d.Audience != nil {
			// A protected actor's post-bearing event reaches only recipients who may see the actor.
			// No read: the recipient's snapshot is already in hand and the protected set is an instance copy.
			// Fail closed (AQ5): an unavailable set is a retry (Pub/Sub redelivers), never a row.
			can, err := f.d.Audience.CanSee(ctx, r, e.ActorID, snap.Following[e.ActorID])
			if err != nil {
				errs = append(errs, fmt.Errorf("audience check: %w", err))
				continue
			}
			if !can {
				out.SuppressedProtected++
				continue
			}
		}
		if e.Type.pushOnly() {
			// No row, no ForgetUnread, no badge move. The push below is the whole delivery; a redelivery
			// sends at most one more, which the device collapses on the `message` key.
			toPush = append(toPush, pending{r, Push{Type: e.Type, ConversationID: e.ConversationID, MessageID: e.pushMessageID()}})
			continue
		}
		if e.Type == TypeMention && f.d.MentionRowLimit != nil {
			if ok, _ := f.d.MentionRowLimit.Allow(mentionRowKey(e.ActorID, r)); !ok {
				out.MentionCapped++
				continue
			}
		}
		now := f.d.Now().UTC().Truncate(time.Microsecond)
		n := Notification{
			ID: notificationID(e.Type, e.ActorID, e.subject(), bucketAt), Type: e.Type, Actor: actor,
			ActorIDs: []string{e.ActorID}, ActorCount: 1, PostID: e.PostID, BeaconID: e.BeaconID, CommunityID: e.CommunityID, CreatedAt: now,
		}
		created, err := f.d.Repo.Create(ctx, r, n)
		if err != nil {
			errs = append(errs, err)
			continue
		}
		if !created {
			out.Duplicate++
			if e.Type == TypeLike {
				if err := f.foldLike(ctx, r, n.ID, actor, now); err != nil {
					errs = append(errs, err)
				} else {
					// The fold moves the row's createdAt forward, so it counts as unread again: evict the cached
					// unread count like a Create does.
					createdFor = append(createdFor, r)
				}
			}
			continue // no second push: the call that created the row owns the push
		}
		out.Created++
		createdFor = append(createdFor, r)
		p := Push{Type: e.Type, NotificationID: n.ID, PostID: e.PostID, ActorID: e.ActorID, BeaconID: e.BeaconID, CommunityID: e.CommunityID}
		if f.publicIDsOn(r) {
			// The actor's public id comes from the profile loaded above: no extra read.
			p.PublicIDs, p.ActorPublicID = true, ap.PublicID
		}
		toPush = append(toPush, pending{r, p})
	}
	// A concurrent GetMe on this instance may have re-cached the recipient's unread count between the status read
	// above and this write (it would then serve the pre-write badge until the cache TTL). Evict only the unread
	// count (no reads) so the next GetMe counts the new row. The profile just read stays cached: it is current and
	// a full Forget would re-read it on the next request. A count already at UnreadBadgeCap stays cached (identity's
	// ForgetUnread): the new row cannot raise it, and that re-count is the costliest GetMe miss (audit L1).
	if len(createdFor) > 0 {
		f.d.Directory.ForgetUnread(createdFor...)
	}
	// Every row is committed before the first push: FCM latency (up to the handler budget) must not delay a later
	// recipient's commit past the 5 s since-token settle window.
	for _, pd := range toPush {
		if f.prefsSuppress(ctx, pd.uid, pd.p.Type) {
			out.PrefSuppressed++
			continue
		}
		if pd.p.Type.pushOnly() {
			if f.d.MessagePushLimit != nil {
				if ok, _ := f.d.MessagePushLimit.Allow(messageLimitKey(pd.uid)); !ok {
					out.Throttled++
					continue
				}
			}
		} else if pd.p.Type.directSocial() && f.d.DirectPushLimit != nil {
			if ok, _ := f.d.DirectPushLimit.Allow(directLimitKey(pd.uid)); !ok {
				out.Throttled++
				continue
			}
		} else if f.d.PushLimit != nil {
			if ok, _ := f.d.PushLimit.Allow(pd.uid); !ok {
				out.Throttled++
				continue
			}
		}
		pushed, pruned := f.push(ctx, pd.uid, pd.p)
		out.Pushed += pushed
		out.Pruned += pruned
	}
	return out, errors.Join(errs...)
}

// publicIDsOn is FEATURE_PUBLIC_IDS for the recipient, from the in-memory flags registry (no read). An unwired checker
// is off, so the push stays today's (unlike recipientFlagsOn, where nil allows everything for tests).
func (f *Fanout) publicIDsOn(uid string) bool {
	return f.d.Flags != nil && f.d.Flags.Enabled(uid, identity.PublicIDsFlag)
}

// prefsSuppress reports whether uid switched push off for the group of t (F6). It costs nothing unless FEATURE_NOTIFICATION_PREFS
// is on for uid and a Prefs lookup is wired, and one Firestore read per 60 s per recipient per instance when it is.
func (f *Fanout) prefsSuppress(ctx context.Context, uid string, t Type) bool {
	if f.d.Prefs == nil || f.d.Flags == nil || !f.d.Flags.Enabled(uid, PrefsFlagName) {
		return false
	}
	p, err := f.d.Prefs.PrefsFor(ctx, uid)
	if err != nil {
		f.d.Log.WarnContext(ctx, "notification_prefs_failed", "uid_hash", logger.HashUID(uid), "err", logger.RedactErr(err, uid))
		return false
	}
	return !p.PushAllowed(t)
}

// blockedBy reports whether actor has blocked recipient. The recipient's snapshot (already fetched) answers
// unless its blockedBy set overflowed, in which case the actor's own graph is consulted (cached).
func (f *Fanout) blockedBy(ctx context.Context, recipient, actor string, snap graph.Snapshot) (bool, error) {
	if snap.BlockedBy[actor] {
		return true, nil
	}
	if !snap.BlockedByOverflow {
		return false, nil
	}
	as, err := f.d.Social.Snapshot(ctx, actor)
	if err != nil {
		return false, err
	}
	return as.Blocked[recipient], nil
}

// push sends to every registered device of uid. Delivery is at most once and best effort: the row is the source of
// truth, and a push failure never fails the delivery (a redelivery would find the row and not push again anyway).
func (f *Fanout) push(ctx context.Context, uid string, p Push) (pushed, pruned int) {
	if f.d.Sender == nil {
		return 0, 0
	}
	devices, err := f.d.Repo.Devices(ctx, uid, MaxDevicesPerUser)
	if err != nil {
		f.d.Log.WarnContext(ctx, "notification_devices_failed", "uid_hash", logger.HashUID(uid), "err", logger.RedactErr(err, uid))
		return 0, 0
	}
	for _, d := range devices {
		dp := p
		if p.Type == TypeMessage {
			dp.Platform = d.Platform
		}
		err := f.d.Sender.Send(ctx, d.Token, dp)
		switch {
		case err == nil:
			pushed++
		case errors.Is(err, ErrTokenUnregistered):
			if rerr := f.d.Repo.RemoveDevice(ctx, uid, d.ID, d.Token); rerr != nil {
				f.d.Log.WarnContext(ctx, "notification_device_prune_failed", "uid_hash", logger.HashUID(uid))
			} else {
				pruned++
			}
		default:
			code := "UNKNOWN"
			var pe *PushError
			if errors.As(err, &pe) {
				code = pe.Code
			}
			// A fixed FCM code only (never err.Error(), which may echo the token). The device is kept.
			f.d.Log.WarnContext(ctx, "notification_push_failed", "uid_hash", logger.HashUID(uid), "platform", string(d.Platform), "type", string(p.Type), "fcm_code", code)
		}
	}
	return pushed, pruned
}

// Handler is the Pub/Sub push endpoint (/internal/pubsub/notifications-fanout, behind the OIDC middleware).
// 2xx acknowledges (including malformed or permanently undeliverable messages, so they never reach the DLQ);
// 5xx asks Pub/Sub to redeliver, and after max_delivery_attempts (5) the message dead-letters.
func (f *Fanout) Handler() http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Method != http.MethodPost {
			http.Error(w, "method not allowed", http.StatusMethodNotAllowed)
			return
		}
		ctx := logger.WithTrace(r.Context(), logger.TraceFromRequest(r, f.d.ProjectID))
		d, err := pubsubpush.ReadDelivery(w, r)
		if err != nil {
			f.d.Log.WarnContext(ctx, "notification_event_dropped", append([]any{"reason", "malformed_envelope"}, logger.TraceAttrs(ctx)...)...)
			w.WriteHeader(http.StatusNoContent)
			return
		}
		var m wireEvent
		if err := json.Unmarshal(d.Data, &m); err != nil || m.V != eventVersion {
			f.d.Log.WarnContext(ctx, "notification_event_dropped", append([]any{"reason", "malformed_message", "message_id", d.MessageID}, logger.TraceAttrs(ctx)...)...)
			w.WriteHeader(http.StatusNoContent)
			return
		}
		ctx, cancel := context.WithTimeout(ctx, handlerBudget)
		defer cancel()
		started := f.d.Now()
		out, derr := f.Deliver(ctx, Event{Type: m.Type, ActorID: m.ActorID, RecipientIDs: m.RecipientIDs, PostID: m.PostID, ConversationID: m.ConversationID, MessageID: m.MessageID, BeaconID: m.BeaconID, CommunityID: m.CommunityID, At: time.UnixMilli(m.AtMillis)})
		attrs := append([]any{
			"event", "notification_delivery", "type", string(m.Type), "message_id", d.MessageID, "delivery_attempt", d.Attempt,
			"recipients", len(m.RecipientIDs), "created", out.Created, "duplicate", out.Duplicate, "suppressed", out.Suppressed, "suppressed_protected", out.SuppressedProtected,
			"dropped", out.Dropped, "pushed", out.Pushed, "pruned", out.Pruned, "push_throttled", out.Throttled, "mention_capped", out.MentionCapped, "push_pref_suppressed", out.PrefSuppressed,
			"rpc", fanoutRPC,
			"elapsed_ms", f.d.Now().Sub(started).Milliseconds(),
		}, logger.TraceAttrs(ctx)...)
		if derr != nil {
			f.d.Log.ErrorContext(ctx, "notification_delivery_failed", append(attrs, "outcome", "retry", "err", logger.RedactErr(derr, append([]string{m.ActorID}, m.RecipientIDs...)...).Error())...)
			http.Error(w, "retry", http.StatusInternalServerError)
			return
		}
		f.d.Log.InfoContext(ctx, "notification_delivery", append(attrs, "outcome", "ok")...)
		w.WriteHeader(http.StatusNoContent)
	})
}
