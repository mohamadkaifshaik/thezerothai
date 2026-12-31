package moderation

import (
	"bytes"
	"context"
	"errors"
	"log/slog"
	"slices"
	"strings"
	"sync"
	"testing"
	"time"

	"connectrpc.com/connect"

	moderationv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/moderation/v1"
)

// scoringCases is fakeCases that also records which reporters were scored.
type scoringCases struct {
	*fakeCases
	mu     sync.Mutex
	scored []string
}

func (f *scoringCases) UpdateReporterOutcome(_ context.Context, uid string, _ bool, _ time.Time) error {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.scored = append(f.scored, uid)
	return nil
}

// A case that opens again still lists the reports an earlier decision closed. Their reporters were scored then.
func TestResolveCase_ScoresOnlyTheReportsItCloses(t *testing.T) {
	s, cs, _, _ := newAdminFixture()
	cs.reports = []Report{
		{ID: "r2", ReporterID: "new", Status: StatusOpen, CreatedAt: adminNow},
		{ID: "r1", ReporterID: "earlier", Status: StatusResolved, CreatedAt: adminNow.Add(-time.Hour)},
	}
	scoring := &scoringCases{fakeCases: cs}
	s.d.Cases = scoring
	if _, err := s.ClaimCase(as("mod"), connect.NewRequest(&moderationv1.ClaimCaseRequest{CaseId: cs.c.ID, ExpectedVersion: 1})); err != nil {
		t.Fatal(err)
	}
	if _, err := s.ResolveCase(as("mod"), connect.NewRequest(&moderationv1.ResolveCaseRequest{CaseId: cs.c.ID, ExpectedVersion: 2,
		Action: moderationv1.CaseAction_CASE_ACTION_DISMISS, RuleCode: "NO_VIOLATION", IdempotencyKey: "resolve-key-00000001"})); err != nil {
		t.Fatal(err)
	}
	if !slices.Equal(scoring.scored, []string{"new"}) {
		t.Fatalf("scored %v, want only the reporter whose report this decision closed", scoring.scored)
	}
}

type lostAudit struct{ memAuditLog }

func (*lostAudit) AppendAudit(context.Context, AuditEntry) (AuditEntry, error) {
	return AuditEntry{}, errors.New("firestore: unavailable")
}

type lockablePosts struct{ fakeTakedown }

func (*lockablePosts) SetPostLockdown(context.Context, string, bool, string, time.Time) error {
	return nil
}

// A staff action that took effect but could not be written to the audit log leaves an ERROR line that names the command.
func TestLostAuditEntryIsLogged(t *testing.T) {
	s, _, _, _ := newAdminFixture()
	s.d.Audit, s.d.Posts = &lostAudit{}, &lockablePosts{}
	var buf bytes.Buffer
	prev := slog.Default()
	slog.SetDefault(slog.New(slog.NewJSONHandler(&buf, nil)))
	t.Cleanup(func() { slog.SetDefault(prev) })
	if _, err := s.SetContentLockdown(as("mod"), connect.NewRequest(&moderationv1.SetContentLockdownRequest{
		PostId: "1000000000000000001", Locked: true, DurationHours: 24, IdempotencyKey: "lockdown-key-0000001"})); err != nil {
		t.Fatal(err)
	}
	if out := buf.String(); !strings.Contains(out, `"level":"ERROR"`) || !strings.Contains(out, "SetContentLockdown") || strings.Contains(out, `"mod"`) {
		t.Fatalf("log = %s, want one ERROR line that names the command and no uid", out)
	}
}
