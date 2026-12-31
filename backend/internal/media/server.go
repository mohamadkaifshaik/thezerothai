// server.go is the thin Connect handler for MediaService: extract the caller's uid, check FEATURE_MEDIA, convert
// proto <-> domain, call Service. No business logic and no Firestore here (handlers stay thin; errors are mapped to
// Connect codes by pkg/platform/mw.ErrorMapping).
package media

import (
	"context"
	"time"

	"connectrpc.com/connect"
	"google.golang.org/protobuf/types/known/timestamppb"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	mediav1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/media/v1"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/media/v1/mediav1connect"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

const (
	// createDeadline bounds CreateUpload (one transaction plus local signing).
	createDeadline = 8 * time.Second
	// finalizeDeadline bounds FinalizeUpload: up to 4 images, each 4 object reads, 2 Vision calls and 2 copies,
	// run concurrently; inside Cloud Run's 30 s request timeout. A GIF (one image) spends part of it before Vision (the slot wait, the object read,
	// the decode); the Vision calls get what is left and are not started under minVisionBudget (see screeningClaimTTL).
	finalizeDeadline = 20 * time.Second
)

// Server adapts Service to mediav1connect.MediaServiceHandler.
type Server struct {
	svc      Service
	flags    FlagChecker
	captions CaptionRecognizer
}

// NewServer builds the Connect handler. Use with mediav1connect.NewMediaServiceHandler.
func NewServer(svc Service, fc FlagChecker) *Server { return &Server{svc: svc, flags: fc} }

func (s *Server) WithVideoCaptions(recognizer CaptionRecognizer) *Server {
	s.captions = recognizer
	return s
}

var _ mediav1connect.MediaServiceHandler = (*Server)(nil)

// guard is the FEATURE_MEDIA check, before any other work (nothing is read).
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

// CreateUpload implements mediav1connect.MediaServiceHandler.
func (s *Server) CreateUpload(ctx context.Context, req *connect.Request[mediav1.CreateUploadRequest]) (*connect.Response[mediav1.CreateUploadResponse], error) {
	uid, err := s.guard(ctx)
	if err != nil {
		return nil, err
	}
	ctx, cancel := context.WithTimeout(ctx, createDeadline)
	defer cancel()
	m := req.Msg
	in := CreateUploadInput{IdempotencyKey: m.GetIdempotencyKey(), Purpose: purposeFromProto(m.GetPurpose())}
	if in.Purpose == PurposePost && req.Header().Get(ScheduledUploadHeader) == "1" {
		in.Purpose = PurposeScheduled
	}
	if err := s.guardGIF(ctx, uid, m.GetItems()); err != nil {
		return nil, err
	}
	if err := s.guardContentDisclosure(ctx, uid, m.GetItems()); err != nil {
		return nil, err
	}
	for _, it := range m.GetItems() {
		in.Items = append(in.Items, UploadItem{
			ContentType: it.GetContentType(), FullBytes: it.GetFullSizeBytes(), ThumbBytes: it.GetThumbSizeBytes(),
			Width: int(it.GetWidth()), Height: int(it.GetHeight()), FullMD5: it.GetFullMd5(), ThumbMD5: it.GetThumbMd5(),
			ThumbContentType: it.GetThumbContentType(),
			VideoLabels:      it.GetVideoLabels(),
			IsAIGenerated:    it.GetIsAiGenerated(),
			PartMD5s:         it.GetFullPartMd5S(),
			FullCRC32C:       it.GetFullCrc32C(),
		})
	}
	targets, err := s.svc.CreateUpload(ctx, uid, in)
	if err != nil {
		return nil, err
	}
	out := &mediav1.CreateUploadResponse{Targets: make([]*mediav1.UploadTarget, len(targets))}
	for i, t := range targets {
		pt := &mediav1.UploadTarget{MediaId: t.MediaID, Thumb: signedToProto(t.Thumb)}
		if len(t.Parts) == 0 {
			pt.Full = signedToProto(t.Full)
		}
		for _, p := range t.Parts {
			pt.FullParts = append(pt.FullParts, signedToProto(p))
		}
		out.Targets[i] = pt
	}
	resp := connect.NewResponse(out)
	if in.Purpose == PurposeScheduled {
		resp.Header().Set(ScheduledUploadHeader, "1")
	}
	return resp, nil
}

// FinalizeUpload implements mediav1connect.MediaServiceHandler.
func (s *Server) FinalizeUpload(ctx context.Context, req *connect.Request[mediav1.FinalizeUploadRequest]) (*connect.Response[mediav1.FinalizeUploadResponse], error) {
	uid, err := s.guard(ctx)
	if err != nil {
		return nil, err
	}
	// Cut off from the client: a phone that drops its connection must not waste a check that is already paid for, nor fail the
	// retry that joined this call. The retry finds the image READY. finalizeDeadline still ends the work.
	ctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), finalizeDeadline)
	defer cancel()
	m := req.Msg
	if err := idemKeyIssue(m.GetIdempotencyKey()); err != nil {
		return nil, err
	}
	items := make([]FinalizeItem, 0, len(m.GetItems()))
	for _, it := range m.GetItems() {
		items = append(items, FinalizeItem{MediaID: it.GetMediaId(), Blurhash: it.GetBlurhash()})
	}
	results, err := s.svc.FinalizeUpload(ctx, uid, items)
	if err != nil {
		return nil, err
	}
	out := &mediav1.FinalizeUploadResponse{Results: make([]*mediav1.MediaResult, len(results))}
	for i, r := range results {
		mr := &mediav1.MediaResult{MediaId: r.MediaID, Status: statusToProto(r.Status), RejectionReason: r.RejectionReason}
		if r.Ref != nil {
			mr.Media = RefToProto(*r.Ref)
		}
		out.Results[i] = mr
	}
	return connect.NewResponse(out), nil
}

// RefToProto converts a published image to common.v1.MediaRef (alt text is the caller's to set).
func RefToProto(r Ref) *commonv1.MediaRef {
	return &commonv1.MediaRef{
		MediaId: r.ID, Url: r.URL, ThumbUrl: r.ThumbURL,
		Width: int32(r.Width), Height: int32(r.Height), Blurhash: r.Blurhash, ContentType: r.ContentType, //nolint:gosec // validated <= MaxDimension (4096) at CreateUpload
		VideoLabels:   r.VideoLabels,
		IsAiGenerated: r.IsAIGenerated || (r.VideoLabels&VideoLabelAIGenerated) != 0,
	}
}

// guardContentDisclosure is the FEATURE_CONTENT_DISCLOSURE check on "made with AI", as the field or as a video's label.
func (s *Server) guardContentDisclosure(ctx context.Context, uid string, items []*mediav1.UploadItem) error {
	for _, it := range items {
		if !it.GetIsAiGenerated() && it.GetVideoLabels()&VideoLabelAIGenerated == 0 {
			continue
		}
		var enabled func(uid, name string) bool
		if s.flags != nil {
			enabled = s.flags.Enabled
		}
		if flags.Guard(ctx, enabled, uid, ContentDisclosureFlagName) != nil {
			return flags.DisabledError().WithMeta("feature", ContentDisclosureFlagName)
		}
		return nil
	}
	return nil
}

func signedToProto(p SignedPut) *mediav1.SignedUpload {
	return &mediav1.SignedUpload{Url: p.URL, Method: "PUT", Headers: p.Headers, ExpiresAt: timestamppb.New(p.ExpiresAt)}
}

func purposeFromProto(p mediav1.MediaPurpose) Purpose {
	switch p {
	case mediav1.MediaPurpose_MEDIA_PURPOSE_POST:
		return PurposePost
	case mediav1.MediaPurpose_MEDIA_PURPOSE_AVATAR:
		return PurposeAvatar
	case mediav1.MediaPurpose_MEDIA_PURPOSE_COMMUNITY_AVATAR:
		return PurposeCommunityAvatar
	case mediav1.MediaPurpose_MEDIA_PURPOSE_GROUP_AVATAR:
		return PurposeGroupAvatar
	default:
		return ""
	}
}

func statusToProto(s Status) mediav1.MediaStatus {
	switch s {
	case StatusPending:
		return mediav1.MediaStatus_MEDIA_STATUS_PENDING
	case StatusReady:
		return mediav1.MediaStatus_MEDIA_STATUS_READY
	case StatusReadyUnscreened:
		return mediav1.MediaStatus_MEDIA_STATUS_READY_UNSCREENED
	case StatusRejected:
		return mediav1.MediaStatus_MEDIA_STATUS_REJECTED
	default:
		return mediav1.MediaStatus_MEDIA_STATUS_UNSPECIFIED
	}
}

// guardGIF is the FEATURE_GIF check: an item with content_type image/gif needs gif on for the caller, on
// top of FEATURE_MEDIA. FEATURE_DISABLED with metadata feature=gif, before any Firestore access, signing or quota
// (nothing read or written). It runs before the purpose is validated, so a GIF with the flag off is FEATURE_DISABLED even
// for an AVATAR. A request without a GIF never touches the flag.
func (s *Server) guardGIF(ctx context.Context, uid string, items []*mediav1.UploadItem) error {
	isGIF := false
	for _, it := range items {
		if it.GetContentType() == ContentTypeGIF {
			isGIF = true
			break
		}
	}
	if !isGIF {
		return nil
	}
	if s.flags == nil || !s.flags.Enabled(uid, GifFlagName) {
		logger.SetRequestField(ctx, "feature", GifFlagName)
		return flags.DisabledError().WithMeta("feature", GifFlagName)
	}
	return nil
}
