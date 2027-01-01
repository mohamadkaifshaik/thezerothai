// server.go is the thin Connect handler for NotificationService: extract the caller's uid, check the
// FEATURE_NOTIFICATIONS flag, call Service, map the result. No business logic and no Firestore here.
package notifications

import (
	"context"
	"time"

	"connectrpc.com/connect"
	"google.golang.org/protobuf/proto"
	"google.golang.org/protobuf/types/known/timestamppb"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	notificationsv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/notifications/v1"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/notifications/v1/notificationsv1connect"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// rpcDeadline bounds every NotificationService call (<= 10 s).
const rpcDeadline = 5 * time.Second

// Server adapts Service to notificationsv1connect.NotificationServiceHandler.
type Server struct {
	notificationsv1connect.UnimplementedNotificationServiceHandler
	svc   Service
	flags FlagChecker
	// prefs serves GetNotificationPrefs and UpdateNotificationPrefs (WithPrefs); nil answers Unimplemented once the flags pass.
	prefs PrefsService
}

// ServerOption configures NewServer.
type ServerOption func(*Server)

// WithPrefs wires the service behind GetNotificationPrefs and UpdateNotificationPrefs (F6).
func WithPrefs(p PrefsService) ServerOption { return func(s *Server) { s.prefs = p } }

// NewServer builds the Connect handler. Use with notificationsv1connect.NewNotificationServiceHandler.
func NewServer(svc Service, fl FlagChecker, opts ...ServerOption) *Server {
	s := &Server{svc: svc, flags: fl}
	for _, o := range opts {
		o(s)
	}
	return s
}

var _ notificationsv1connect.NotificationServiceHandler = (*Server)(nil)

// guard is the flag check shared by every RPC: FAILED_PRECONDITION + FEATURE_DISABLED.
func (s *Server) guard(ctx context.Context) (string, error) {
	uid, ok := authn.UIDFromContext(ctx)
	if !ok || uid == "" {
		return "", apierr.New(connect.CodeUnauthenticated, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "unauthenticated")
	}
	var enabled func(uid, name string) bool
	if s.flags != nil {
		enabled = s.flags.Enabled
	}
	if err := flags.Guard(ctx, enabled, uid, FlagName); err != nil {
		return "", err
	}
	return uid, nil
}

// guardPrefs is the flag check of the two preference RPCs: FEATURE_NOTIFICATIONS first (guard), then
// FEATURE_NOTIFICATION_PREFS for the caller, answered FEATURE_DISABLED with metadata feature=notification_prefs.
func (s *Server) guardPrefs(ctx context.Context) (string, error) {
	uid, err := s.guard(ctx)
	if err != nil {
		return "", err
	}
	var enabled func(uid, name string) bool
	if s.flags != nil {
		enabled = s.flags.Enabled
	}
	if err := flags.Guard(ctx, enabled, uid, PrefsFlagName); err != nil {
		logger.SetRequestField(ctx, "feature", PrefsFlagName)
		return "", flags.DisabledError().WithMeta("feature", PrefsFlagName)
	}
	return uid, nil
}

// GetNotificationPrefs implements the RPC (F6).
func (s *Server) GetNotificationPrefs(ctx context.Context, req *connect.Request[notificationsv1.GetNotificationPrefsRequest]) (*connect.Response[notificationsv1.GetNotificationPrefsResponse], error) {
	uid, err := s.guardPrefs(ctx)
	if err != nil {
		return nil, err
	}
	if s.prefs == nil {
		return s.UnimplementedNotificationServiceHandler.GetNotificationPrefs(ctx, req)
	}
	ctx, cancel := context.WithTimeout(ctx, rpcDeadline)
	defer cancel()
	p, err := s.prefs.GetPrefs(ctx, uid)
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&notificationsv1.GetNotificationPrefsResponse{Prefs: PrefsToProto(p, time.Now())}), nil
}

// UpdateNotificationPrefs implements the RPC (F6).
func (s *Server) UpdateNotificationPrefs(ctx context.Context, req *connect.Request[notificationsv1.UpdateNotificationPrefsRequest]) (*connect.Response[notificationsv1.UpdateNotificationPrefsResponse], error) {
	uid, err := s.guardPrefs(ctx)
	if err != nil {
		return nil, err
	}
	if s.prefs == nil {
		return s.UnimplementedNotificationServiceHandler.UpdateNotificationPrefs(ctx, req)
	}
	if req.Msg.GetPrefs() == nil {
		return nil, apierr.Validation("prefs", "prefs is required")
	}
	ctx, cancel := context.WithTimeout(ctx, rpcDeadline)
	defer cancel()
	m := req.Msg.GetPrefs()
	if t := m.GetPausedUntil(); t != nil && !t.IsValid() {
		return nil, apierr.Validation("paused_until", "invalid timestamp")
	}
	switch m.GetDigestMode() {
	case notificationsv1.DigestMode_DIGEST_MODE_UNSPECIFIED, notificationsv1.DigestMode_DIGEST_MODE_OFF:
	case notificationsv1.DigestMode_DIGEST_MODE_DAILY, notificationsv1.DigestMode_DIGEST_MODE_WEEKLY:
		if s.flags == nil || !s.flags.Enabled(uid, EthicalEngagementFlagName) {
			return nil, flags.DisabledError().WithMeta("feature", EthicalEngagementFlagName)
		}
	default:
		return nil, apierr.Validation("digest_mode", "unknown cadence")
	}
	p, err := s.prefs.UpdatePrefs(ctx, uid, req.Msg.GetIdempotencyKey(), PrefsFromProto(m))
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&notificationsv1.UpdateNotificationPrefsResponse{Prefs: PrefsToProto(p, time.Now())}), nil
}

// PrefsToProto maps Prefs to its wire form at now: communities_push and quiet_hours are always set, paused_until only
// while the pause is in the future.
func PrefsToProto(p Prefs, now time.Time) *notificationsv1.NotificationPrefs {
	m := &notificationsv1.NotificationPrefs{
		PlansPush: p.Plans, MentionsRepliesPush: p.MentionsReplies, LikesRepostsPush: p.LikesReposts,
		FollowersPush: p.Followers, MessagesPush: p.Messages, CommunitiesPush: proto.Bool(p.Communities),
		QuietHours: &notificationsv1.QuietHours{
			Enabled: p.Quiet.Enabled, StartMinute: int32(p.Quiet.StartMinute), EndMinute: int32(p.Quiet.EndMinute), //nolint:gosec // 0-1439
			TimeZone: p.Quiet.Zone,
		},
		DigestMode: digestToProto(p.Digest),
	}
	if p.PausedUntil.After(now) {
		m.PausedUntil = timestamppb.New(p.PausedUntil)
	}
	return m
}

// PrefsFromProto maps the wire form to an update: the five original groups always, the later fields when set.
func PrefsFromProto(m *notificationsv1.NotificationPrefs) PrefsUpdate {
	u := PrefsUpdate{Prefs: Prefs{
		Plans: m.GetPlansPush(), MentionsReplies: m.GetMentionsRepliesPush(), LikesReposts: m.GetLikesRepostsPush(),
		Followers: m.GetFollowersPush(), Messages: m.GetMessagesPush(), Communities: true,
	}}
	if m.CommunitiesPush != nil {
		u.HasCommunities, u.Communities = true, m.GetCommunitiesPush()
	}
	if q := m.GetQuietHours(); q != nil {
		u.HasQuiet = true
		u.Quiet = QuietHours{Enabled: q.GetEnabled(), StartMinute: int(q.GetStartMinute()), EndMinute: int(q.GetEndMinute()), Zone: q.GetTimeZone()}
	}
	if t := m.GetPausedUntil(); t != nil {
		u.HasPause = true
		if t.IsValid() {
			u.PausedUntil = t.AsTime().UTC()
		}
	}
	if dm := m.GetDigestMode(); dm != notificationsv1.DigestMode_DIGEST_MODE_UNSPECIFIED {
		u.HasDigest = true
		u.Digest = digestFromProto(dm)
	}
	return u
}

func digestToProto(d DigestMode) notificationsv1.DigestMode {
	switch d {
	case DigestDaily:
		return notificationsv1.DigestMode_DIGEST_MODE_DAILY
	case DigestWeekly:
		return notificationsv1.DigestMode_DIGEST_MODE_WEEKLY
	default:
		return notificationsv1.DigestMode_DIGEST_MODE_OFF
	}
}

func digestFromProto(m notificationsv1.DigestMode) DigestMode {
	switch m {
	case notificationsv1.DigestMode_DIGEST_MODE_DAILY:
		return DigestDaily
	case notificationsv1.DigestMode_DIGEST_MODE_WEEKLY:
		return DigestWeekly
	default:
		return DigestOff
	}
}

// ListNotifications implements the RPC.
func (s *Server) ListNotifications(ctx context.Context, req *connect.Request[notificationsv1.ListNotificationsRequest]) (*connect.Response[notificationsv1.ListNotificationsResponse], error) {
	uid, err := s.guard(ctx)
	if err != nil {
		return nil, err
	}
	ctx, cancel := context.WithTimeout(ctx, rpcDeadline)
	defer cancel()
	m := req.Msg
	res, err := s.svc.List(ctx, uid, ListInput{PageSize: m.GetPageSize(), PageToken: m.GetPageToken(), SinceToken: m.GetSinceToken()})
	if err != nil {
		return nil, err
	}
	out := &notificationsv1.ListNotificationsResponse{
		Notifications: make([]*notificationsv1.Notification, 0, len(res.Notifications)),
		NextPageToken: res.NextPageToken, SinceToken: res.SinceToken, GapPageToken: res.GapPageToken,
	}
	for _, n := range res.Notifications {
		out.Notifications = append(out.Notifications, ToProto(n))
	}
	if !res.SeenAt.IsZero() {
		out.SeenAt = timestamppb.New(res.SeenAt)
	}
	return connect.NewResponse(out), nil
}

// MarkNotificationsSeen implements the RPC.
func (s *Server) MarkNotificationsSeen(ctx context.Context, req *connect.Request[notificationsv1.MarkNotificationsSeenRequest]) (*connect.Response[notificationsv1.MarkNotificationsSeenResponse], error) {
	uid, err := s.guard(ctx)
	if err != nil {
		return nil, err
	}
	ctx, cancel := context.WithTimeout(ctx, rpcDeadline)
	defer cancel()
	at, err := s.svc.MarkSeen(ctx, uid, req.Msg.GetIdempotencyKey())
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&notificationsv1.MarkNotificationsSeenResponse{SeenAt: timestamppb.New(at)}), nil
}

// RegisterDevice implements the RPC.
func (s *Server) RegisterDevice(ctx context.Context, req *connect.Request[notificationsv1.RegisterDeviceRequest]) (*connect.Response[notificationsv1.RegisterDeviceResponse], error) {
	uid, err := s.guard(ctx)
	if err != nil {
		return nil, err
	}
	ctx, cancel := context.WithTimeout(ctx, rpcDeadline)
	defer cancel()
	m := req.Msg
	err = s.svc.RegisterDevice(ctx, uid, DeviceInput{
		IdempotencyKey: m.GetIdempotencyKey(), DeviceID: m.GetDeviceId(), Token: m.GetFcmToken(), Platform: platformFromProto(m.GetPlatform()),
	})
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&notificationsv1.RegisterDeviceResponse{}), nil
}

// UnregisterDevice implements the RPC.
func (s *Server) UnregisterDevice(ctx context.Context, req *connect.Request[notificationsv1.UnregisterDeviceRequest]) (*connect.Response[notificationsv1.UnregisterDeviceResponse], error) {
	uid, err := s.guard(ctx)
	if err != nil {
		return nil, err
	}
	ctx, cancel := context.WithTimeout(ctx, rpcDeadline)
	defer cancel()
	if err := s.svc.UnregisterDevice(ctx, uid, req.Msg.GetIdempotencyKey(), req.Msg.GetDeviceId()); err != nil {
		return nil, err
	}
	return connect.NewResponse(&notificationsv1.UnregisterDeviceResponse{}), nil
}

func platformFromProto(p notificationsv1.DevicePlatform) Platform {
	switch p {
	case notificationsv1.DevicePlatform_DEVICE_PLATFORM_IOS:
		return PlatformIOS
	case notificationsv1.DevicePlatform_DEVICE_PLATFORM_ANDROID:
		return PlatformAndroid
	case notificationsv1.DevicePlatform_DEVICE_PLATFORM_WEB:
		return PlatformWeb
	}
	return ""
}

// TypeFromProto is the inverse of the wire mapping, for code outside the module that holds a wire Notification (the
// edge's notification-id rule, with WireNotificationID / NotificationIDActorSpan). "" for UNSPECIFIED, an unknown
// value and the push-only message type (never listed). Derived from typeToProto over allTypes, so the two cannot drift.
func TypeFromProto(p notificationsv1.NotificationType) Type {
	if p == notificationsv1.NotificationType_NOTIFICATION_TYPE_UNSPECIFIED {
		return ""
	}
	for _, t := range allTypes {
		if typeToProto(t) == p {
			return t
		}
	}
	return ""
}

func typeToProto(t Type) notificationsv1.NotificationType {
	switch t {
	case TypeFollow:
		return notificationsv1.NotificationType_NOTIFICATION_TYPE_FOLLOW
	case TypeMention:
		return notificationsv1.NotificationType_NOTIFICATION_TYPE_MENTION
	case TypeReply:
		return notificationsv1.NotificationType_NOTIFICATION_TYPE_REPLY
	case TypeLike:
		return notificationsv1.NotificationType_NOTIFICATION_TYPE_LIKE
	case TypeRepost:
		return notificationsv1.NotificationType_NOTIFICATION_TYPE_REPOST
	case TypeQuote:
		return notificationsv1.NotificationType_NOTIFICATION_TYPE_QUOTE
	case TypeFollowRequest:
		return notificationsv1.NotificationType_NOTIFICATION_TYPE_FOLLOW_REQUEST
	case TypeFollowAccepted:
		return notificationsv1.NotificationType_NOTIFICATION_TYPE_FOLLOW_ACCEPTED
	case TypeBeaconRequest:
		return notificationsv1.NotificationType_NOTIFICATION_TYPE_BEACON_REQUEST
	case TypeBeaconAccepted:
		return notificationsv1.NotificationType_NOTIFICATION_TYPE_BEACON_ACCEPTED
	case TypeBeaconCancelled:
		return notificationsv1.NotificationType_NOTIFICATION_TYPE_BEACON_CANCELLED
	case TypeBeaconUpdated:
		return notificationsv1.NotificationType_NOTIFICATION_TYPE_BEACON_UPDATED
	case TypeCommunityBanned:
		return notificationsv1.NotificationType_NOTIFICATION_TYPE_COMMUNITY_BANNED
	case TypeCommunityUnbanned:
		return notificationsv1.NotificationType_NOTIFICATION_TYPE_COMMUNITY_UNBANNED
	case TypeCommunityModeratorAdded:
		return notificationsv1.NotificationType_NOTIFICATION_TYPE_COMMUNITY_MODERATOR_ADDED
	case TypeCommunityModeratorRemoved:
		return notificationsv1.NotificationType_NOTIFICATION_TYPE_COMMUNITY_MODERATOR_REMOVED
	case TypeCommunityRemoved:
		return notificationsv1.NotificationType_NOTIFICATION_TYPE_COMMUNITY_REMOVED
	case TypeCommunityOwner:
		return notificationsv1.NotificationType_NOTIFICATION_TYPE_COMMUNITY_OWNER
	case TypeCommunityJoinRequest:
		return notificationsv1.NotificationType_NOTIFICATION_TYPE_COMMUNITY_JOIN_REQUEST
	case TypeCommunityJoinApproved:
		return notificationsv1.NotificationType_NOTIFICATION_TYPE_COMMUNITY_JOIN_APPROVED
	case TypeCommunityPostApproved:
		return notificationsv1.NotificationType_NOTIFICATION_TYPE_COMMUNITY_POST_APPROVED
	case TypeCommunityPostDeclined:
		return notificationsv1.NotificationType_NOTIFICATION_TYPE_COMMUNITY_POST_DECLINED
	case TypeStoryImpact:
		return notificationsv1.NotificationType_NOTIFICATION_TYPE_STORY_IMPACT_MILESTONE
	case TypeStoryContextOnPost:
		return notificationsv1.NotificationType_NOTIFICATION_TYPE_STORY_CONTEXT_ON_POST
	case TypeStoryNotePublished:
		return notificationsv1.NotificationType_NOTIFICATION_TYPE_STORY_NOTE_PUBLISHED
	case TypeStoryNoteDeclined:
		return notificationsv1.NotificationType_NOTIFICATION_TYPE_STORY_NOTE_DECLINED
	}
	return notificationsv1.NotificationType_NOTIFICATION_TYPE_UNSPECIFIED
}

// ToProto maps a domain Notification to its wire form. actor_count is max(ActorCount, len(ActorIDs)), at least 1:
// the max covers legacy rows whose stored count is 0 or below the ids (see visible), and List has already
// subtracted the hidden actors from ActorCount and pruned them from ActorIDs. An actorless row has no actor and count 0.
func ToProto(n Notification) *notificationsv1.Notification {
	count := max(n.ActorCount, len(n.ActorIDs))
	if count < 1 {
		count = 1
	}
	out := &notificationsv1.Notification{
		Id:   n.ID,
		Type: typeToProto(n.Type),
		Actor: &commonv1.AuthorSnapshot{
			UserId: n.Actor.UserID, Handle: n.Actor.Handle, DisplayName: n.Actor.DisplayName,
			AvatarUrl: n.Actor.AvatarURL, Verified: n.Actor.Verified,
		},
		ActorCount:  int32(count), //nolint:gosec // bounded by the row size
		PostId:      n.PostID,
		BeaconId:    n.BeaconID,
		CommunityId: n.CommunityID,
		CreatedAt:   timestamppb.New(n.CreatedAt),
		Actors:      liveActorsToProto(n.Actors),
		Milestone:   n.Milestone,
	}
	if n.Type.actorless() {
		out.Actor, out.ActorCount, out.Actors = nil, 0, nil
	}
	if !n.PreviousStartAt.IsZero() && !n.StartAt.IsZero() {
		out.PreviousStartAt, out.StartAt = timestamppb.New(n.PreviousStartAt), timestamppb.New(n.StartAt)
	}
	return out
}

// liveActorsToProto maps the read-time actors (List's hydration) to live AuthorSnapshots, is_private included.
func liveActorsToProto(as []LiveActor) []*commonv1.AuthorSnapshot {
	if len(as) == 0 {
		return nil
	}
	out := make([]*commonv1.AuthorSnapshot, len(as))
	for i, a := range as {
		out[i] = &commonv1.AuthorSnapshot{
			UserId: a.UserID, Handle: a.Handle, DisplayName: a.DisplayName,
			AvatarUrl: a.AvatarURL, Verified: a.Verified, IsPrivate: a.IsPrivate,
		}
	}
	return out
}
