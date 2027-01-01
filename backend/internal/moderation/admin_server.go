// admin_server.go is the Connect handler of ModerationAdminService (the moderation console). Every RPC reads the
// caller's staff role server-side first and refuses before any other lookup; the case transitions re-read the role
// inside their own transaction, so a role revoked mid-request cannot finish a write.
package moderation

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"math"
	"regexp"
	"time"

	"connectrpc.com/connect"
	"golang.org/x/sync/errgroup"
	"google.golang.org/protobuf/types/known/timestamppb"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	moderationv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/moderation/v1"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/moderation/v1/moderationv1connect"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/idempotency"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// CaseStore is the storage the admin server needs (FirestoreRepo implements it).
type CaseStore interface {
	ListCases(ctx context.Context, f CaseFilter, pageSize int, token string) (CasePage, error)
	GetCase(ctx context.Context, id string) (CaseDetail, error)
	ClaimCase(ctx context.Context, actor Actor, id string, expected int64, now time.Time) (Case, error)
	ReleaseCase(ctx context.Context, actor Actor, id string, expected int64, now time.Time) (Case, error)
	ResolveCase(ctx context.Context, actor Actor, p ResolveCaseParams) (ResolveCaseResult, error)
	AccountHistory(ctx context.Context, c Case) ([]HistoryEntry, error)
}

var _ CaseStore = (*FirestoreRepo)(nil)

// PostTakedown is posts.Moderator's Takedown: idempotent (nothing written when already TAKEN_DOWN).
type PostTakedown interface {
	Takedown(ctx context.Context, postID string, now time.Time) (posts.ModerationResult, error)
}

// PostLockdown is an optional seam (implemented by posts.FirestoreRepo) to place or lift content lockdown.
type PostLockdown interface {
	SetPostLockdown(ctx context.Context, postID string, locked bool, reason string, expiresAt time.Time) error
}

// PostCopyCleanup is posts.Cleanup: after a takedown, other users' reposts of the post are removed and quote embeds
// tombstoned (both idempotent, paged).
type PostCopyCleanup interface {
	RemoveReposts(ctx context.Context, postID string, exists bool, limit int) (int, bool, error)
	TombstoneQuotes(ctx context.Context, postID string, limit int) (int, bool, error)
}

// StoryAnswers is stories.Lifecycle: a taken-down post that was the full story of another one leaves that story, or the
// other post would go on saying that readers added context nobody can read.
type StoryAnswers interface {
	AnswerDeleted(ctx context.Context, postID string) (int, error)
}

// AdminDeps is everything NewAdminServer needs.
type AdminDeps struct {
	Staff   StaffStore
	Cases   CaseStore
	Audit   AuditLog
	Posts   PostTakedown
	Cleanup PostCopyCleanup
	// Answers is optional.
	Answers StoryAnswers
	// Enforcements serves EnforceAccount, ListAppeals and ResolveAppeal.
	Enforcements StaffEnforcementStore
	// ReauthMaxAge is how recent the staff member's sign-in (the ID token's auth_time) must be for a decision:
	// ResolveCase, EnforceAccount and ResolveAppeal (config.StaffReauthMaxAge, accounts audit P2-6). Zero refuses every
	// decision, so a wiring mistake fails closed. Reads, ClaimCase and ReleaseCase are not gated.
	ReauthMaxAge time.Duration
	Now          func() time.Time
}

// cleanupPages bounds the copy cleanup one ResolveCase runs; a post with more copies is finished by
// `opsctl takedown-post`, which is idempotent.
const cleanupPages = 5

// reporterOutcomeConcurrency bounds the reporters' transactions one ResolveCase runs at a time (one per report, at most 50).
const reporterOutcomeConcurrency = 8

// AdminServer adapts the case store to moderationv1connect.ModerationAdminServiceHandler.
type AdminServer struct {
	moderationv1connect.UnimplementedModerationAdminServiceHandler
	d AdminDeps
}

var _ moderationv1connect.ModerationAdminServiceHandler = (*AdminServer)(nil)

// NewAdminServer builds the handler.
func NewAdminServer(d AdminDeps) *AdminServer {
	if d.Now == nil {
		d.Now = time.Now
	}
	return &AdminServer{d: d}
}

// adminDeadline bounds one admin call.
const adminDeadline = 8 * time.Second

var (
	caseIDRe   = regexp.MustCompile(`^[0-9a-f]{32}$`)
	ruleCodeRe = regexp.MustCompile(`^[A-Z0-9_]{1,64}$`)
)

func forbidden() *apierr.Error {
	return apierr.New(connect.CodePermissionDenied, commonv1.ErrorReason_ERROR_REASON_FORBIDDEN, "moderation staff only")
}

// conflict is MODERATION_CONFLICT with metadata["conflict"] = kind (changed: reload and retry; claimed: another
// moderator holds it; state: not in a state that allows this), so the console can say which.
func conflict(code connect.Code, kind, msg string) *apierr.Error {
	return apierr.New(code, commonv1.ErrorReason_ERROR_REASON_MODERATION_CONFLICT, msg).WithMeta("conflict", kind)
}

// i32 converts a count that is bounded far below 2^31 (reports per case, reasons) for the wire, saturating.
func i32(n int) int32 {
	if n > math.MaxInt32 {
		return math.MaxInt32
	}
	if n < 0 {
		return 0
	}
	return int32(n)
}

// staff reads the caller's role and checks perm: the gate in front of every RPC.
func (s *AdminServer) staff(ctx context.Context, perm Permission) (Actor, error) {
	uid, ok := authn.UIDFromContext(ctx)
	if !ok || uid == "" {
		return Actor{}, apierr.New(connect.CodeUnauthenticated, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "unauthenticated")
	}
	role, err := s.d.Staff.StaffRole(ctx, uid)
	if err != nil {
		return Actor{}, logger.RedactErr(fmt.Errorf("moderation: staff role: %w", err), uid)
	}
	a := StaffActor(uid, role)
	if err := Authorize(a, perm); err != nil {
		logger.SetRequestField(ctx, fieldOutcome, "rejected:not_staff")
		return Actor{}, forbidden()
	}
	return a, nil
}

// staffDecision is staff plus the recent sign-in check for the console's decisions: a stolen staff session (a refresh
// token keeps the original auth_time) cannot resolve cases, enforce or decide appeals once ReauthMaxAge has passed. A
// caller who is not staff still gets forbidden first, so the gate tells nobody else anything.
func (s *AdminServer) staffDecision(ctx context.Context, perm Permission) (Actor, error) {
	a, err := s.staff(ctx, perm)
	if err != nil {
		return Actor{}, err
	}
	if err := authn.RequireRecentSignIn(ctx, s.d.ReauthMaxAge, s.d.Now()); err != nil {
		logger.SetRequestField(ctx, fieldOutcome, "rejected:reauth_required")
		return Actor{}, err
	}
	return a, nil
}

// mapCaseErr turns a case store error into the wire error.
func mapCaseErr(err error, uid string) error {
	switch {
	case err == nil:
		return nil
	case errors.Is(err, ErrNotStaff):
		return forbidden()
	case errors.Is(err, ErrCaseNotFound):
		return apierr.New(connect.CodeNotFound, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "case not found")
	case errors.Is(err, ErrCaseVersion):
		return conflict(connect.CodeAborted, "changed", "the case changed; reload it")
	case errors.Is(err, ErrCaseClaimed):
		return conflict(connect.CodeFailedPrecondition, "claimed", "another moderator is reviewing this case")
	case errors.Is(err, ErrCaseState):
		return conflict(connect.CodeFailedPrecondition, "state", "the case is not in review by you")
	case errors.Is(err, ErrBadPageToken):
		return apierr.Validation("page_token", "invalid page token")
	}
	var ae *apierr.Error
	if errors.As(err, &ae) {
		return ae
	}
	return logger.RedactErr(err, uid)
}

func validCaseID(id string) error {
	if !caseIDRe.MatchString(id) {
		return apierr.Validation("case_id", "case_id must be a 32-character case id")
	}
	return nil
}

// GetStaffRole implements the handler: never an error for a signed-in caller.
func (s *AdminServer) GetStaffRole(ctx context.Context, _ *connect.Request[moderationv1.GetStaffRoleRequest]) (*connect.Response[moderationv1.GetStaffRoleResponse], error) {
	uid, ok := authn.UIDFromContext(ctx)
	if !ok || uid == "" {
		return nil, apierr.New(connect.CodeUnauthenticated, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "unauthenticated")
	}
	role, err := s.d.Staff.StaffRole(ctx, uid)
	if err != nil {
		return nil, logger.RedactErr(fmt.Errorf("moderation: staff role: %w", err), uid)
	}
	return connect.NewResponse(&moderationv1.GetStaffRoleResponse{Role: staffRoleToProto(role)}), nil
}

// ListCases implements the handler.
func (s *AdminServer) ListCases(ctx context.Context, req *connect.Request[moderationv1.ListCasesRequest]) (*connect.Response[moderationv1.ListCasesResponse], error) {
	a, err := s.staff(ctx, PermReadReports)
	if err != nil {
		return nil, err
	}
	m := req.Msg
	st := caseStateFromProto(m.GetState())
	if st == "" {
		return nil, apierr.Validation("state", "state is required")
	}
	f := CaseFilter{State: st, Severity: severityFromProto(m.GetSeverity())}
	if m.GetTargetType() != moderationv1.ReportTargetType_REPORT_TARGET_TYPE_UNSPECIFIED {
		if f.TargetType = targetTypeFromProto(m.GetTargetType()); f.TargetType == "" {
			return nil, apierr.Validation("target_type", "unknown target_type")
		}
	}
	if m.GetSeverity() != moderationv1.CaseSeverity_CASE_SEVERITY_UNSPECIFIED && f.Severity == "" {
		return nil, apierr.Validation("severity", "unknown severity")
	}
	ctx, cancel := context.WithTimeout(ctx, adminDeadline)
	defer cancel()
	page, err := s.d.Cases.ListCases(ctx, f, int(m.GetPageSize()), m.GetPageToken())
	if err != nil {
		return nil, mapCaseErr(err, a.UID)
	}
	out := &moderationv1.ListCasesResponse{NextPageToken: page.Next}
	now := s.d.Now()
	for _, c := range page.Cases {
		out.Cases = append(out.Cases, caseToProto(c, now))
	}
	return connect.NewResponse(out), nil
}

// GetCase implements the handler. Reporter ids go to an ADMIN only.
func (s *AdminServer) GetCase(ctx context.Context, req *connect.Request[moderationv1.GetCaseRequest]) (*connect.Response[moderationv1.GetCaseResponse], error) {
	a, err := s.staff(ctx, PermReadReports)
	if err != nil {
		return nil, err
	}
	if err := validCaseID(req.Msg.GetCaseId()); err != nil {
		return nil, err
	}
	ctx, cancel := context.WithTimeout(ctx, adminDeadline)
	defer cancel()
	d, err := s.d.Cases.GetCase(ctx, req.Msg.GetCaseId())
	if err != nil {
		return nil, mapCaseErr(err, a.UID)
	}
	out := &moderationv1.GetCaseResponse{Case: caseToProto(d.Case, s.d.Now()), Evidence: evidenceToProto(d.Evidence)}
	for _, r := range d.Reports {
		cr := &moderationv1.CaseReport{ReportId: r.ID, Reason: reasonToProto(r.Reason), Note: r.Note, CreatedAt: ts(r.CreatedAt),
			ReporterAge: reporterAgeToProto(r.ReporterAge), Open: r.Status == StatusOpen}
		if a.Role == RoleAdmin {
			cr.ReporterId = r.ReporterID
		}
		out.Reports = append(out.Reports, cr)
	}
	if s.d.Audit != nil && a.Role.Can(PermReadAudit) {
		es, err := s.d.Audit.ListAudit(ctx, d.Case.TargetType, d.Case.TargetID, MaxAuditListLimit)
		if err != nil {
			return nil, mapCaseErr(err, a.UID)
		}
		for _, e := range es {
			out.Audit = append(out.Audit, &moderationv1.AuditTrailEntry{Action: string(e.Action), ActorRole: staffRoleToProto(e.Actor.Role),
				ActorId: e.Actor.UID, PriorState: e.PriorState, NewState: e.NewState, ReasonCode: e.ReasonCode, Note: e.Note, At: ts(e.At)})
		}
	}
	history, err := s.d.Cases.AccountHistory(ctx, d.Case)
	if err != nil {
		return nil, mapCaseErr(err, a.UID)
	}
	out.AccountHistory = historyToProto(history, a.UID)
	return connect.NewResponse(out), nil
}

// ClaimCase implements the handler.
func (s *AdminServer) ClaimCase(ctx context.Context, req *connect.Request[moderationv1.ClaimCaseRequest]) (*connect.Response[moderationv1.ClaimCaseResponse], error) {
	c, err := s.leaseStep(ctx, req.Msg.GetCaseId(), req.Msg.GetExpectedVersion(), s.d.Cases.ClaimCase)
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&moderationv1.ClaimCaseResponse{Case: c}), nil
}

// ReleaseCase implements the handler.
func (s *AdminServer) ReleaseCase(ctx context.Context, req *connect.Request[moderationv1.ReleaseCaseRequest]) (*connect.Response[moderationv1.ReleaseCaseResponse], error) {
	c, err := s.leaseStep(ctx, req.Msg.GetCaseId(), req.Msg.GetExpectedVersion(), s.d.Cases.ReleaseCase)
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&moderationv1.ReleaseCaseResponse{Case: c}), nil
}

// leaseStep is ClaimCase and ReleaseCase: the PermResolveReports gate, the id check, then step under the caller.
func (s *AdminServer) leaseStep(ctx context.Context, id string, expected int64,
	step func(ctx context.Context, a Actor, id string, expected int64, now time.Time) (Case, error)) (*moderationv1.ModerationCase, error) {
	a, err := s.staff(ctx, PermResolveReports)
	if err != nil {
		return nil, err
	}
	if err := validCaseID(id); err != nil {
		return nil, err
	}
	now := s.d.Now()
	c, err := step(ctx, a, id, expected, now)
	if err != nil {
		return nil, mapCaseErr(err, a.UID)
	}
	return caseToProto(c, now), nil
}

// ResolveCase implements the handler. The enforcement runs first, after a read that the case is under the caller's
// claim; it is idempotent, so a failed or conflicting case write can be retried. If the case write then fails, the
// enforcement is still recorded with its own ENFORCEMENT audit entry.
func (s *AdminServer) ResolveCase(ctx context.Context, req *connect.Request[moderationv1.ResolveCaseRequest]) (*connect.Response[moderationv1.ResolveCaseResponse], error) {
	m := req.Msg
	perm := PermResolveReports
	action := caseActionFromProto(m.GetAction())
	if action == CaseActionTakedown {
		perm = PermEnforceContent
	}
	a, err := s.staffDecision(ctx, perm)
	if err != nil {
		return nil, err
	}
	if err := validCaseID(m.GetCaseId()); err != nil {
		return nil, err
	}
	if action == "" {
		return nil, apierr.Validation("action", "choose an action")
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
	ctx, cancel := context.WithTimeout(ctx, adminDeadline)
	defer cancel()
	now := s.d.Now()
	d, err := s.d.Cases.GetCase(ctx, m.GetCaseId())
	if err != nil {
		return nil, mapCaseErr(err, a.UID)
	}
	c := d.Case
	replay := c.LastIdempotencyKey == m.GetIdempotencyKey() && !c.State.Open()
	if !replay {
		if c.Version != m.GetExpectedVersion() {
			return nil, mapCaseErr(ErrCaseVersion, a.UID)
		}
		if !c.ClaimLive(now) || c.ClaimedBy != a.UID {
			return nil, mapCaseErr(ErrCaseState, a.UID)
		}
		if action == CaseActionTakedown {
			if c.TargetType != TargetPost || s.d.Posts == nil {
				return nil, apierr.Validation("action", "TAKEDOWN_CONTENT is supported for posts only")
			}
			if _, err := s.d.Posts.Takedown(ctx, c.TargetID, now); err != nil && !errors.Is(err, posts.ErrNotFound) {
				return nil, logger.RedactErr(fmt.Errorf("moderation: takedown: %w", err), a.UID)
			}
			s.cleanupCopies(ctx, c.TargetID)
			if s.d.Answers != nil {
				if _, err := s.d.Answers.AnswerDeleted(ctx, c.TargetID); err != nil {
					// `opsctl takedown-post` finishes it, as it does the copies.
					slog.WarnContext(ctx, "moderation_story_answer_incomplete", "target", "POST")
				}
			}
		}
	}
	res, err := s.d.Cases.ResolveCase(ctx, a, ResolveCaseParams{ID: c.ID, Expected: m.GetExpectedVersion(), Action: action,
		RuleCode: m.GetRuleCode(), Note: note, IdempotencyKey: m.GetIdempotencyKey(), Now: now})
	if err != nil {
		if action == CaseActionTakedown && !replay && s.d.Audit != nil {
			// The takedown above applied; keep it attributable even though the case write did not commit.
			s.recordAudit(ctx, AuditEntry{Actor: a, Action: AuditEnforcement, TargetType: c.TargetType,
				TargetID: c.TargetID, Command: "ResolveCase", ReasonCode: m.GetRuleCode(), Outcome: AuditOutcomeOK, Note: note, At: now,
				IdempotencyKey: "resolve-takedown|" + m.GetIdempotencyKey()})
		}
		return nil, mapCaseErr(err, a.UID)
	}
	// case_severity, not severity: that key is the line's level, and Cloud Logging takes it out of the payload.
	slog.InfoContext(ctx, "moderation_case_resolved", "action", string(action), "case_severity", string(res.Case.Severity),
		"target", string(res.Case.TargetType), "reports", res.ReportsResolved, "replay", res.Replay,
		"latency_s", int64(now.Sub(res.Case.FirstReportedAt).Seconds()))
	if !res.Replay {
		if updater, ok := s.d.Cases.(interface {
			UpdateReporterOutcome(context.Context, string, bool, time.Time) error
		}); ok {
			upheld := action.Upheld()
			var g errgroup.Group
			g.SetLimit(reporterOutcomeConcurrency)
			for _, rep := range d.Reports {
				if rep.ReporterID == "" || rep.Status != StatusOpen { // closed by an earlier decision: scored then
					continue
				}
				g.Go(func() error { return updater.UpdateReporterOutcome(ctx, rep.ReporterID, upheld, now) })
			}
			// The case is resolved whatever happens here: a lost outcome only leaves a reliability score behind.
			if err := g.Wait(); err != nil {
				slog.WarnContext(ctx, "moderation_reporter_outcome_failed", "error", logger.ScrubErr(err).Error())
			}
		}
	}
	return connect.NewResponse(&moderationv1.ResolveCaseResponse{Case: caseToProto(res.Case, now), ReportsResolved: i32(res.ReportsResolved)}), nil
}

// SetContentLockdown places or lifts content lockdown on a high-risk post.
func (s *AdminServer) SetContentLockdown(ctx context.Context, req *connect.Request[moderationv1.SetContentLockdownRequest]) (*connect.Response[moderationv1.SetContentLockdownResponse], error) {
	a, err := s.staffDecision(ctx, PermEnforceContent)
	if err != nil {
		return nil, err
	}
	m := req.Msg
	if !idempotency.KeyFormatValid(m.GetIdempotencyKey()) {
		return nil, apierr.Validation("idempotency_key", "idempotency_key must be 16-64 characters of [A-Za-z0-9_-]")
	}
	if !postIDPattern.MatchString(m.GetPostId()) {
		return nil, apierr.Validation("post_id", "post_id must be a 19-digit post id")
	}
	locker, ok := s.d.Posts.(PostLockdown)
	if !ok {
		return s.UnimplementedModerationAdminServiceHandler.SetContentLockdown(ctx, req)
	}
	// Stored on the post itself, which every reader loads: bounded like a moderator's note.
	reason, err := normalizeText("reason", m.GetReason())
	if err != nil {
		return nil, err
	}
	ctx, cancel := context.WithTimeout(ctx, adminDeadline)
	defer cancel()
	now := s.d.Now().UTC()
	var expiresAt time.Time
	if m.GetLocked() {
		expiresAt = now.Add(posts.ClampLockdownDuration(m.GetDurationHours()))
	}
	err = locker.SetPostLockdown(ctx, m.GetPostId(), m.GetLocked(), reason, expiresAt)
	if errors.Is(err, posts.ErrNotFound) {
		return nil, apierr.New(connect.CodeNotFound, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "post not found")
	}
	if err != nil {
		return nil, err
	}
	if s.d.Audit != nil {
		s.recordAudit(ctx, AuditEntry{
			Actor: a, Action: AuditEnforcement, TargetType: TargetPost, TargetID: m.GetPostId(),
			Command: "SetContentLockdown", Note: reason, Outcome: AuditOutcomeOK, At: now,
			IdempotencyKey: "lockdown|" + m.GetIdempotencyKey(),
		})
	}
	resp := &moderationv1.SetContentLockdownResponse{Locked: m.GetLocked()}
	if !expiresAt.IsZero() {
		resp.ExpiresAt = timestamppb.New(expiresAt)
	}
	return connect.NewResponse(resp), nil
}

// --- conversions ---

// auditTimeout bounds an audit write that is cut off from the request.
const auditTimeout = 5 * time.Second

// recordAudit writes the audit entry of an action that already took effect, whether or not the request is still there. The
// action is not undone when the write fails, so the failure is an ERROR line: the audit log is missing a decision.
func (s *AdminServer) recordAudit(ctx context.Context, e AuditEntry) {
	actx, cancel := context.WithTimeout(context.WithoutCancel(ctx), auditTimeout)
	defer cancel()
	if _, err := s.d.Audit.AppendAudit(actx, e); err != nil {
		slog.ErrorContext(ctx, "moderation_audit_write_failed", "command", e.Command, "target", string(e.TargetType),
			"actor_hash", logger.HashUID(e.Actor.UID), "error", logger.ScrubErr(err, e.Actor.UID, e.TargetID).Error())
	}
}

func ts(t time.Time) *timestamppb.Timestamp {
	if t.IsZero() {
		return nil
	}
	return timestamppb.New(t)
}

func caseToProto(c Case, now time.Time) *moderationv1.ModerationCase {
	out := &moderationv1.ModerationCase{
		CaseId: c.ID, TargetType: targetTypeToProto(c.TargetType), TargetId: c.TargetID, TargetOwnerId: c.TargetOwnerID,
		State: caseStateToProto(c.State), Severity: severityToProto(c.Severity), Priority: c.Priority, ReporterCount: i32(c.ReporterCount),
		WeightedReporters: c.Weighted, FirstReportedAt: ts(c.FirstReportedAt), LastReportedAt: ts(c.LastReportedAt), Version: c.Version,
		Resolution: caseActionToProto(c.Resolution), RuleCode: c.RuleCode, ResolvedAt: ts(c.ResolvedAt),
		PreservationHold: c.Hold, LinkFlags: flagStrings(c.LinkFlags), Cluster: c.Cluster.toProto(),
	}
	if c.ClaimLive(now) {
		out.ClaimedBy, out.ClaimExpiresAt = c.ClaimedBy, ts(c.ClaimExpiresAt)
	}
	for _, r := range AllReasons {
		if n := c.ReasonCounts[r]; n > 0 {
			out.Reasons = append(out.Reasons, &moderationv1.ReasonCount{Reason: reasonToProto(r), Count: i32(n)})
		}
	}
	return out
}

func evidenceToProto(e *Evidence) *moderationv1.CaseEvidence {
	if e == nil {
		return nil
	}
	out := &moderationv1.CaseEvidence{MediaIds: e.MediaIDs, MessageEncrypted: e.MessageEncrypted, MessageVerified: e.MessageVerified, TextExpired: e.TextExpired}
	add := func(label, v string) {
		if v != "" {
			out.Fields = append(out.Fields, &moderationv1.EvidenceField{Label: label, Value: v})
		}
	}
	add("author_handle", e.AuthorHandle)
	add("text", e.Text)
	for _, m := range e.MessageEdits {
		c := &moderationv1.CaseMessageEdit{Text: m.Text, Verified: m.Verified}
		if !m.SentAt.IsZero() {
			c.SentAt = timestamppb.New(m.SentAt)
		}
		out.MessageEdits = append(out.MessageEdits, c)
	}
	add("display_name", e.DisplayName)
	add("bio", e.Bio)
	add("location", e.Location)
	add("website", e.Website)
	add("avatar_url", e.AvatarURL)
	add("list_name", e.ListName)
	add("list_description", e.ListDescription)
	add("community_name", e.CommunityName)
	add("community_description", e.CommunityDescription)
	for _, r := range e.CommunityRules {
		add("community_rule", r.Title+": "+r.Text)
	}
	add("beacon_title", e.BeaconTitle)
	add("beacon_details", e.BeaconDetails)
	add("beacon_venue", e.BeaconVenue)
	add("article_title", e.ArticleTitle)
	add("article_body", e.ArticleBody)
	for _, p := range e.PollChoices {
		add("poll_choice", p)
	}
	add("original_post_id", e.OriginalPostID)
	add("shared_post_id", e.SharedPostID)
	if !e.PostCreatedAt.IsZero() {
		add("created_at", e.PostCreatedAt.UTC().Format(time.RFC3339))
	}
	return out
}

func targetTypeToProto(t TargetType) moderationv1.ReportTargetType {
	for v := range moderationv1.ReportTargetType_name {
		if p := moderationv1.ReportTargetType(v); p != moderationv1.ReportTargetType_REPORT_TARGET_TYPE_UNSPECIFIED && targetTypeFromProto(p) == t {
			return p
		}
	}
	return moderationv1.ReportTargetType_REPORT_TARGET_TYPE_UNSPECIFIED
}

func reasonToProto(r Reason) moderationv1.ReportReason {
	for v := range moderationv1.ReportReason_name {
		if p := moderationv1.ReportReason(v); p != moderationv1.ReportReason_REPORT_REASON_UNSPECIFIED && reasonFromProto(p) == r {
			return p
		}
	}
	return moderationv1.ReportReason_REPORT_REASON_UNSPECIFIED
}

func staffRoleToProto(r StaffRole) moderationv1.StaffRole {
	switch r {
	case RolePlatformModerator:
		return moderationv1.StaffRole_STAFF_ROLE_PLATFORM_MODERATOR
	case RoleAdmin:
		return moderationv1.StaffRole_STAFF_ROLE_ADMIN
	}
	return moderationv1.StaffRole_STAFF_ROLE_NONE
}

var caseStates = map[moderationv1.CaseState]CaseState{
	moderationv1.CaseState_CASE_STATE_PENDING:         CaseStatePending,
	moderationv1.CaseState_CASE_STATE_IN_REVIEW:       CaseStateInReview,
	moderationv1.CaseState_CASE_STATE_ACTIONED:        CaseStateActioned,
	moderationv1.CaseState_CASE_STATE_DISMISSED:       CaseStateDismissed,
	moderationv1.CaseState_CASE_STATE_APPEALED:        CaseStateAppealed,
	moderationv1.CaseState_CASE_STATE_APPEAL_RESOLVED: CaseStateAppealResolved,
}

func caseStateFromProto(s moderationv1.CaseState) CaseState { return caseStates[s] }

func caseStateToProto(s CaseState) moderationv1.CaseState {
	for p, d := range caseStates {
		if d == s {
			return p
		}
	}
	return moderationv1.CaseState_CASE_STATE_UNSPECIFIED
}

var severities = map[moderationv1.CaseSeverity]CaseSeverity{
	moderationv1.CaseSeverity_CASE_SEVERITY_NORMAL: SeverityNormal,
	moderationv1.CaseSeverity_CASE_SEVERITY_HIGH:   SeverityHigh,
	moderationv1.CaseSeverity_CASE_SEVERITY_URGENT: SeverityUrgent,
}

func severityFromProto(s moderationv1.CaseSeverity) CaseSeverity { return severities[s] }

func severityToProto(s CaseSeverity) moderationv1.CaseSeverity {
	for p, d := range severities {
		if d == s {
			return p
		}
	}
	return moderationv1.CaseSeverity_CASE_SEVERITY_UNSPECIFIED
}

func caseActionFromProto(a moderationv1.CaseAction) CaseAction {
	switch a {
	case moderationv1.CaseAction_CASE_ACTION_DISMISS:
		return CaseActionDismiss
	case moderationv1.CaseAction_CASE_ACTION_TAKEDOWN_CONTENT:
		return CaseActionTakedown
	case moderationv1.CaseAction_CASE_ACTION_ACCOUNT_ENFORCED:
		return CaseActionEnforced
	}
	return ""
}

func caseActionToProto(a CaseAction) moderationv1.CaseAction {
	switch a {
	case CaseActionDismiss:
		return moderationv1.CaseAction_CASE_ACTION_DISMISS
	case CaseActionTakedown:
		return moderationv1.CaseAction_CASE_ACTION_TAKEDOWN_CONTENT
	case CaseActionEnforced:
		return moderationv1.CaseAction_CASE_ACTION_ACCOUNT_ENFORCED
	}
	return moderationv1.CaseAction_CASE_ACTION_UNSPECIFIED
}

func reporterAgeToProto(a ReporterAge) moderationv1.ReporterAge {
	switch a {
	case ReporterUnderDay:
		return moderationv1.ReporterAge_REPORTER_AGE_UNDER_1_DAY
	case ReporterUnderWeek:
		return moderationv1.ReporterAge_REPORTER_AGE_UNDER_1_WEEK
	case ReporterOlder:
		return moderationv1.ReporterAge_REPORTER_AGE_OLDER
	}
	return moderationv1.ReporterAge_REPORTER_AGE_UNSPECIFIED
}

// cleanupCopies removes reposts and tombstones quotes of a taken-down post, bounded by cleanupPages each. A failure or
// an unfinished cleanup is logged (moderation_copy_cleanup_incomplete) for an operator to finish with opsctl.
func (s *AdminServer) cleanupCopies(ctx context.Context, postID string) {
	if s.d.Cleanup == nil {
		return
	}
	done := false
	for i := 0; i < cleanupPages; i++ {
		_, more, err := s.d.Cleanup.RemoveReposts(ctx, postID, true, posts.CleanupPage)
		if err != nil {
			break
		}
		if !more {
			done = true
			break
		}
	}
	qdone := false
	for i := 0; done && i < cleanupPages; i++ {
		_, more, err := s.d.Cleanup.TombstoneQuotes(ctx, postID, posts.CleanupPage)
		if err != nil {
			break
		}
		if !more {
			qdone = true
			break
		}
	}
	if !done || !qdone {
		slog.WarnContext(ctx, "moderation_copy_cleanup_incomplete", "target", "POST")
	}
}
