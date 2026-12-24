// enforcement_server.go holds the enforcement RPCs: the subject's GetMyEnforcements and SubmitAppeal on
// ModerationService, and the staff EnforceAccount, ListAppeals and ResolveAppeal on ModerationAdminService.
package moderation

import (
	"context"
	"errors"
	"log/slog"
	"strings"
	"time"
	"unicode"

	"connectrpc.com/connect"
	"golang.org/x/text/unicode/norm"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	moderationv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/moderation/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/idempotency"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// EnforcementStore is the storage of the subject RPCs (FirestoreRepo implements it).
type EnforcementStore interface {
	MyEnforcements(ctx context.Context, uid string) ([]Enforcement, error)
	SubmitAppeal(ctx context.Context, uid, id, text, key string, now time.Time) (Enforcement, error)
}

// StaffEnforcementStore is the storage of the staff RPCs (FirestoreRepo implements it).
type StaffEnforcementStore interface {
	EnforceAccount(ctx context.Context, actor Actor, p EnforceParams) (Enforcement, bool, error)
	ListAppeals(ctx context.Context, pageSize int, token string) (AppealPage, error)
	ResolveAppeal(ctx context.Context, actor Actor, id string, d AppealDecision, note string, now time.Time) (Enforcement, error)
}

var (
	_ EnforcementStore      = (*FirestoreRepo)(nil)
	_ StaffEnforcementStore = (*FirestoreRepo)(nil)
)

// WithEnforcements gives the server the subject RPCs' storage (nil leaves them an internal error) and returns it.
func (s *Server) WithEnforcements(e EnforcementStore, now func() time.Time) *Server {
	if now == nil {
		now = time.Now
	}
	s.enf, s.now = e, now
	return s
}

func callerUID(ctx context.Context) (string, error) {
	uid, ok := authn.UIDFromContext(ctx)
	if !ok || uid == "" {
		return "", apierr.New(connect.CodeUnauthenticated, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "unauthenticated")
	}
	return uid, nil
}

func enforcementNotFound() *apierr.Error {
	return apierr.New(connect.CodeNotFound, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "enforcement not found")
}

// GetMyEnforcements implements the handler.
func (s *Server) GetMyEnforcements(ctx context.Context, _ *connect.Request[moderationv1.GetMyEnforcementsRequest]) (*connect.Response[moderationv1.GetMyEnforcementsResponse], error) {
	uid, err := callerUID(ctx)
	if err != nil {
		return nil, err
	}
	if s.enf == nil {
		return nil, apierr.New(connect.CodeInternal, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "internal error")
	}
	ctx, cancel := context.WithTimeout(ctx, reportDeadline)
	defer cancel()
	es, err := s.enf.MyEnforcements(ctx, uid)
	if err != nil {
		return nil, logger.RedactErr(err, uid)
	}
	now := s.now()
	out := &moderationv1.GetMyEnforcementsResponse{}
	for _, e := range es {
		out.Enforcements = append(out.Enforcements, enforcementToProto(e, now))
	}
	return connect.NewResponse(out), nil
}

// normalizeAppeal is NFC, trim, 1..MaxAppealLen code points, no control characters other than LF.
func normalizeAppeal(raw string) (string, error) {
	t := strings.TrimSpace(norm.NFC.String(raw))
	n := 0
	for _, r := range t {
		n++
		if (unicode.IsControl(r) && r != '\n') || isBidiControl(r) {
			return "", apierr.Validation("text", "the appeal contains characters that are not allowed")
		}
	}
	if n == 0 || n > MaxAppealLen {
		return "", apierr.Validation("text", "write 1 to 1000 characters")
	}
	return t, nil
}

// SubmitAppeal implements the handler.
func (s *Server) SubmitAppeal(ctx context.Context, req *connect.Request[moderationv1.SubmitAppealRequest]) (*connect.Response[moderationv1.SubmitAppealResponse], error) {
	uid, err := callerUID(ctx)
	if err != nil {
		return nil, err
	}
	m := req.Msg
	if !caseIDRe.MatchString(m.GetEnforcementId()) {
		return nil, enforcementNotFound()
	}
	if !idempotency.KeyFormatValid(m.GetIdempotencyKey()) {
		return nil, apierr.Validation("idempotency_key", "idempotency_key must be 16-64 characters of [A-Za-z0-9_-]")
	}
	text, err := normalizeAppeal(m.GetText())
	if err != nil {
		return nil, err
	}
	if s.enf == nil {
		return nil, apierr.New(connect.CodeInternal, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "internal error")
	}
	ctx, cancel := context.WithTimeout(ctx, reportDeadline)
	defer cancel()
	now := s.now()
	e, err := s.enf.SubmitAppeal(ctx, uid, m.GetEnforcementId(), text, m.GetIdempotencyKey(), now)
	switch {
	case errors.Is(err, ErrEnforcementNotFound):
		return nil, enforcementNotFound()
	case errors.Is(err, ErrAppealState):
		return nil, conflict(connect.CodeFailedPrecondition, "state", "this decision was already appealed or is no longer in effect")
	case err != nil:
		return nil, logger.RedactErr(err, uid)
	}
	slog.InfoContext(ctx, "moderation_appeal_submitted", "kind", string(e.Kind))
	return connect.NewResponse(&moderationv1.SubmitAppealResponse{Enforcement: enforcementToProto(e, now)}), nil
}

// EnforceAccount implements the admin handler.
func (s *AdminServer) EnforceAccount(ctx context.Context, req *connect.Request[moderationv1.EnforceAccountRequest]) (*connect.Response[moderationv1.EnforceAccountResponse], error) {
	a, err := s.staffDecision(ctx, PermEnforceAccount)
	if err != nil {
		return nil, err
	}
	m := req.Msg
	if err := validCaseID(m.GetCaseId()); err != nil {
		return nil, err
	}
	kind := enforcementKindFromProto(m.GetKind())
	if !ConsoleKind(kind) {
		return nil, apierr.Validation("kind", "choose a warning, a restriction, a disqualification or a temporary suspension")
	}
	days := int(m.GetDurationDays())
	if !ValidDuration(kind, days) {
		return nil, apierr.Validation("duration_days", "choose one of the offered durations")
	}
	if !ruleCodeRe.MatchString(m.GetRuleCode()) {
		return nil, apierr.Validation("rule_code", "rule_code must be 1-64 of A-Z, 0-9 and _")
	}
	if !idempotency.KeyFormatValid(m.GetIdempotencyKey()) {
		return nil, apierr.Validation("idempotency_key", "idempotency_key must be 16-64 characters of [A-Za-z0-9_-]")
	}
	note, err := normalizeNote(m.GetNote())
	if err != nil {
		return nil, err
	}
	message, err := normalizeText("message_to_author", m.GetMessageToAuthor())
	if err != nil {
		return nil, err
	}
	if s.d.Enforcements == nil {
		return nil, apierr.New(connect.CodeInternal, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "internal error")
	}
	ctx, cancel := context.WithTimeout(ctx, adminDeadline)
	defer cancel()
	now := s.d.Now()
	e, replay, err := s.d.Enforcements.EnforceAccount(ctx, a, EnforceParams{CaseID: m.GetCaseId(), Kind: kind, Days: days, RuleCode: m.GetRuleCode(),
		Note: note, Message: message, IdempotencyKey: m.GetIdempotencyKey(), Now: now})
	if err != nil {
		return nil, mapEnforcementErr(err, a.UID)
	}
	// The moderation_decisions log metric counts these by line and kind. Enums only, no ids.
	slog.InfoContext(ctx, "moderation_enforcement_issued", "kind", string(kind), "days", days, "replay", replay)
	return connect.NewResponse(&moderationv1.EnforceAccountResponse{Enforcement: staffEnforcementToProto(e, now)}), nil
}

// ListAppeals implements the admin handler.
func (s *AdminServer) ListAppeals(ctx context.Context, req *connect.Request[moderationv1.ListAppealsRequest]) (*connect.Response[moderationv1.ListAppealsResponse], error) {
	a, err := s.staff(ctx, PermEnforceAccount)
	if err != nil {
		return nil, err
	}
	if s.d.Enforcements == nil {
		return nil, apierr.New(connect.CodeInternal, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "internal error")
	}
	ctx, cancel := context.WithTimeout(ctx, adminDeadline)
	defer cancel()
	page, err := s.d.Enforcements.ListAppeals(ctx, int(req.Msg.GetPageSize()), req.Msg.GetPageToken())
	if err != nil {
		return nil, mapEnforcementErr(err, a.UID)
	}
	now := s.d.Now()
	out := &moderationv1.ListAppealsResponse{NextPageToken: page.Next}
	for _, e := range page.Appeals {
		out.Appeals = append(out.Appeals, staffEnforcementToProto(e, now))
	}
	return connect.NewResponse(out), nil
}

// ResolveAppeal implements the admin handler.
func (s *AdminServer) ResolveAppeal(ctx context.Context, req *connect.Request[moderationv1.ResolveAppealRequest]) (*connect.Response[moderationv1.ResolveAppealResponse], error) {
	a, err := s.staffDecision(ctx, PermEnforceAccount)
	if err != nil {
		return nil, err
	}
	m := req.Msg
	if !caseIDRe.MatchString(m.GetEnforcementId()) {
		return nil, apierr.Validation("enforcement_id", "enforcement_id must be a 32-character id")
	}
	var d AppealDecision
	switch m.GetDecision() {
	case moderationv1.AppealDecision_APPEAL_DECISION_UPHOLD:
		d = AppealUphold
	case moderationv1.AppealDecision_APPEAL_DECISION_OVERTURN:
		d = AppealOverturn
	default:
		return nil, apierr.Validation("decision", "choose uphold or overturn")
	}
	note, err := normalizeNote(m.GetNote())
	if err != nil {
		return nil, err
	}
	if s.d.Enforcements == nil {
		return nil, apierr.New(connect.CodeInternal, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "internal error")
	}
	ctx, cancel := context.WithTimeout(ctx, adminDeadline)
	defer cancel()
	now := s.d.Now()
	e, err := s.d.Enforcements.ResolveAppeal(ctx, a, m.GetEnforcementId(), d, note, now)
	if err != nil {
		return nil, mapEnforcementErr(err, a.UID)
	}
	// Overturn rate and appeal turnaround (moderation_decisions; latency_s from the appeal to the decision).
	slog.InfoContext(ctx, "moderation_appeal_decided", "kind", string(e.Kind), "decision", string(d),
		"latency_s", int64(now.Sub(e.AppealedAt).Seconds()))
	return connect.NewResponse(&moderationv1.ResolveAppealResponse{Enforcement: staffEnforcementToProto(e, now)}), nil
}

// mapEnforcementErr turns an enforcement store error into the wire error.
func mapEnforcementErr(err error, uid string) error {
	switch {
	case errors.Is(err, ErrEnforcementNotFound):
		return enforcementNotFound()
	case errors.Is(err, ErrAppealState):
		return conflict(connect.CodeFailedPrecondition, "state", "the appeal is not pending or was decided the other way")
	case errors.Is(err, ErrOwnDecision):
		return apierr.New(connect.CodePermissionDenied, commonv1.ErrorReason_ERROR_REASON_FORBIDDEN, "another moderator must decide this")
	case errors.Is(err, ErrBanNeedsOperator):
		return conflict(connect.CodeFailedPrecondition, "state", "a ban is lifted with opsctl unsuspend-user, which also closes its appeal")
	case errors.Is(err, ErrNoSubject):
		return conflict(connect.CodeFailedPrecondition, "state", "this case has no account to act on")
	}
	return mapCaseErr(err, uid)
}

// --- conversions ---

// historyToProto is the account's earlier decisions as caller sees them: other moderators are not named.
func historyToProto(hs []HistoryEntry, caller string) []*moderationv1.AccountHistoryEntry {
	out := make([]*moderationv1.AccountHistoryEntry, 0, len(hs))
	for _, h := range hs {
		p := &moderationv1.AccountHistoryEntry{RuleCode: h.RuleCode, DecidedAt: ts(h.DecidedAt), DecidedByYou: h.DecidedBy == caller,
			ExpiresAt: ts(h.ExpiresAt), CaseId: h.CaseID}
		if h.Kind != "" {
			p.EnforcementKind, p.AppealState = enforcementKindToProto(h.Kind), appealStateToProto(h.Appeal)
		}
		out = append(out, p)
	}
	return out
}

var enforcementKinds = map[moderationv1.EnforcementKind]EnforcementKind{
	moderationv1.EnforcementKind_ENFORCEMENT_KIND_WARN:                   EnforceWarn,
	moderationv1.EnforcementKind_ENFORCEMENT_KIND_RESTRICT_POSTING:       EnforceRestrictPosting,
	moderationv1.EnforcementKind_ENFORCEMENT_KIND_RESTRICT_MESSAGING:     EnforceRestrictMessaging,
	moderationv1.EnforcementKind_ENFORCEMENT_KIND_LEADERBOARD_DISQUALIFY: EnforceLeaderboard,
	moderationv1.EnforcementKind_ENFORCEMENT_KIND_SUSPEND_TEMPORARY:      EnforceSuspendTemporary,
	moderationv1.EnforcementKind_ENFORCEMENT_KIND_BAN:                    EnforceBan,
}

func enforcementKindFromProto(k moderationv1.EnforcementKind) EnforcementKind {
	return enforcementKinds[k]
}

func enforcementKindToProto(k EnforcementKind) moderationv1.EnforcementKind {
	for p, d := range enforcementKinds {
		if d == k {
			return p
		}
	}
	return moderationv1.EnforcementKind_ENFORCEMENT_KIND_UNSPECIFIED
}

func appealStateToProto(a AppealState) moderationv1.AppealState {
	switch a {
	case AppealNone:
		return moderationv1.AppealState_APPEAL_STATE_NONE
	case AppealPending:
		return moderationv1.AppealState_APPEAL_STATE_PENDING
	case AppealUpheld:
		return moderationv1.AppealState_APPEAL_STATE_UPHELD
	case AppealOverturned:
		return moderationv1.AppealState_APPEAL_STATE_OVERTURNED
	}
	return moderationv1.AppealState_APPEAL_STATE_UNSPECIFIED
}

// enforcementToProto is the subject's view: the message written to them, but no note, no moderator, no case.
func enforcementToProto(e Enforcement, now time.Time) *moderationv1.Enforcement {
	out := &moderationv1.Enforcement{EnforcementId: e.ID, Kind: enforcementKindToProto(e.Kind), RuleCode: e.RuleCode,
		CreatedAt: ts(e.CreatedAt), ExpiresAt: ts(e.ExpiresAt), Active: e.Active(now), AppealState: appealStateToProto(e.Appeal),
		AppealDecidedAt: ts(e.DecidedAt), Message: e.Message}
	if e.TargetType != "" {
		out.TargetType, out.ContentId = targetTypeToProto(e.TargetType), e.TargetID
	}
	return out
}

func staffEnforcementToProto(e Enforcement, now time.Time) *moderationv1.StaffEnforcement {
	return &moderationv1.StaffEnforcement{Enforcement: enforcementToProto(e, now), UserId: e.UID, IssuedBy: e.IssuedBy, CaseId: e.CaseID,
		Note: e.Note, AppealText: e.AppealText, AppealedAt: ts(e.AppealedAt)}
}
