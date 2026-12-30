package messaging

// Encrypted chat images and files (audit Phase 3.7, messages plan P2.3): signed PUT and GET URLs for ciphertext objects in the private chat-media
// bucket. The app encrypts each image under a fresh AES-256-GCM key that travels only inside the MLS message
// (MessageContent.media), so this service never sees a key or a plaintext byte. Objects are deleted by the bucket's
// 30-day lifecycle rule.

import (
	"context"
	"encoding/base64"
	"errors"
	"strings"
	"time"

	"connectrpc.com/connect"
	"google.golang.org/protobuf/types/known/timestamppb"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	messagingv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/idempotency"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// ChatMediaFlagName is the wire name of FEATURE_CHAT_MEDIA (checked after FlagName).
const ChatMediaFlagName = "chat_media"

// ChatFilesFlagName is the wire name of FEATURE_CHAT_FILES (checked after ChatMediaFlagName): uploads of more than one
// part, up to MaxChatFileBytes. The app offers files with it.
const ChatFilesFlagName = "chat_files"

// ChatVideoFlagName is the wire name of FEATURE_CHAT_VIDEO (checked after ChatMediaFlagName): uploads up to
// MaxChatVideoBytes. The app offers videos with it.
const ChatVideoFlagName = "chat_video"

// LocalVoiceTranscribeFlagName is the wire name of FEATURE_LOCAL_VOICE_TRANSCRIBE: the app turns voice messages into text
// on the device. No RPC checks it, because nothing of it reaches the server.
const LocalVoiceTranscribeFlagName = "local_voice_transcribe"

const (
	// MaxChatMediaBytes is the largest ciphertext of one part: the engine seals at most 1 MiB, plus its 28-byte nonce and
	// tag. A photo and a voice message are one part.
	MaxChatMediaBytes = 1<<20 + 28
	// MaxChatFileBytes is the largest ciphertext of a file (FEATURE_CHAT_FILES): 25 parts.
	MaxChatFileBytes = 25 * MaxChatMediaBytes
	// MaxChatVideoBytes is the largest ciphertext of a video (FEATURE_CHAT_VIDEO): 96 parts, the clip limit of posts. The
	// server cannot tell a video from a file: the size alone decides which flag it needs.
	MaxChatVideoBytes = 96 * MaxChatMediaBytes
	// ChatFileMiBPerDay is how much one caller may upload in objects over MaxChatMediaBytes a day (IST), in memory per
	// instance: storage is what they cost, so it is counted in MiB, begun ones whole.
	ChatFileMiBPerDay   = 1000
	limitChatFilesDaily = "chat_files_daily"
	// ChatMediaURLTTL is how long a signed URL works.
	ChatMediaURLTTL = 15 * time.Minute
	// ChatMediaRetention is the bucket lifecycle age (chat_media in infra/terraform/modules/media-buckets).
	ChatMediaRetention = 30 * 24 * time.Hour

	chatMediaContentType = "application/octet-stream"
	chatMediaPrefix      = "chat/"
	opChatMediaUpload    = "CreateChatMediaUpload"
	kindChatMediaUpload  = "chat_media_upload"
	kindChatMediaGet     = "chat_media_get"
)

// ChatMediaStore signs URLs for the chat-media bucket (objstore.Store).
type ChatMediaStore interface {
	SignedPutURL(ctx context.Context, object, contentType, md5b64 string, maxBytes int64, ttl time.Duration, now time.Time) (string, map[string]string, error)
	SignedMediaURL(ctx context.Context, object string, ttl time.Duration) (string, error)
	Delete(ctx context.Context, object string) error
}

var errChatMediaNotConfigured = errors.New("messaging: chat media is not configured")

// chatMediaGuard: "messaging" then "chat_media", before any read: per caller for an upload, and only not off for everyone
// for a download, which is a read of what somebody else could send.
func (s *service) chatMediaGuard(ctx context.Context, uid, kind string, class flagClass) error {
	if err := s.guard(ctx, uid, class); err != nil {
		return err
	}
	if err := s.guardClassFlag(ctx, uid, class, ChatMediaFlagName); err != nil {
		return err
	}
	logger.SetRequestField(ctx, fieldKind, kind)
	if s.d.ChatMedia == nil {
		return errChatMediaNotConfigured
	}
	return nil
}

// chatScope checks that exactly one of convID and gid is set and that the caller is in that encrypted chat. It answers
// the object-id prefix of the chat ("c/<id>/" or "g/<id>/"). One read (a conversation through the 60 s copy, or the
// group).
func (s *service) chatScope(ctx context.Context, uid, convID, gid string, class flagClass) (string, error) {
	switch {
	case (convID == "") == (gid == ""):
		return "", apierr.Validation("conversation_id", "exactly one of conversation_id and group_id is required")
	case convID != "":
		if !ValidID(convID) {
			return "", apierr.Validation("conversation_id", "conversation_id must be 32 lower-case hex characters")
		}
		conv, err := s.participantConv(ctx, opChatMediaUpload, uid, convID)
		if err != nil {
			return "", err
		}
		if !conv.encrypted() {
			return "", apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "this conversation is not end-to-end encrypted").
				WithMeta("reason", "not_encrypted")
		}
		return "c/" + convID + "/", nil
	default:
		if err := validGroupID(gid); err != nil {
			return "", err
		}
		if s.d.Groups == nil {
			return "", errors.New("messaging: group chats are not configured")
		}
		if err := s.groupGuard(ctx, uid, class); err != nil {
			return "", err
		}
		logger.SetRequestField(ctx, fieldGroupHash, logger.HashConversation(gid))
		g, err := s.memberGroup(ctx, uid, gid, false)
		if err != nil {
			return "", err
		}
		if g.Enc != groupEncMLS {
			return "", apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "this group is not end-to-end encrypted").
				WithMeta("reason", "not_encrypted")
		}
		return "g/" + gid + "/", nil
	}
}

// CreateChatMediaUpload implements the RPC.
func (s *service) CreateChatMediaUpload(ctx context.Context, uid string, req *messagingv1.CreateChatMediaUploadRequest) (*messagingv1.CreateChatMediaUploadResponse, error) {
	if err := s.chatMediaGuard(ctx, uid, kindChatMediaUpload, perCaller); err != nil {
		return nil, err
	}
	if err := authn.RequireVerifiedEmail(ctx, s.d.AllowAnonymous, "sending images"); err != nil {
		return nil, err
	}
	key := req.GetIdempotencyKey()
	if !idempotency.KeyFormatValid(key) {
		return nil, invalidKey()
	}
	size := req.GetSizeBytes()
	if size < 1 || size > MaxChatVideoBytes {
		return nil, apierr.Validation("size_bytes", "size_bytes must be 1-100665984")
	}
	if size > MaxChatMediaBytes {
		// A caller with chat_video may send anything up to its limit; one with chat_files up to that of a file.
		if err := s.guardClassFlag(ctx, uid, perCaller, ChatVideoFlagName); err != nil {
			if size > MaxChatFileBytes {
				return nil, err
			}
			if err := s.guardClassFlag(ctx, uid, perCaller, ChatFilesFlagName); err != nil {
				return nil, err
			}
		}
	}
	md5, err := base64.StdEncoding.DecodeString(req.GetContentMd5())
	if err != nil || len(md5) != 16 {
		return nil, apierr.Validation("content_md5", "content_md5 must be the base64 MD5 of the ciphertext")
	}
	prefix, err := s.chatScope(ctx, uid, req.GetConversationId(), req.GetGroupId(), perCaller)
	if err != nil {
		return nil, err
	}
	// After every other refusal, so a refused request costs nothing.
	if size > MaxChatMediaBytes && !s.chatFiles.AllowN(uid, (size+1<<20-1)>>20) {
		return nil, s.chatFiles.ExceededError(ctx, limitChatFilesDaily)
	}
	now := s.d.Now()
	objectID := prefix + keyDigest(uid, opChatMediaUpload, key)
	url, headers, err := s.d.ChatMedia.SignedPutURL(ctx, chatMediaPrefix+objectID, chatMediaContentType, req.GetContentMd5(), size, ChatMediaURLTTL, now)
	if err != nil {
		return nil, s.failure(ctx, opChatMediaUpload, uid, "", err)
	}
	return &messagingv1.CreateChatMediaUploadResponse{
		ObjectId: objectID, UploadUrl: url, UploadHeaders: headers,
		DeleteAfter: timestamppb.New(now.Add(ChatMediaRetention)),
	}, nil
}

// GetChatMediaDownload implements the RPC: the object id must be one of the named chat's.
func (s *service) GetChatMediaDownload(ctx context.Context, uid string, req *messagingv1.GetChatMediaDownloadRequest) (*messagingv1.GetChatMediaDownloadResponse, error) {
	if err := s.chatMediaGuard(ctx, uid, kindChatMediaGet, notGloballyOff); err != nil {
		return nil, err
	}
	prefix, err := s.chatScope(ctx, uid, req.GetConversationId(), req.GetGroupId(), notGloballyOff)
	if err != nil {
		return nil, err
	}
	objectID := req.GetObjectId()
	rest, ok := strings.CutPrefix(objectID, prefix)
	if !ok || !ValidID(rest) {
		return nil, notFound()
	}
	url, err := s.d.ChatMedia.SignedMediaURL(ctx, chatMediaPrefix+objectID, ChatMediaURLTTL)
	if err != nil {
		return nil, s.failure(ctx, kindChatMediaGet, uid, "", err)
	}
	return &messagingv1.GetChatMediaDownloadResponse{Url: url}, nil
}
