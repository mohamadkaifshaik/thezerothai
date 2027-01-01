package notifications

import (
	"context"
	"fmt"
	"log/slog"
	"sync"
	"time"

	firebase "firebase.google.com/go/v4"
	"firebase.google.com/go/v4/errorutils"
	"firebase.google.com/go/v4/messaging"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// fcmTTL is how long FCM keeps an undelivered push for an offline device: a day-old "new follower" is noise.
const fcmTTL = 24 * time.Hour

// pushText is the generic, localization-free title/body per type (no post text, no handle: a lock screen is a public surface).
// The app localizes from `data.type` when it is in the foreground.
// messagePushData is the data of a direct-message push: the type and the conversation, and for TypeMessage the
// delivered message's id when known (the device shows that message's own decrypted text, or a generic line).
func messagePushData(p Push) map[string]string {
	data := map[string]string{"type": string(p.Type), "conversationId": p.ConversationID}
	if p.Type == TypeMessage && p.MessageID != "" {
		data["messageId"] = p.MessageID
	}
	return data
}

func pushText(t Type) (title, body string) {
	switch t {
	case TypeFollow:
		return "New follower", "Someone started following you"
	case TypeMention:
		return "New mention", "Someone mentioned you in a post"
	case TypeReply:
		return "New reply", "Someone replied to your post"
	case TypeLike:
		return "New like", "Someone liked your post"
	case TypeRepost:
		return "New repost", "Someone reposted your post"
	case TypeQuote:
		return "New quote", "Someone quoted your post"
	case TypeFollowRequest:
		return "New follow request", "Someone asked to follow you"
	case TypeFollowAccepted:
		return "Follow request accepted", "Your follow request was accepted"
	case TypeMessage:
		return "New message", "You have a new message" // generic by design: no sender, no text
	case TypeGroupMessage:
		return "New message", "You have a new group message" // generic: no group name, sender or text
	case TypeBeaconRequest:
		return "New join request", "Someone asked to join your plan"
	case TypeBeaconAccepted:
		return "Request accepted", "Your request to join a plan was accepted"
	case TypeBeaconCancelled:
		return "Plan cancelled", "A plan you joined was cancelled"
	case TypeBeaconUpdated:
		return "Plan changed", "A plan you joined has a new time or cost"
	case TypeCommunityBanned:
		return "Banned from a community", "A moderator banned you from a community"
	case TypeCommunityUnbanned:
		return "Ban lifted", "You can join a community you were banned from again"
	case TypeCommunityModeratorAdded:
		return "You're a moderator", "You were made a moderator of a community"
	case TypeCommunityModeratorRemoved:
		return "Moderator role removed", "You are no longer a moderator of a community"
	case TypeCommunityRemoved:
		return "Removed from a community", "A moderator removed you from a community. You can join again"
	case TypeCommunityOwner:
		return "You're the owner", "You are now the owner of a community"
	case TypeCommunityJoinRequest:
		return "New join request", "Someone asked to join a private community you moderate"
	case TypeCommunityJoinApproved:
		return "Request approved", "You're now a member of a private community"
	case TypeCommunityPostApproved:
		return "Post approved", "A moderator approved your post. It's now in the community"
	case TypeCommunityPostDeclined:
		return "Post not approved", "A moderator didn't approve your post for a community"
	case TypeStoryImpact:
		return "Your context is helping people", "Your Full Story notes reached a new milestone"
	case TypeStoryContextOnPost:
		return "Readers added context to your post", "People found it helpful, so it's now shown under your post"
	case TypeStoryNotePublished:
		return "Your note is live", "People found your context helpful. It's now shown under the post"
	case TypeStoryNoteDeclined:
		return "Your note isn't shown", "People didn't find your context helpful enough this time"
	}
	return "Notification", "You have a new notification"
}

// fcmClass maps one FCM error condition to the code logged for it and whether the device is pruned.
type fcmClass struct {
	code  string
	prune bool
	match func(error) bool
}

// fcmClasses is the classification table, first match wins. Only a token FCM says is dead is pruned
// UNREGISTERED and SENDER_ID_MISMATCH. INVALID_ARGUMENT is deliberately NOT pruned: it can mean a
// payload or project misconfiguration of ours, and pruning on it would silently delete every user's device.
var fcmClasses = []fcmClass{
	{"UNREGISTERED", true, messaging.IsUnregistered},
	{"SENDER_ID_MISMATCH", true, messaging.IsSenderIDMismatch},
	{"INVALID_ARGUMENT", false, messaging.IsInvalidArgument},
	{"QUOTA_EXCEEDED", false, messaging.IsQuotaExceeded},
	{"THIRD_PARTY_AUTH_ERROR", false, messaging.IsThirdPartyAuthError},
	{"PERMISSION_DENIED", false, errorutils.IsPermissionDenied},
	{"UNAUTHENTICATED", false, errorutils.IsUnauthenticated},
	{"UNAVAILABLE", false, messaging.IsUnavailable},
	{"INTERNAL", false, messaging.IsInternal},
}

// classifySendError returns the redacted code of an FCM send error ("UNKNOWN" when no class matches) and whether
// the device must be pruned. It is pure over the table so tests can inject predicates (the SDK's error type has no
// public constructor). The code is a fixed string: never err.Error(), which can echo the token.
func classifySendError(err error, classes []fcmClass) (code string, prune bool) {
	for _, c := range classes {
		if c.match(err) {
			return c.code, c.prune
		}
	}
	return "UNKNOWN", false
}

// PushError is a failed send that does not prune the device; Code is the redacted FCM error code.
type PushError struct{ Code string }

// Error implements error. It carries only the fixed code.
func (e *PushError) Error() string { return "notifications: fcm send failed: " + e.Code }

// FCMSender sends through Firebase Cloud Messaging with the Admin SDK (HTTP v1). The messaging client is created on
// first use so process start does no I/O; a failed creation is retried on the next send (never cached).
type FCMSender struct {
	newClient func(ctx context.Context) (*messaging.Client, error)
	mu        sync.Mutex
	client    *messaging.Client
	classes   []fcmClass
}

// messagingClient returns the cached client, creating it on first success. An error is returned, not stored, so a
// transient failure does not disable push for the life of the instance.
func (s *FCMSender) messagingClient(ctx context.Context) (*messaging.Client, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.client != nil {
		return s.client, nil
	}
	c, err := s.newClient(context.WithoutCancel(ctx))
	if err != nil {
		return nil, err
	}
	s.client = c
	return c, nil
}

// NewFCMSender builds the sender from the process's Firebase app.
func NewFCMSender(app *firebase.App) *FCMSender {
	return &FCMSender{newClient: app.Messaging, classes: fcmClasses}
}

var _ PushSender = (*FCMSender)(nil)

// buildMessage is the FCM message for one push.
//   - Direct messages (TypeMessage): high-priority Android + APNs ("high" / "10") + WebPush ("Urgency: high"),
//     dedicated "messages" Android channel, and per-conversation collapse ("conv:<conversationId>") so different chats
//     never overwrite each other.
//   - Silent messaging nudges (TypeMessageSync, TypeMessageRead): data-only (no visible Notification banner), high
//     priority on Android/Web, background content-available on APNs, collapsed per conversation.
//   - Other social types: normal priority, "social" channel, collapsed by notification type (N-2).
func buildMessage(token string, p Push) *messaging.Message {
	ttl := fcmTTL
	collapse := string(p.Type)
	if p.Type.pushOnly() && p.ConversationID != "" {
		switch p.Type {
		case TypeMessage:
			collapse = "conv:" + p.ConversationID
		case TypeMessageSync:
			collapse = "sync:" + p.ConversationID
		case TypeMessageRead:
			collapse = "read:" + p.ConversationID
		case TypeGroupMessage:
			collapse = "group:" + p.ConversationID
		case TypeGroupSync:
			collapse = "gsync:" + p.ConversationID
		}
	} else if p.Type.directSocial() {
		switch {
		case p.Type.needsPost() && p.PostID != "":
			collapse = "post:" + p.PostID
		case p.Type.needsBeacon() && p.BeaconID != "":
			collapse = "beacon:" + p.BeaconID
		case p.Type.needsCommunity() && p.CommunityID != "":
			collapse = "community:" + p.CommunityID
		}
	}
	if p.Type == TypeBadgeSync {
		return badgeSyncMessage(token, ttl)
	}
	if p.Type.silentPush() {
		return &messaging.Message{
			Token: token, //nolint:staticcheck // SA1019: the client stores the FCM registration token (getToken()), which Token addresses; Fid is the installation id, a different identifier
			Data:  map[string]string{"type": string(p.Type), "conversationId": p.ConversationID},
			Android: &messaging.AndroidConfig{
				Priority: "high", TTL: &ttl, CollapseKey: collapse,
			},
			APNS: &messaging.APNSConfig{
				Headers: map[string]string{
					"apns-push-type":   "background",
					"apns-priority":    "5",
					"apns-collapse-id": truncate(collapse, 64),
				},
				Payload: &messaging.APNSPayload{Aps: &messaging.Aps{ContentAvailable: true}},
			},
			Webpush: &messaging.WebpushConfig{
				Headers: map[string]string{"Urgency": "high", "TTL": "86400"},
			},
		}
	}
	if p.Type == TypeMessage && p.Platform == PlatformAndroid {
		// Android direct-message push is data-only so FirebaseMessaging.onBackgroundMessage always wakes to fetch,
		// decrypt via the local SecureVault + NativeCryptoEngine, and render a native MessagingStyle notification
		// (falling back to a generic "New message" alert if the vault is unavailable or offline).
		return &messaging.Message{
			Token: token, //nolint:staticcheck // SA1019: see buildMessage
			Data:  messagePushData(p),
			Android: &messaging.AndroidConfig{
				Priority: "high", TTL: &ttl, CollapseKey: collapse,
			},
		}
	}
	title, body := pushText(p.Type)
	notificationID, actorID := p.NotificationID, p.ActorID
	if p.PublicIDs {
		// FEATURE_PUBLIC_IDS on for the recipient: the actor is named by public id only. No public id = no actorId key
		// (the app falls back to the notifications tab or the post), and the row id's uid segment is swapped the same
		// way the edge swaps Notification.id, so the push and the listed row agree.
		notificationID = WireNotificationID(p.NotificationID, p.Type, p.ActorPublicID)
		actorID = ""
		if identity.ValidPublicID(p.ActorPublicID) {
			actorID = p.ActorPublicID
		}
	}
	data := map[string]string{"type": string(p.Type), "notificationId": notificationID, "postId": p.PostID, "actorId": actorID}
	switch {
	case p.Type.pushOnly():
		// A direct-message push names the conversation only: no actor id, no post, no notification id.
		data = messagePushData(p)
	case p.Type.needsBeacon():
		// A beacon push names the beacon instead of a post (R26); the app deep-links to it.
		data = map[string]string{"type": string(p.Type), "notificationId": notificationID, "beaconId": p.BeaconID, "actorId": actorID}
	case p.Type.needsCommunity():
		// A community push names the community instead of a post (no name, no text); the app deep-links to it.
		data = map[string]string{"type": string(p.Type), "notificationId": notificationID, "communityId": p.CommunityID, "actorId": actorID}
	}
	if p.Type.actorless() {
		// Names no one: its own row, and the post when it is about one (else the app opens the recipient's own profile).
		data = map[string]string{"type": string(p.Type), "notificationId": notificationID}
		if p.Type.needsPost() {
			data["postId"] = p.PostID
		}
	}
	if p.PublicIDs && actorID == "" {
		delete(data, "actorId")
	}
	androidPriority, channelID, apnsPriority := "normal", "social", "5"
	var apnsPayload *messaging.APNSPayload
	var webpush *messaging.WebpushConfig
	switch {
	case p.Type == TypeMessage || p.Type == TypeGroupMessage:
		androidPriority, channelID, apnsPriority = "high", "messages", "10"
		apnsPayload = &messaging.APNSPayload{
			Aps: &messaging.Aps{
				// The iOS extension decrypts one-to-one pushes only; a group push shows its generic text.
				MutableContent: p.Type == TypeMessage,
				ThreadID:       p.ConversationID,
			},
		}
		webpush = &messaging.WebpushConfig{
			Headers: map[string]string{"Urgency": "high", "TTL": "86400"},
		}
	case p.Type.directSocial():
		androidPriority, channelID, apnsPriority = "high", "social_direct", "10"
		webpush = &messaging.WebpushConfig{
			Headers: map[string]string{"Urgency": "high", "TTL": "86400"},
		}
	}
	if p.Badge != nil && p.Platform == PlatformIOS {
		// The app icon shows the unread rows the inbox would list (UnreadBadge, capped at UnreadBadgeCap).
		if apnsPayload == nil {
			apnsPayload = &messaging.APNSPayload{Aps: &messaging.Aps{}}
		}
		n := int(*p.Badge)
		apnsPayload.Aps.Badge = &n
	}
	return &messaging.Message{
		Token:        token, //nolint:staticcheck // SA1019: the client stores the FCM registration token (getToken()), which Token addresses; Fid is the installation id, a different identifier
		Notification: &messaging.Notification{Title: title, Body: body},
		Data:         data,
		Android: &messaging.AndroidConfig{
			Priority: androidPriority, TTL: &ttl, CollapseKey: collapse,
			Notification: &messaging.AndroidNotification{ChannelID: channelID, Tag: collapse},
		},
		APNS: &messaging.APNSConfig{
			Headers: map[string]string{"apns-priority": apnsPriority, "apns-collapse-id": truncate(collapse, 64)},
			Payload: apnsPayload,
		},
		Webpush: webpush,
	}
}

// Send implements PushSender. It returns ErrTokenUnregistered when FCM says the registration is dead.
func (s *FCMSender) Send(ctx context.Context, token string, p Push) error {
	client, err := s.messagingClient(ctx)
	if err != nil {
		return fmt.Errorf("notifications: fcm client: %w", err)
	}
	msg := buildMessage(token, p)
	if _, err := client.Send(ctx, msg); err != nil {
		code, prune := classifySendError(err, s.classes)
		if prune {
			return fmt.Errorf("%w: %s", ErrTokenUnregistered, code)
		}
		return &PushError{Code: code}
	}
	return nil
}

// badgeSyncMessage is TypeBadgeSync: the caller marked their notifications seen on another device. It names nothing.
// Android and the web get a normal-priority data-only message (the app clears its posted social notifications; no
// urgency, so no wake on a dozing phone just for this). iOS gets aps.badge 0 with content-available, as an alert-type
// push with no alert (APNs requires that type for a badge change), so the icon clears even with the app closed.
// One collapse key, so a burst of seen marks keeps only the newest.
func badgeSyncMessage(token string, ttl time.Duration) *messaging.Message {
	zero := 0
	return &messaging.Message{
		Token: token, //nolint:staticcheck // SA1019: see buildMessage
		Data:  map[string]string{"type": string(TypeBadgeSync), "badge": "0"},
		Android: &messaging.AndroidConfig{
			Priority: "normal", TTL: &ttl, CollapseKey: string(TypeBadgeSync),
		},
		APNS: &messaging.APNSConfig{
			Headers: map[string]string{
				"apns-push-type":   "alert",
				"apns-priority":    "5",
				"apns-collapse-id": string(TypeBadgeSync),
			},
			Payload: &messaging.APNSPayload{Aps: &messaging.Aps{Badge: &zero, ContentAvailable: true}},
		},
		Webpush: &messaging.WebpushConfig{
			Headers: map[string]string{"Urgency": "normal", "TTL": "86400"},
		},
	}
}

func truncate(s string, n int) string {
	if len(s) <= n {
		return s
	}
	return s[:n]
}

// invalidTokenCodes are the FCM error codes that mean "this is not a valid registration token of this project".
var invalidTokenCodes = map[string]bool{"INVALID_ARGUMENT": true, "UNREGISTERED": true, "SENDER_ID_MISMATCH": true}

// dryRunMessage is the smallest message FCM accepts for a dry run: it carries no user content and is never delivered.
func dryRunMessage(token string) *messaging.Message {
	return &messaging.Message{
		Token: token, //nolint:staticcheck // SA1019: see buildMessage
		Data:  map[string]string{"type": "validate"},
	}
}

var _ TokenValidator = (*FCMSender)(nil)

// Validate implements TokenValidator with an FCM dry-run send (validation only, free, nothing delivered). It
// returns ErrTokenInvalid for INVALID_ARGUMENT, UNREGISTERED and SENDER_ID_MISMATCH, a *PushError (fixed code, never
// the token) for any other failure, and nil when FCM accepts the token.
func (s *FCMSender) Validate(ctx context.Context, token string) error {
	client, err := s.messagingClient(ctx)
	if err != nil {
		return fmt.Errorf("notifications: fcm client: %w", err)
	}
	if _, err := client.SendDryRun(ctx, dryRunMessage(token)); err != nil {
		code, _ := classifySendError(err, s.classes)
		if invalidTokenCodes[code] {
			return fmt.Errorf("%w: %s", ErrTokenInvalid, code)
		}
		return &PushError{Code: code}
	}
	return nil
}

// NopValidator accepts every token (local dev and the emulator, where there is no FCM).
type NopValidator struct{}

// Validate implements TokenValidator.
func (NopValidator) Validate(context.Context, string) error { return nil }

var _ TokenValidator = NopValidator{}

// LogSender records pushes to the log instead of sending them: local dev has no FCM.
type LogSender struct{ Log *slog.Logger }

var _ PushSender = LogSender{}

// Send implements PushSender.
func (l LogSender) Send(ctx context.Context, token string, p Push) error {
	log := l.Log
	if log == nil {
		log = slog.Default()
	}
	// The row id embeds the actor's uid (follow_<actorUid>), so it is logged as row_hash, the pseudonym repo_firestore uses for rows.
	// It is the STORED id's hash: the wire id and the actor's public id are never logged.
	log.InfoContext(ctx, "notification_push_local", "type", string(p.Type), "row_hash", logger.HashUID(p.NotificationID), "token_hash", logger.HashUID(token))
	return nil
}
