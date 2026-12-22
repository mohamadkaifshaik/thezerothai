// server.go is the thin Connect handler for ModerationService: caller uid, the FEATURE_REPORTS flag, enum
// conversion, Service. No business logic and no Firestore here (project rule: handlers stay thin).
package moderation

import (
	"context"
	"time"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	moderationv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/moderation/v1"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/moderation/v1/moderationv1connect"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/riskhash"
)

// FlagChecker is the minimal seam the handler needs from pkg/platform/flags.Registry.
type FlagChecker interface {
	Enabled(uid, name string) bool
}

// reportDeadline bounds one ReportContent call (<= 10 s).
const reportDeadline = 8 * time.Second

// Server adapts Service to moderationv1connect.ModerationServiceHandler.
type Server struct {
	moderationv1connect.UnimplementedModerationServiceHandler
	svc   Service
	flags FlagChecker
	// enf serves GetMyEnforcements and SubmitAppeal (WithEnforcements).
	enf    EnforcementStore
	hasher *riskhash.Hasher
	now    func() time.Time
}

// WithRiskHasher attaches a keyed HMAC hasher for Phase 2 report clustering (FEATURE_REPORT_INTEGRITY).
func (s *Server) WithRiskHasher(h *riskhash.Hasher) *Server {
	s.hasher = h
	return s
}

// NewServer builds the Connect handler. Use with moderationv1connect.NewModerationServiceHandler.
func NewServer(svc Service, fc FlagChecker) *Server {
	return &Server{svc: svc, flags: fc, now: time.Now}
}

var _ moderationv1connect.ModerationServiceHandler = (*Server)(nil)

// ReportContent is behind FEATURE_REPORTS (FAILED_PRECONDITION + FEATURE_DISABLED, before any read, when off). A MESSAGE report
// also needs FEATURE_MESSAGING not globally off, and a LIST report FEATURE_LISTS and a COMMUNITY report FEATURE_COMMUNITIES (guardNotGloballyOff, feature=messaging, lists or communities). What each target reads
// is on Service.Report; a MESSAGE report also writes the evidence child holding the message text.
func (s *Server) ReportContent(ctx context.Context, req *connect.Request[moderationv1.ReportContentRequest]) (*connect.Response[moderationv1.ReportContentResponse], error) {
	uid, ok := authn.UIDFromContext(ctx)
	if !ok || uid == "" {
		return nil, apierr.New(connect.CodeUnauthenticated, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "unauthenticated")
	}
	var enabled func(string, string) bool
	if s.flags != nil {
		enabled = s.flags.Enabled
	}
	if err := flags.Guard(ctx, enabled, uid, FlagName); err != nil {
		return nil, err
	}
	m := req.Msg
	targetType := targetTypeFromProto(m.GetTargetType())
	switch targetType {
	case TargetMessage, TargetGroupMessage, TargetList, TargetCommunity, TargetBeacon:
		// Before any work, so the exhausted-quota fast path never runs for a switched-off feature.
		if err := s.guardNotGloballyOff(ctx, uid, secondFlag(targetType)); err != nil {
			return nil, err
		}
	}
	if !riskhash.ValidDeviceToken(m.GetDeviceToken()) {
		return nil, apierr.Validation("device_token", "device_token must be at most 128 printable characters")
	}
	integrityOn := s.flags != nil && s.flags.Enabled(uid, ReportIntegrityFlagName)
	var devHash, subHash string
	if integrityOn && s.hasher != nil {
		scope := CaseID(targetType, m.GetTargetId())
		devHash = s.hasher.Device(scope, m.GetDeviceToken())
		subHash = s.hasher.Subnet(scope, req.Header())
	}
	ctx, cancel := context.WithTimeout(ctx, reportDeadline)
	defer cancel()
	res, err := s.svc.Report(ctx, uid, ReportInput{
		IdempotencyKey:   m.GetIdempotencyKey(),
		TargetType:       targetType,
		TargetID:         m.GetTargetId(),
		Reason:           reasonFromProto(m.GetReason()),
		Note:             m.GetNote(),
		MessagePayload:   m.GetMessagePayload(),
		MessageEdits:     messageEditsFromProto(m.GetMessageEdits()),
		DeviceHash:       devHash,
		SubnetHash:       subHash,
		IntegrityEnabled: integrityOn,
	})
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&moderationv1.ReportContentResponse{ReportId: res.ReportID, AlreadyReported: res.AlreadyReported}), nil
}

func messageEditsFromProto(edits []*moderationv1.ReportedMessageEdit) []MessageEditInput {
	var out []MessageEditInput
	for _, e := range edits {
		out = append(out, MessageEditInput{MessageID: e.GetMessageId(), Payload: e.GetPayload()})
	}
	return out
}

// secondFlag is the feature a MESSAGE, LIST, COMMUNITY or BEACON report needs besides `reports`.
func secondFlag(t TargetType) string {
	switch t {
	case TargetList:
		return ListsFlagName
	case TargetCommunity:
		return CommunitiesFlagName
	case TargetBeacon:
		return BeaconsFlagName
	case TargetGroupMessage:
		return GroupsFlagName
	}
	return MessagingFlagName
}

// guardNotGloballyOff is the second flag gate of a MESSAGE report and of a LIST report: the
// feature (messaging or lists) only has to be not
// globally off, so a user dropped from the allowlist or percent bucket can still report what they received. A checker
// without GloballyOff (posts.GloballyOffChecker) gets the stricter per-caller answer. Disabled is FAILED_PRECONDITION +
// FEATURE_DISABLED with metadata feature=messaging, before any read.
func (s *Server) guardNotGloballyOff(ctx context.Context, uid, feature string) error {
	on := s.flags != nil && s.flags.Enabled(uid, feature)
	if g, ok := s.flags.(posts.GloballyOffChecker); ok {
		on = !g.GloballyOff(feature)
	}
	if on {
		return nil
	}
	logger.SetRequestField(ctx, "feature_disabled", true)
	logger.SetRequestField(ctx, "outcome", "rejected:feature_disabled")
	logger.SetRequestField(ctx, "feature", feature)
	return flags.DisabledError().WithMeta("feature", feature)
}

func targetTypeFromProto(t moderationv1.ReportTargetType) TargetType {
	switch t {
	case moderationv1.ReportTargetType_REPORT_TARGET_TYPE_POST:
		return TargetPost
	case moderationv1.ReportTargetType_REPORT_TARGET_TYPE_ACCOUNT:
		return TargetAccount
	case moderationv1.ReportTargetType_REPORT_TARGET_TYPE_MESSAGE:
		return TargetMessage
	case moderationv1.ReportTargetType_REPORT_TARGET_TYPE_LIST:
		return TargetList
	case moderationv1.ReportTargetType_REPORT_TARGET_TYPE_COMMUNITY:
		return TargetCommunity
	case moderationv1.ReportTargetType_REPORT_TARGET_TYPE_BEACON:
		return TargetBeacon
	case moderationv1.ReportTargetType_REPORT_TARGET_TYPE_GROUP_MESSAGE:
		return TargetGroupMessage
	}
	return ""
}

func reasonFromProto(r moderationv1.ReportReason) Reason {
	switch r {
	case moderationv1.ReportReason_REPORT_REASON_SPAM:
		return ReasonSpam
	case moderationv1.ReportReason_REPORT_REASON_HARASSMENT:
		return ReasonHarassment
	case moderationv1.ReportReason_REPORT_REASON_HATE:
		return ReasonHate
	case moderationv1.ReportReason_REPORT_REASON_VIOLENCE:
		return ReasonViolence
	case moderationv1.ReportReason_REPORT_REASON_SEXUAL:
		return ReasonSexual
	case moderationv1.ReportReason_REPORT_REASON_SELF_HARM:
		return ReasonSelfHarm
	case moderationv1.ReportReason_REPORT_REASON_ILLEGAL:
		return ReasonIllegal
	case moderationv1.ReportReason_REPORT_REASON_IMPERSONATION:
		return ReasonImpersonation
	case moderationv1.ReportReason_REPORT_REASON_CHILD_SAFETY:
		return ReasonChildSafety
	case moderationv1.ReportReason_REPORT_REASON_SCAM:
		return ReasonScam
	case moderationv1.ReportReason_REPORT_REASON_CREDIBLE_THREAT:
		return ReasonCredibleThreat
	case moderationv1.ReportReason_REPORT_REASON_PRIVACY:
		return ReasonPrivacy
	case moderationv1.ReportReason_REPORT_REASON_OTHER:
		return ReasonOther
	}
	return ""
}
