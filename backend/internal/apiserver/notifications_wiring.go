// notifications_wiring.go adapts the producers (graph FollowEvents, posts PostEvents) to notifications.Emitter
// The notifications module never imports graph or posts types, and they never import it: the
// adapters live here, in the composition root, like the lifecycle adapters.
package apiserver

import (
	"context"
	"fmt"
	"log/slog"
	"time"

	firebase "firebase.google.com/go/v4"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/internal/notifications"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/cache"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/config"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/pubsubpublish"
)

// maxTrackedAccountAges bounds the per-instance createdAt memo (about 40 bytes per entry plus the key).
const maxTrackedAccountAges = 10_000

// accountAges remembers recently authenticated accounts' createdAt so the notifications recipient cap can tell a new
// account at emit time without a read (N-1). Entries expire after an hour; the verdict is recomputed from createdAt
// on every call, so an account ages out of the new-account tier on time.
type accountAges struct {
	window time.Duration
	m      *cache.LRU[string, time.Time]
	now    func() time.Time
}

func newAccountAges(window time.Duration) *accountAges {
	return &accountAges{window: window, m: cache.New[string, time.Time](maxTrackedAccountAges, time.Hour), now: time.Now}
}

// Record stores uid's createdAt (a zero time is ignored).
func (a *accountAges) Record(uid string, createdAt time.Time) {
	if !createdAt.IsZero() {
		a.m.Set(uid, createdAt)
	}
}

// IsNew reports whether uid is younger than the window; known is false when the account was not recorded.
func (a *accountAges) IsNew(uid string) (isNew, known bool) {
	t, ok := a.m.Get(uid)
	if !ok {
		return false, false
	}
	return a.now().Sub(t) < a.window, true
}

// emitterSlot is a late-bound notifications.Emitter. graph is constructed before the module that needs graph (the
// notifications fan-out reads graph.Reader), so graph receives the slot and Build fills it once, synchronously,
// before ListenAndServe (the same pattern as graph.SetDirectory). An empty slot drops events.
type emitterSlot struct {
	em notifications.Emitter
	// retry stages a row-bearing event whose publish failed in the outbox (audit P1-1); filled once the outbox exists.
	// Nil keeps the old best effort.
	retry *notificationEventRetry
}

func (s *emitterSlot) emit(ctx context.Context, e notifications.Event) {
	if s.em == nil {
		return
	}
	// Never fails the producer: Emit already logged a failure, and a lost notification must never fail a follow or a
	// post. A failed row-bearing event is staged for the outbox sweep instead of being lost.
	if err := s.emitErr(ctx, e); err != nil {
		s.retry.stage(ctx, e)
	}
}

// emitErr is emit for a producer that retries (the beacon cancellation outbox): it returns Emit's error. An empty slot
// (notifications not wired) drops the event and is not an error.
func (s *emitterSlot) emitErr(ctx context.Context, e notifications.Event) error {
	if s.em == nil {
		return nil
	}
	if err := s.em.Emit(ctx, e); err != nil {
		return fmt.Errorf("notifications emit: %w", err)
	}
	return nil
}

// followNotifier implements graph.FollowEvents: a created edge notifies the followee. Replays and no-ops never
// reach it (graph only calls Followed on OutcomeCreated).
type followNotifier struct{ slot *emitterSlot }

func (f followNotifier) Followed(ctx context.Context, followerUID, followeeUID string, at time.Time) {
	f.slot.emit(ctx, notifications.Event{
		Type: notifications.TypeFollow, ActorID: followerUID, RecipientIDs: []string{followeeUID}, At: at,
	})
}

// postNotifier implements posts.PostEvents: a created post notifies the users it mentions, a QUOTE
// notifies the author of the quoted post, and a REPLY notifies the parent post's author
// (Post.ReplyToAuthorID, already read by the reply validation: 0 extra reads). Precedence, one row per user per
// post: quote/reply beats mention, so a mention of the quoted or parent author is dropped from the mention event.
//
// A private community's post (Post.PrivateCommunityID) notifies only recipients who are members of that community now:
// the others could not open it. The members seam is wired late (communities is built after posts); while it is unset such
// a post notifies nobody (fail closed).
type postNotifier struct {
	slot    *emitterSlot
	members *privateMembersSlot
}

// privateMembersSlot holds the private-community membership seam for consumers built before communities (postNotifier).
type privateMembersSlot struct{ m posts.CommunityMembers }

// keep reports whether uid may be told about post: always outside a private community, else only a JOINED member.
// An unwired seam or a lookup error drops the recipient.
//
// A post held by its community's post approval notifies nobody (only its author can open it); an approval sends no late mention.
func (s *privateMembersSlot) keep(ctx context.Context, post *posts.Post, uid string) bool {
	if post.HeldByCommunity() {
		return false
	}
	if post.PrivateCommunityID == "" {
		return true
	}
	if s == nil || s.m == nil {
		return false
	}
	ok, err := s.m.IsMember(ctx, uid, post.PrivateCommunityID)
	return err == nil && ok
}

var _ posts.PostEvents = postNotifier{}

func (p postNotifier) Created(ctx context.Context, post *posts.Post) {
	if post == nil {
		return
	}
	// No filter on the stored post.Visibility: it stays PUBLIC for protected authors. A protected
	// author's post still notifies recipients who may see it; the fan-out drops the rest through the audience seam
	// (notifications.AudienceChecker).
	covered := "" // the one user a quote or reply of this post already notifies
	typ := notifications.Type("")
	switch {
	case post.Kind == posts.KindQuote && post.Embedded != nil && !post.Embedded.Unavailable:
		covered, typ = post.Embedded.Author.UserID, notifications.TypeQuote
	case post.IsReply && post.ReplyToAuthorID != "":
		covered, typ = post.ReplyToAuthorID, notifications.TypeReply // a reply is never a quote
	}
	if covered != "" && covered != post.AuthorID && p.members.keep(ctx, post, covered) { // quoting or replying to yourself notifies nobody
		p.slot.emit(ctx, notifications.Event{
			Type: typ, ActorID: post.AuthorID, RecipientIDs: []string{covered}, PostID: post.ID, At: post.CreatedAt,
		})
	}
	// A mention of the quoted or parent author is covered by that notification: one row per user per post.
	recipients := make([]string, 0, len(post.Mentions))
	for _, m := range post.Mentions {
		if m.UserID != covered && p.members.keep(ctx, post, m.UserID) {
			recipients = append(recipients, m.UserID)
		}
	}
	if len(recipients) == 0 {
		return
	}
	p.slot.emit(ctx, notifications.Event{
		Type: notifications.TypeMention, ActorID: post.AuthorID, RecipientIDs: recipients, PostID: post.ID, At: post.CreatedAt,
	})
}

// Deleted implements posts.PostEvents: notifications about a deleted post are not retracted; the TTL
// clears them.
func (postNotifier) Deleted(context.Context, string, string) {}

// FollowRequested notifies the protected target that requesterUID asked to follow. graph calls it only
// on the commit that created the request, never on a replay. The row id is deterministic, so a withdraw and a new
// request inside the 90 d TTL is AlreadyExists in the fan-out: no second row and no second push.
func (f followNotifier) FollowRequested(ctx context.Context, requesterUID, targetUID string, at time.Time) {
	f.slot.emit(ctx, notifications.Event{
		Type: notifications.TypeFollowRequest, ActorID: requesterUID, RecipientIDs: []string{targetUID}, At: at,
	})
}

// FollowRequestAccepted notifies the requester that targetUID accepted. The actor is the target. The
// accept does not call Followed, so the target gets no FOLLOW row for an edge they approved themselves.
func (f followNotifier) FollowRequestAccepted(ctx context.Context, targetUID, requesterUID string, at time.Time) {
	f.slot.emit(ctx, notifications.Event{
		Type: notifications.TypeFollowAccepted, ActorID: targetUID, RecipientIDs: []string{requesterUID}, At: at,
	})
}

// protectedAudience adapts the one protected-set loader to notifications.AudienceChecker. The rule is
// identity.ProtectedSet.CanSee, the single expression posts.Audience.CanSee also delegates to (AQ2); nothing here
// restates it. Like posts.Audience.visibleAuthor, the loader is asked only for an author who is neither the viewer
// nor followed, so the common case never touches the set. An error is "set unknown" and the fan-out retries.
func protectedAudience(authors identity.ProtectedAuthors) notifications.AudienceChecker {
	return notifications.AudienceFunc(func(ctx context.Context, viewer, author string, following bool) (bool, error) {
		if viewer == author || following {
			return true, nil
		}
		set, err := authors.Current(ctx)
		if err != nil {
			return false, err
		}
		return set.CanSee(viewer, author, following), nil
	})
}

// notificationsGraph is what notifications reads from graph: the social context of the fan-out and the list, and the
// blocked-by lookup of an overflowed account. graph's service implements both.
type notificationsGraph interface {
	notifications.Social
	notifications.BlockLookup
}

// notificationsDeps is what notifications reads from the modules build has already wired.
type notificationsDeps struct {
	notifRepo        *notifications.FirestoreRepo
	identitySvc      identity.Service
	fbApp            *firebase.App
	identityCache    *identity.Cache
	protectedAuthors *identity.ProtectedSetLoader
	graphSvc         notificationsGraph
	featureFlags     *flags.Registry
	bo               buildOpts
	notifSlot        *emitterSlot
	identityRepo     *identity.FirestoreRepo
}

// notificationsModule is what build needs back: the actor ages the account-status adapter fills and the recipient cap
// reads, the fan-out (its push route) and the NotificationService server.
type notificationsModule struct {
	actorAges  *accountAges
	isNewActor func(uid string) bool
	fanout     *notifications.Fanout
	server     *notifications.Server
	// audience is the fan-out's protected-author check, returned for build's L-5 seam check (requireProtectedSeams).
	audience notifications.AudienceChecker
}

// wireNotifications builds the push sender, the fan-out, the emitter it binds into notifSlot and the
// NotificationService server. Extracted from build (review 2026-12-09); the Firebase Messaging client and the Pub/Sub
// publisher stay lazy (no I/O before ListenAndServe).
func wireNotifications(cfg config.Config, log *slog.Logger, d notificationsDeps) (notificationsModule, error) {
	notifRepo, identitySvc, fbApp, identityCache, protectedAuthors := d.notifRepo, d.identitySvc, d.fbApp, d.identityCache, d.protectedAuthors
	graphSvc, featureFlags, bo, notifSlot, identityRepo := d.graphSvc, d.featureFlags, d.bo, d.notifSlot, d.identityRepo

	var pushSender notifications.PushSender = notifications.LogSender{Log: log}
	var tokenValidator notifications.TokenValidator = notifications.NopValidator{}
	if cfg.NotificationsDelivery == "pubsub" {
		fcm := notifications.NewFCMSender(fbApp)
		pushSender, tokenValidator = fcm, fcm // one lazily created messaging client for sends and dry runs
	}
	// N-1: the per-actor recipient cap. "New account" is decided from actorAges without a read, which the account-status
	// adapter fills on every authenticated request (graph Follow and post create evict the actor's cached profile just
	// before they emit, so a cache peek at emit time would always miss), falling back to a profile cache peek. An
	// unknown actor counts as established: the stricter tier is best effort, never a read.
	actorAges := newAccountAges(cfg.Quota.NewAccountWindow)
	isNewActor := func(uid string) bool {
		if isNew, known := actorAges.IsNew(uid); known {
			return isNew
		}
		p, ok := identityCache.GetProfile(uid)
		return ok && !p.CreatedAt.IsZero() && time.Since(p.CreatedAt) < cfg.Quota.NewAccountWindow
	}
	recipientCap := notifications.NewRecipientCap(cfg.RateLimit.NotificationRecipientsPerActorPerDay, cfg.RateLimit.NotificationRecipientsPerNewActorPerDay, isNewActor)
	notifAudience := protectedAudience(protectedAuthors)
	// F6: push preferences (users/{uid}/settings/notifications), read by the fan-out through a 60 s instance cache and by
	// Get/UpdateNotificationPrefs. Inert until FEATURE_NOTIFICATION_PREFS is on for a caller.
	notifPrefs := notifications.NewPrefsStore(notifRepo, identitySvc.(identity.Directory))
	notifFanout := notifications.NewFanout(notifications.FanoutDeps{
		Repo: notifRepo, Directory: identitySvc.(identity.Directory), Social: graphSvc, Sender: pushSender,
		Flags: featureFlags, Log: log, ProjectID: cfg.ProjectID, ReadOnly: cfg.Degraded == config.DegradedReadonly,
		Audience:  notifAudience,
		Prefs:     notifPrefs,
		PushLimit: notifications.NewPushLimiter(int(cfg.RateLimit.NotificationPushesPerRecipientPerHour)),
		// Separate per-recipient buckets so engagement bursts cannot starve direct social or DMs.
		DirectPushLimit:  notifications.NewPushLimiter(int(cfg.RateLimit.NotificationDirectPushesPerRecipientPerHour)),
		MessagePushLimit: notifications.NewPushLimiter(cfg.Messaging.PushesPerRecipientPerHour),
		// Rows, not just pushes: one actor can raise at most this many mention rows in one recipient's inbox a day.
		MentionRowLimit: notifications.NewMentionRowLimiter(notifications.MentionRowsPerActorPerRecipientPerDay),
		// Folds the likes of one hot row together (E-02). Inline delivery runs inside the like request, so it folds
		// each like at once instead of holding the request for the window.
		LikeFoldWindow: likeFoldWindow(cfg.NotificationsDelivery),
		// P1-6: aps.badge on visible iOS pushes, the same count GetMe shows (one aggregation read per such push when the
		// recipient hides nobody; see notifications.UnreadBadge for the filtered path).
		Badge: notifications.NewUnreadBadge(notifRepo, graphSvc, graphSvc),
	})
	switch cfg.NotificationsDelivery {
	case "inline":
		inline := notifications.NewInlineEmitter(notifFanout, featureFlags, log).WithRecipientCap(recipientCap)
		if bo.inlineNotifications != nil {
			bo.inlineNotifications(inline)
		}
		notifSlot.em = inline
	default:
		notifPublisher, perr := pubsubpublish.New(cfg.ProjectID, cfg.NotificationsTopic)
		if perr != nil {
			return notificationsModule{}, fmt.Errorf("notifications publisher: %w", perr)
		}
		notifSlot.em = notifications.NewPubSubEmitter(notifPublisher, featureFlags, log).WithRecipientCap(recipientCap)
	}
	notifService := notifications.NewService(notifications.Deps{
		Repo: notifRepo, Directory: identitySvc.(identity.Directory), Social: graphSvc, Seen: identityRepo, Validator: tokenValidator, CursorKey: cfg.CursorHMACKey,
		Blocks: graphSvc, // F-04: read-time blocked-by check for a caller whose blockedBy overflowed
		// Lane D PR 5 fix round 1: RegisterPushDevice refuses a session from before the account's session cut, read fresh
		// (never the 60 s cache) unless device_sign_out is globally off, so a cut thief cannot re-register push inside
		// the other instances' stale-cache window.
		SessionCuts: freshSessionCuts{repo: identityRepo}, SessionCutOn: sessionCutEnforced(featureFlags),
		// P1-6: a seen mark nudges the caller's other devices (badge_sync); notifSlot.em is set just above.
		Events: notifSlot.em,
	})
	notifServer := notifications.NewServer(notifService, featureFlags, notifications.WithPrefs(notifPrefs))
	return notificationsModule{actorAges: actorAges, isNewActor: isNewActor, fanout: notifFanout, server: notifServer, audience: notifAudience}, nil
}

// likeFoldWindow is the fan-out's like fold window for a delivery mode: none inline, DefaultLikeFoldWindow on Pub/Sub.
func likeFoldWindow(delivery string) time.Duration {
	if delivery == "inline" {
		return 0
	}
	return notifications.DefaultLikeFoldWindow
}
