// messaging_wiring.go adapts messaging's outbound seams to the rest of the monolith (D9): the
// composition root is the one place that knows both messaging.Events and notifications.Emitter.
package apiserver

import (
	"context"
	"errors"
	"log/slog"
	"net/http"
	"time"

	"connectrpc.com/connect"
	messagingv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1/messagingv1connect"
	postsv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/posts/v1"
	apimoderation "github.com/dzeroth/dzeroth/backend/internal/apiserver/moderation"
	"github.com/dzeroth/dzeroth/backend/internal/engagement"
	"github.com/dzeroth/dzeroth/backend/internal/graph"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/internal/keys"
	"github.com/dzeroth/dzeroth/backend/internal/messaging"
	"github.com/dzeroth/dzeroth/backend/internal/notifications"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/internal/realtime"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/clientinfo"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/config"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ratelimit"
)

// messageNotifier implements messaging.Events: a delivered message to an accepted, non-silent recipient becomes one
// push-only `message` event (generic push) that names the conversation and nothing else, AND broadcasts an opaque
// real-time hint to connected WebSockets via realtime.Hub.
type messageNotifier struct {
	slot *emitterSlot
	hub  *realtime.Hub
}

var _ messaging.Events = messageNotifier{}

func (n messageNotifier) emitAndBroadcast(
	ctx context.Context,
	notifType notifications.Type,
	rtType realtime.EventType,
	actorUID string,
	recipients []string,
	convID string,
	msgID string,
	at time.Time,
) {
	n.slot.emit(ctx, notifications.Event{
		Type: notifType, ActorID: actorUID, RecipientIDs: recipients,
		ConversationID: convID, MessageID: msgID, At: at,
	})
	if n.hub != nil {
		n.hub.Broadcast(ctx, recipients, realtime.Event{
			Type:           rtType,
			ConversationID: convID,
			SentAtUnixMs:   at.UTC().UnixMilli(),
		})
	}
}

func (n messageNotifier) MessageSent(ctx context.Context, e messaging.MessageEvent) {
	typ := notifications.TypeMessage
	if e.Group {
		typ = notifications.TypeGroupMessage
	}
	msgID := e.MessageID
	if e.Group {
		msgID = "" // group pushes stay generic (the iOS extension decrypts one-to-one pushes only)
	}
	recipients := e.RecipientUIDs
	if len(recipients) == 0 {
		recipients = []string{e.RecipientUID}
	}
	n.emitAndBroadcast(ctx, typ, realtime.EventMessage, e.ActorUID, recipients, e.ConversationID, msgID, e.At)
}

func (n messageNotifier) ConversationSynced(ctx context.Context, e messaging.SyncEvent) {
	typ := notifications.TypeMessageSync
	if e.Group {
		typ = notifications.TypeGroupSync
	}
	n.emitAndBroadcast(ctx, typ, realtime.EventSync, e.ActorUID, e.RecipientUIDs, e.ConversationID, "", e.At)
}

func (n messageNotifier) ConversationRead(ctx context.Context, e messaging.MessageEvent) {
	n.emitAndBroadcast(ctx, notifications.TypeMessageRead, realtime.EventSync, e.ActorUID, []string{e.RecipientUID}, e.ConversationID, "", e.At)
}

// postShareCheck implements messaging.PostShareCheck over posts.Engagement (shares design D3): the GetPost rules
// (Viewable; a REPOST id is checked on itself and on its original), then the card's rule on the original (ViewableMany:
// a block either way, so a caller who blocked the author, or a QUOTE's embedded author, gets the same NOT_FOUND as for
// an invisible post and never sends a post its own card would show as unavailable), then the RepostPost rule for a
// protected author (RefuseShare: PROTECTED_ACCOUNT for anyone but the author).
type postShareCheck struct{ posts posts.Engagement }

var _ messaging.PostShareCheck = postShareCheck{}

func (c postShareCheck) CheckShare(ctx context.Context, uid, postID string) (messaging.SharedPost, error) {
	p, err := c.viewable(ctx, uid, postID)
	if err != nil {
		return messaging.SharedPost{}, err
	}
	if p.Kind == posts.KindRepost {
		if p.RepostOfID == "" {
			return messaging.SharedPost{}, messaging.ErrPostNotVisible
		}
		if p, err = c.viewable(ctx, uid, p.RepostOfID); err != nil {
			return messaging.SharedPost{}, err
		}
	}
	card, err := c.posts.ViewableMany(ctx, uid, []string{p.ID})
	if err != nil {
		return messaging.SharedPost{}, err
	}
	if card[p.ID] == nil {
		return messaging.SharedPost{}, messaging.ErrPostNotVisible
	}
	if err := c.posts.RefuseShare(ctx, uid, p); err != nil {
		return messaging.SharedPost{}, err
	}
	return messaging.SharedPost{ID: p.ID, AuthorID: p.AuthorID}, nil
}

func (c postShareCheck) viewable(ctx context.Context, uid, postID string) (*posts.Post, error) {
	p, err := c.posts.Viewable(ctx, uid, postID)
	if errors.Is(err, posts.ErrNotFound) {
		return nil, messaging.ErrPostNotVisible
	}
	return p, err
}

// postCards implements messaging.PostCards: posts.Engagement.ViewableMany (the GetPost rules over the batch) and the live
// one-level card of each visible post (posts.CardOf). An id the reader may not see is absent.
type postCards struct {
	posts posts.Engagement
	now   func() time.Time
}

var _ messaging.PostCards = postCards{}

func (c postCards) Cards(ctx context.Context, readerUID string, postIDs []string) (map[string]*postsv1.EmbeddedPost, error) {
	got, err := c.posts.ViewableMany(ctx, readerUID, postIDs)
	if err != nil {
		return nil, err
	}
	now := time.Now()
	if c.now != nil {
		now = c.now()
	}
	out := make(map[string]*postsv1.EmbeddedPost, len(got))
	for id, p := range got {
		out[id] = posts.CardOf(p, now)
	}
	return out, nil
}

// lateKeyDevices implements messaging.Devices over keys.DeviceDirectory, bound after the key directory is built (keys is
// built after messaging: it asks the messaging send rules through messaging.Permission). Unbound, it fails: an mls_init
// is then an internal error, never a send whose welcome devices all read as inactive.
type lateKeyDevices struct{ dir keys.DeviceDirectory }

var _ messaging.Devices = (*lateKeyDevices)(nil)

var errKeyDevicesUnbound = errors.New("messaging: key directory not bound")

func (l *lateKeyDevices) ActiveDeviceIDs(ctx context.Context, uid string) ([]string, error) {
	if l.dir == nil {
		return nil, errKeyDevicesUnbound
	}
	return l.dir.ActiveDeviceIDs(ctx, uid)
}

// DeviceIDs is every registered device id of uid, active or not (the device_id ownership check of ListWelcomes and
// AckWelcomes). Unbound, it fails like ActiveDeviceIDs: an internal error, never "not one of your devices".
func (l *lateKeyDevices) DeviceIDs(ctx context.Context, uid string) ([]string, error) {
	if l.dir == nil {
		return nil, errKeyDevicesUnbound
	}
	return l.dir.DeviceIDs(ctx, uid)
}

// messagingGraph is what messaging reads from graph: the send rules' social context and the follow-back lookup of
// ListMessageSuggestions. graph's service implements both.
type messagingGraph interface {
	messaging.Social
	graph.FollowLookup
}

// messagingDeps is what messaging reads from the modules build has already wired.
type messagingDeps struct {
	messagingRepo *messaging.FirestoreRepo
	graphSvc      messagingGraph
	graphRepo     messaging.TxSocial
	identitySvc   identity.Service
	identityRepo  *identity.FirestoreRepo
	identityCache *identity.Cache
	sharedCaps    ratelimit.SharedCounter
	notifSlot     *emitterSlot
	postsSvc      posts.Service
	engagementMod *engagement.Module
	lateMessages  *apimoderation.LateMessageLookup
	floors        clientinfo.Floors
	featureFlags  *flags.Registry
	// chatMedia signs the chat-media bucket's URLs (encrypted chat images).
	chatMedia messaging.ChatMediaStore
}

// messagingWiring is what build needs back: the service (keys asks its send rules), the realtime hub (the internal
// fan-out route) and the late-bound seams it fills once beacons, communities and keys exist.
type messagingWiring struct {
	svc                messaging.Service
	hub                *realtime.Hub
	suggestPlans       *latePlanMates
	suggestCommunities *lateCommunityMates
	keyDevices         *lateKeyDevices
}

// registerMessaging builds the messaging service and mounts the MessagingService. Extracted from build (review
// 2026-12-09); the dependencies are unchanged.
func registerMessaging(routes *routeTable, cfg config.Config, log *slog.Logger, d messagingDeps) (messagingWiring, error) {
	messagingRepo, graphSvc, graphRepo, identitySvc, identityRepo := d.messagingRepo, d.graphSvc, d.graphRepo, d.identitySvc, d.identityRepo
	identityCache, sharedCaps, notifSlot, postsSvc, engagementMod := d.identityCache, d.sharedCaps, d.notifSlot, d.postsSvc, d.engagementMod
	lateMessages, floors, featureFlags := d.lateMessages, d.floors, d.featureFlags

	// Messaging: SendMessage, AcceptMessageRequest and CommitConversation behind FEATURE_MESSAGING per caller (Send and Accept
	// also per recipient); the lists, MarkConversationRead, DeleteConversation and the MLS sync RPCs (ListConversationCommits,
	// ListEpochMessages, ListMessageTombstones, ListWelcomes, AckWelcomes) need it not globally off (ListMessageTombstones and
	// the ordered ListEpochMessages also need e2ee_dm not globally off). Badge evicts identity's cached
	// unread_conversation_count; the push event is adapted to notifications.Emitter (a no-op until it ships adds the type).
	// F30: the plan and community sources of ListMessageSuggestions are bound once beacons and communities exist (below).
	suggestPlans, suggestCommunities := &latePlanMates{}, &lateCommunityMates{}
	// The mls_init welcome-device check reads the key directory, bound below once keys is built.
	keyDevices := &lateKeyDevices{}
	// Real-time WebSocket hub + Cloud Pub/Sub fan-out for opaque MLS hints, typing, and presence.
	// Guarded on REALTIME_WS so it is neither allocated nor invoked on DM sends while disabled.
	var realtimeHub *realtime.Hub
	if cfg.RealtimeWS {
		realtimeHub = realtime.NewHub(nil, log, time.Now)
	}
	messagingSvc := messaging.New(featureFlags, messaging.Deps{
		Repo: messagingRepo, Groups: messagingRepo, GroupReadPositions: cfg.GroupReadPositions, Social: graphSvc, Profiles: identitySvc.(identity.Directory), Events: messageNotifier{slot: notifSlot, hub: realtimeHub},
		TxSocial: graphRepo, TxProfiles: identityRepo, AllowAnonymous: cfg.AuthEmulator, // Recipient graph and users doc in the send transaction
		Badge: identity.NewMessageBadgeCache(identityCache), SharedCaps: sharedCaps,
		Limits: messaging.Limits{
			RequestMaxUnanswered: int64(cfg.Messaging.RequestMaxUnanswered),
			DMNewPerDay:          int64(cfg.Quota.DMNewConversationsPerDay), NewAccountDMNewPerDay: int64(cfg.Quota.NewAccountDMNewConversationsPerDay),
			NewAccountSendsPerDay: int64(cfg.Messaging.NewAccountSendsPerDay), NewAccountWindow: cfg.Quota.NewAccountWindow,
			ConversationCacheEntries: cfg.Messaging.ConversationCacheEntries,
			// The CommitConversation reset cap (messages_resets_daily) and per-(caller, conversation) cap
			// (messages_commits_per_conversation_daily); the per-call cap is the interceptor's.
			ResetsPerDay:                 cfg.RateLimit.MessagesResetsPerDay,
			CommitsPerConversationPerDay: cfg.RateLimit.MessagesCommitsPerConversationPerDay,
		},
		CursorKey:       cfg.CursorHMACKey,
		RealtimeEnabled: cfg.RealtimeWS,
		Log:             log,
		// A post sent in a message (shares design): the GetPost rules for the sender, the per-reader cards, and the
		// best-effort share record into engagement's postShares.
		PostShare: postShareCheck{posts: postsSvc.(posts.Engagement)},
		Cards:     postCards{posts: postsSvc.(posts.Engagement)},
		Shares:    engagementMod,
		// F30: follow-back answers from graph's batched edge lookup; plans and communities late-bound.
		Suggestions: messaging.SuggestionDeps{Follows: graphSvc, Plans: suggestPlans, Communities: suggestCommunities},
		Plans:       suggestPlans,
		Devices:     keyDevices,
		// The commit caps start fresh after a session cut (lane D PR 5): keyed by identity's cached cut, 0 extra reads.
		SessionCuts: identitySvc,
		// Encrypted chat images (FEATURE_CHAT_MEDIA): signed URLs only, lazy client.
		ChatMedia: d.chatMedia, Archives: messagingRepo,
	})
	reporter, ok := messagingSvc.(messaging.MessageReporter)
	if !ok {
		return messagingWiring{}, errors.New("messaging service does not implement MessageReporter")
	}
	lateMessages.R = reporter
	messagingServer := messaging.NewServer(messagingSvc, messaging.WithClientFloor(floors))
	routes.connect(func(o ...connect.HandlerOption) (string, http.Handler) {
		return messagingv1connect.NewMessagingServiceHandler(messagingServer, o...)
	})
	return messagingWiring{
		svc: messagingSvc, hub: realtimeHub,
		suggestPlans: suggestPlans, suggestCommunities: suggestCommunities, keyDevices: keyDevices,
	}, nil
}
