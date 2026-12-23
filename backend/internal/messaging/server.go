// server.go is the thin Connect handler for MessagingService: caller uid, deadline, Service, error mapping. The flag
// check lives in the service layer (service.go), so a later split of the module keeps it; no business logic and no
// Firestore here.
package messaging

import (
	"context"
	"time"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	messagingv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1/messagingv1connect"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/clientinfo"
)

// rpcDeadline bounds one messaging call (<= 10 s).
const rpcDeadline = 8 * time.Second

// Server adapts Service to messagingv1connect.MessagingServiceHandler. It embeds no Unimplemented handler: every
// procedure of the service is implemented here, and a new one fails the build until it is.
type Server struct {
	svc   Service
	floor ClientFloor
}

// ServerOption configures NewServer.
type ServerOption func(*Server)

// WithClientFloor wires the app version floor (plan 6 section 3.1): a build below it gets FEATURE_DISABLED
// feature=messaging update_required=true from every RPC, before the flag check and any read. Nil, or floors of 0, change
// nothing.
func WithClientFloor(f ClientFloor) ServerOption { return func(s *Server) { s.floor = f } }

// NewServer builds the Connect handler. Use with messagingv1connect.NewMessagingServiceHandler.
func NewServer(svc Service, opts ...ServerOption) *Server {
	s := &Server{svc: svc}
	for _, o := range opts {
		o(s)
	}
	return s
}

var _ messagingv1connect.MessagingServiceHandler = (*Server)(nil)

// call is the shared RPC shell: caller uid, the app version floor, deadline, the service method.
func call[Req, Resp any](ctx context.Context, floor ClientFloor, req *connect.Request[Req], fn func(context.Context, string, *Req) (*Resp, error)) (*connect.Response[Resp], error) {
	uid, ok := authn.UIDFromContext(ctx)
	if !ok || uid == "" {
		return nil, apierr.New(connect.CodeUnauthenticated, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "unauthenticated")
	}
	if floor != nil && floor.BelowFloor(ctx) {
		return nil, clientinfo.UpdateRequired(ctx, clientinfo.FeatureMessaging)
	}
	ctx, cancel := context.WithTimeout(ctx, rpcDeadline)
	defer cancel()
	resp, err := fn(ctx, uid, req.Msg)
	if err != nil {
		return nil, err // apierr errors (FEATURE_DISABLED, NOT_FOUND, VALIDATION, ...) are converted by the error middleware
	}
	return connect.NewResponse(resp), nil
}

// SendMessage implements the RPC; the rules are Service.Send.
func (s *Server) SendMessage(ctx context.Context, req *connect.Request[messagingv1.SendMessageRequest]) (*connect.Response[messagingv1.SendMessageResponse], error) {
	return call(ctx, s.floor, req, s.svc.Send)
}

// CheckPostShare implements the RPC; the rules are Service.CheckPostShare.
func (s *Server) CheckPostShare(ctx context.Context, req *connect.Request[messagingv1.CheckPostShareRequest]) (*connect.Response[messagingv1.CheckPostShareResponse], error) {
	return call(ctx, s.floor, req, s.svc.CheckPostShare)
}

// ListConversations implements the RPC; the rules are Service.ListConversations.
func (s *Server) ListConversations(ctx context.Context, req *connect.Request[messagingv1.ListConversationsRequest]) (*connect.Response[messagingv1.ListConversationsResponse], error) {
	return call(ctx, s.floor, req, s.svc.ListConversations)
}

// ListMessages implements the RPC; the rules are Service.ListMessages.
func (s *Server) ListMessages(ctx context.Context, req *connect.Request[messagingv1.ListMessagesRequest]) (*connect.Response[messagingv1.ListMessagesResponse], error) {
	return call(ctx, s.floor, req, s.svc.ListMessages)
}

// MarkConversationRead implements the RPC; the rules are Service.MarkRead.
func (s *Server) MarkConversationRead(ctx context.Context, req *connect.Request[messagingv1.MarkConversationReadRequest]) (*connect.Response[messagingv1.MarkConversationReadResponse], error) {
	return call(ctx, s.floor, req, s.svc.MarkRead)
}

// AcceptMessageRequest implements the RPC; the rules are Service.Accept.
func (s *Server) AcceptMessageRequest(ctx context.Context, req *connect.Request[messagingv1.AcceptMessageRequestRequest]) (*connect.Response[messagingv1.AcceptMessageRequestResponse], error) {
	return call(ctx, s.floor, req, s.svc.Accept)
}

// DeleteConversation implements the RPC; the rules are Service.Delete.
func (s *Server) DeleteConversation(ctx context.Context, req *connect.Request[messagingv1.DeleteConversationRequest]) (*connect.Response[messagingv1.DeleteConversationResponse], error) {
	return call(ctx, s.floor, req, s.svc.Delete)
}

// ListMessageSuggestions implements the RPC; the rules are Service.ListSuggestions.
func (s *Server) ListMessageSuggestions(ctx context.Context, req *connect.Request[messagingv1.ListMessageSuggestionsRequest]) (*connect.Response[messagingv1.ListMessageSuggestionsResponse], error) {
	return call(ctx, s.floor, req, s.svc.ListSuggestions)
}

// CommitConversation implements the RPC; the rules (flag per caller, verified email, the reset cap) are Service.Commit.
func (s *Server) CommitConversation(ctx context.Context, req *connect.Request[messagingv1.CommitConversationRequest]) (*connect.Response[messagingv1.CommitConversationResponse], error) {
	return call(ctx, s.floor, req, s.svc.Commit)
}

// ListConversationCommits implements the RPC; the rules are Service.ListCommits.
func (s *Server) ListConversationCommits(ctx context.Context, req *connect.Request[messagingv1.ListConversationCommitsRequest]) (*connect.Response[messagingv1.ListConversationCommitsResponse], error) {
	return call(ctx, s.floor, req, s.svc.ListCommits)
}

// ListEpochMessages implements the RPC; the rules are Service.ListEpochMessages.
func (s *Server) ListEpochMessages(ctx context.Context, req *connect.Request[messagingv1.ListEpochMessagesRequest]) (*connect.Response[messagingv1.ListEpochMessagesResponse], error) {
	return call(ctx, s.floor, req, s.svc.ListEpochMessages)
}

// ListWelcomes implements the RPC; the rules are Service.ListWelcomes.
func (s *Server) ListWelcomes(ctx context.Context, req *connect.Request[messagingv1.ListWelcomesRequest]) (*connect.Response[messagingv1.ListWelcomesResponse], error) {
	return call(ctx, s.floor, req, s.svc.ListWelcomes)
}

// AckWelcomes implements the RPC; the rules are Service.AckWelcomes.
func (s *Server) AckWelcomes(ctx context.Context, req *connect.Request[messagingv1.AckWelcomesRequest]) (*connect.Response[messagingv1.AckWelcomesResponse], error) {
	return call(ctx, s.floor, req, s.svc.AckWelcomes)
}

// ListMessageTombstones implements the RPC; the rules are Service.ListMessageTombstones.
func (s *Server) ListMessageTombstones(ctx context.Context, req *connect.Request[messagingv1.ListMessageTombstonesRequest]) (*connect.Response[messagingv1.ListMessageTombstonesResponse], error) {
	return call(ctx, s.floor, req, s.svc.ListMessageTombstones)
}

// TombstoneOwnMessage implements the RPC; the rules are Service.TombstoneOwnMessage.
func (s *Server) TombstoneOwnMessage(ctx context.Context, req *connect.Request[messagingv1.TombstoneOwnMessageRequest]) (*connect.Response[messagingv1.TombstoneOwnMessageResponse], error) {
	return call(ctx, s.floor, req, s.svc.TombstoneOwnMessage)
}

// CreateRealtimeTicket implements the RPC; the rules are Service.CreateRealtimeTicket.
func (s *Server) CreateRealtimeTicket(ctx context.Context, req *connect.Request[messagingv1.CreateRealtimeTicketRequest]) (*connect.Response[messagingv1.CreateRealtimeTicketResponse], error) {
	return call(ctx, s.floor, req, s.svc.CreateRealtimeTicket)
}

// EditMessage implements the RPC; the rules are Service.EditMessage.
func (s *Server) EditMessage(ctx context.Context, req *connect.Request[messagingv1.EditMessageRequest]) (*connect.Response[messagingv1.EditMessageResponse], error) {
	return call(ctx, s.floor, req, s.svc.EditMessage)
}

// SetMessageTimer implements the RPC; the rules are Service.SetMessageTimer.
func (s *Server) SetMessageTimer(ctx context.Context, req *connect.Request[messagingv1.SetMessageTimerRequest]) (*connect.Response[messagingv1.SetMessageTimerResponse], error) {
	return call(ctx, s.floor, req, s.svc.SetMessageTimer)
}

// CreateGroup implements the RPC; the rules are Service.CreateGroup (groups_service.go, groups_read.go).
func (s *Server) CreateGroup(ctx context.Context, req *connect.Request[messagingv1.CreateGroupRequest]) (*connect.Response[messagingv1.CreateGroupResponse], error) {
	return call(ctx, s.floor, req, s.svc.CreateGroup)
}

// GetGroup implements the RPC; the rules are Service.GetGroup (groups_service.go, groups_read.go).
func (s *Server) GetGroup(ctx context.Context, req *connect.Request[messagingv1.GetGroupRequest]) (*connect.Response[messagingv1.GetGroupResponse], error) {
	return call(ctx, s.floor, req, s.svc.GetGroup)
}

// ListGroups implements the RPC; the rules are Service.ListGroups (groups_service.go, groups_read.go).
func (s *Server) ListGroups(ctx context.Context, req *connect.Request[messagingv1.ListGroupsRequest]) (*connect.Response[messagingv1.ListGroupsResponse], error) {
	return call(ctx, s.floor, req, s.svc.ListGroups)
}

// RenameGroup implements the RPC; the rules are Service.RenameGroup (groups_service.go, groups_read.go).
func (s *Server) RenameGroup(ctx context.Context, req *connect.Request[messagingv1.RenameGroupRequest]) (*connect.Response[messagingv1.RenameGroupResponse], error) {
	return call(ctx, s.floor, req, s.svc.RenameGroup)
}

// AddGroupMembers implements the RPC; the rules are Service.AddGroupMembers (groups_service.go, groups_read.go).
func (s *Server) AddGroupMembers(ctx context.Context, req *connect.Request[messagingv1.AddGroupMembersRequest]) (*connect.Response[messagingv1.AddGroupMembersResponse], error) {
	return call(ctx, s.floor, req, s.svc.AddGroupMembers)
}

// RemoveGroupMember implements the RPC; the rules are Service.RemoveGroupMember (groups_service.go, groups_read.go).
func (s *Server) RemoveGroupMember(ctx context.Context, req *connect.Request[messagingv1.RemoveGroupMemberRequest]) (*connect.Response[messagingv1.RemoveGroupMemberResponse], error) {
	return call(ctx, s.floor, req, s.svc.RemoveGroupMember)
}

// SetGroupAdmin implements the RPC; the rules are Service.SetGroupAdmin (groups_service.go, groups_read.go).
func (s *Server) SetGroupAdmin(ctx context.Context, req *connect.Request[messagingv1.SetGroupAdminRequest]) (*connect.Response[messagingv1.SetGroupAdminResponse], error) {
	return call(ctx, s.floor, req, s.svc.SetGroupAdmin)
}

// SendGroupMessage implements the RPC; the rules are Service.SendGroupMessage (groups_service.go, groups_read.go).
func (s *Server) SendGroupMessage(ctx context.Context, req *connect.Request[messagingv1.SendGroupMessageRequest]) (*connect.Response[messagingv1.SendGroupMessageResponse], error) {
	return call(ctx, s.floor, req, s.svc.SendGroupMessage)
}

// ListGroupMessages implements the RPC; the rules are Service.ListGroupMessages (groups_service.go, groups_read.go).
func (s *Server) ListGroupMessages(ctx context.Context, req *connect.Request[messagingv1.ListGroupMessagesRequest]) (*connect.Response[messagingv1.ListGroupMessagesResponse], error) {
	return call(ctx, s.floor, req, s.svc.ListGroupMessages)
}

// MarkGroupRead implements the RPC; the rules are Service.MarkGroupRead (groups_service.go, groups_read.go).
func (s *Server) MarkGroupRead(ctx context.Context, req *connect.Request[messagingv1.MarkGroupReadRequest]) (*connect.Response[messagingv1.MarkGroupReadResponse], error) {
	return call(ctx, s.floor, req, s.svc.MarkGroupRead)
}

// EditGroupMessage implements the RPC; the rules are Service.EditGroupMessage (groups_service.go, groups_read.go).
func (s *Server) EditGroupMessage(ctx context.Context, req *connect.Request[messagingv1.EditGroupMessageRequest]) (*connect.Response[messagingv1.EditGroupMessageResponse], error) {
	return call(ctx, s.floor, req, s.svc.EditGroupMessage)
}

// UnsendGroupMessage implements the RPC; the rules are Service.UnsendGroupMessage (groups_service.go, groups_read.go).
func (s *Server) UnsendGroupMessage(ctx context.Context, req *connect.Request[messagingv1.UnsendGroupMessageRequest]) (*connect.Response[messagingv1.UnsendGroupMessageResponse], error) {
	return call(ctx, s.floor, req, s.svc.UnsendGroupMessage)
}

// CommitGroup implements the RPC; the rules are Service.CommitGroup (groups_sync.go).
func (s *Server) CommitGroup(ctx context.Context, req *connect.Request[messagingv1.CommitGroupRequest]) (*connect.Response[messagingv1.CommitGroupResponse], error) {
	return call(ctx, s.floor, req, s.svc.CommitGroup)
}

// ListGroupCommits implements the RPC; the rules are Service.ListGroupCommits (groups_sync.go).
func (s *Server) ListGroupCommits(ctx context.Context, req *connect.Request[messagingv1.ListGroupCommitsRequest]) (*connect.Response[messagingv1.ListGroupCommitsResponse], error) {
	return call(ctx, s.floor, req, s.svc.ListGroupCommits)
}

// ListGroupWelcomes implements the RPC; the rules are Service.ListGroupWelcomes (groups_sync.go).
func (s *Server) ListGroupWelcomes(ctx context.Context, req *connect.Request[messagingv1.ListGroupWelcomesRequest]) (*connect.Response[messagingv1.ListGroupWelcomesResponse], error) {
	return call(ctx, s.floor, req, s.svc.ListGroupWelcomes)
}

// AckGroupWelcomes implements the RPC; the rules are Service.AckGroupWelcomes (groups_sync.go).
func (s *Server) AckGroupWelcomes(ctx context.Context, req *connect.Request[messagingv1.AckGroupWelcomesRequest]) (*connect.Response[messagingv1.AckGroupWelcomesResponse], error) {
	return call(ctx, s.floor, req, s.svc.AckGroupWelcomes)
}

// RejoinGroup implements the RPC; the rules are Service.RejoinGroup (groups_rejoin.go).
func (s *Server) RejoinGroup(ctx context.Context, req *connect.Request[messagingv1.RejoinGroupRequest]) (*connect.Response[messagingv1.RejoinGroupResponse], error) {
	return call(ctx, s.floor, req, s.svc.RejoinGroup)
}

// ResetGroupEncryption implements the RPC; the rules are Service.ResetGroupEncryption (groups_repair.go).
func (s *Server) ResetGroupEncryption(ctx context.Context, req *connect.Request[messagingv1.ResetGroupEncryptionRequest]) (*connect.Response[messagingv1.ResetGroupEncryptionResponse], error) {
	return call(ctx, s.floor, req, s.svc.ResetGroupEncryption)
}

// UpdateGroupSettings implements the RPC; the rules are Service.UpdateGroupSettings (groups_settings.go).
func (s *Server) UpdateGroupSettings(ctx context.Context, req *connect.Request[messagingv1.UpdateGroupSettingsRequest]) (*connect.Response[messagingv1.UpdateGroupSettingsResponse], error) {
	return call(ctx, s.floor, req, s.svc.UpdateGroupSettings)
}

// UpdateChatSettings implements the RPC; the rules are Service.UpdateChatSettings (chat_settings.go).
func (s *Server) UpdateChatSettings(ctx context.Context, req *connect.Request[messagingv1.UpdateChatSettingsRequest]) (*connect.Response[messagingv1.UpdateChatSettingsResponse], error) {
	return call(ctx, s.floor, req, s.svc.UpdateChatSettings)
}

// CreateChatMediaUpload implements the RPC; the rules are Service.CreateChatMediaUpload (chat_media.go).
func (s *Server) CreateChatMediaUpload(ctx context.Context, req *connect.Request[messagingv1.CreateChatMediaUploadRequest]) (*connect.Response[messagingv1.CreateChatMediaUploadResponse], error) {
	return call(ctx, s.floor, req, s.svc.CreateChatMediaUpload)
}

// GetChatMediaDownload implements the RPC; the rules are Service.GetChatMediaDownload (chat_media.go).
func (s *Server) GetChatMediaDownload(ctx context.Context, req *connect.Request[messagingv1.GetChatMediaDownloadRequest]) (*connect.Response[messagingv1.GetChatMediaDownloadResponse], error) {
	return call(ctx, s.floor, req, s.svc.GetChatMediaDownload)
}

// CreateArchiveUpload implements the RPC; the rules are Service.CreateArchiveUpload (archives.go).
func (s *Server) CreateArchiveUpload(ctx context.Context, req *connect.Request[messagingv1.CreateArchiveUploadRequest]) (*connect.Response[messagingv1.CreateArchiveUploadResponse], error) {
	return call(ctx, s.floor, req, s.svc.CreateArchiveUpload)
}

// OfferArchive implements the RPC; the rules are Service.OfferArchive (archives.go).
func (s *Server) OfferArchive(ctx context.Context, req *connect.Request[messagingv1.OfferArchiveRequest]) (*connect.Response[messagingv1.OfferArchiveResponse], error) {
	return call(ctx, s.floor, req, s.svc.OfferArchive)
}

// ListArchives implements the RPC; the rules are Service.ListArchives (archives.go).
func (s *Server) ListArchives(ctx context.Context, req *connect.Request[messagingv1.ListArchivesRequest]) (*connect.Response[messagingv1.ListArchivesResponse], error) {
	return call(ctx, s.floor, req, s.svc.ListArchives)
}

// GetArchiveDownload implements the RPC; the rules are Service.GetArchiveDownload (archives.go).
func (s *Server) GetArchiveDownload(ctx context.Context, req *connect.Request[messagingv1.GetArchiveDownloadRequest]) (*connect.Response[messagingv1.GetArchiveDownloadResponse], error) {
	return call(ctx, s.floor, req, s.svc.GetArchiveDownload)
}

// DeleteArchive implements the RPC; the rules are Service.DeleteArchive (archives.go).
func (s *Server) DeleteArchive(ctx context.Context, req *connect.Request[messagingv1.DeleteArchiveRequest]) (*connect.Response[messagingv1.DeleteArchiveResponse], error) {
	return call(ctx, s.floor, req, s.svc.DeleteArchive)
}

// PutBackup implements the RPC; the rules are Service.PutBackup (archives.go).
func (s *Server) PutBackup(ctx context.Context, req *connect.Request[messagingv1.PutBackupRequest]) (*connect.Response[messagingv1.PutBackupResponse], error) {
	return call(ctx, s.floor, req, s.svc.PutBackup)
}

// ListBackups implements the RPC; the rules are Service.ListBackups (archives.go).
func (s *Server) ListBackups(ctx context.Context, req *connect.Request[messagingv1.ListBackupsRequest]) (*connect.Response[messagingv1.ListBackupsResponse], error) {
	return call(ctx, s.floor, req, s.svc.ListBackups)
}
