// lifecycle.go is the account-lifecycle service: DeleteAccount, RequestAccountExport and
// GetAccountExport, plus the registry the deletion orchestrator (lifecycle_jobs.go) and the export composer
// (lifecycle_export.go) run from. The orchestrator lives in identity (D-C) and reaches other modules only
// through the consumer-side StepEraser / ExportSection interfaces, registered by apiserver.Build.
package identity

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"log/slog"
	"regexp"
	"sync"
	"time"

	"connectrpc.com/connect"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/idempotency"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/mw"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

const (
	// StartGateDuration is the wait after DELETING is committed: 2x the 60 s instance-cache TTL, so no
	// instance still sees the user as ACTIVE and can create a new edge mid-purge.
	StartGateDuration = 120 * time.Second
	// defaultWorkBudget is the time one job delivery works before it saves its checkpoint and chains (
	// 20 s slices inside Cloud Run's 30 s request timeout and Pub/Sub's 30 s ack deadline).
	defaultWorkBudget = 20 * time.Second
	// stepGrace is how long past the soft budget one step call may still run (a call that starts at 19.9 s).
	stepGrace = 5 * time.Second
	// saveReserve is the part of a delivery's handlerBudget that the work never uses: the checkpoint save (2 s deadline
	// share) plus the 5 s-bounded Publish of the continuation, or the status write after a failed export.
	saveReserve = 5 * time.Second
	// deleteRepublishAfter is the no-progress age under which a DeleteAccount replay does not re-publish the current
	// seq (M2): a live job moves progressAt every ~25 s, so a replay inside the window would only start a duplicate
	// slice. Longer than that, the job is stuck or its publish was lost, and the replay is the recovery.
	deleteRepublishAfter = 2 * time.Minute
	// deletionOverdueAfter is how long after the request a deletion still in progress is reported (audit P1-3).
	deletionOverdueAfter = 24 * time.Hour
	// deletionStallLimit is how many deliveries in a row may make no progress (every step call timed out or failed)
	// before the chain stops publishing and reports account_delete_stalled; the backstop then retries hourly.
	deletionStallLimit = 20
	// overdueCountCap bounds the overdue aggregation query.
	overdueCountCap = 1000
	// maxStepErrors is opsctl purgeLoop's policy, moved here: after this many consecutive errors on one step the
	// delivery fails (Pub/Sub then retries it with backoff).
	maxStepErrors = 5
	// maxDeliveryAttempts is the `jobs` subscription's dead-letter threshold (10). An error on the last
	// attempt is the one that reaches Error Reporting at ERROR; earlier ones are WARN.
	maxDeliveryAttempts = 10

	// exportRPC is the operation name hashed into the export id with the caller's idempotency key.
	exportRPC = "RequestAccountExport"
	// exportRPCZip is the operation name for a ZIP export: a different id, so the same key never returns the other
	// format's doc from a replay (a PENDING export of either format still answers any new request, see below).
	exportRPCZip = "RequestAccountExport/zip"
	// exportFilename is what a downloaded export is called.
	exportFilename = "dzeroth-export.json"
	// exportFilenameZip is what a downloaded ZIP export is called.
	exportFilenameZip = "dzeroth-export.zip"
	// Built-in step names (reserved: a registered eraser cannot use them).
	stepAuthDisable = "auth_disable"
	stepIdentity    = "identity"
	stepAuthDelete  = "auth_delete"
	stepUserDoc     = "users_doc"
)

var exportIDPattern = regexp.MustCompile(`^[0-9a-f]{64}$`)

// StartGate reports how much longer to wait before an eraser may start on p: 120 s after
// DELETING was committed, measured from deletionRequestedAt, which checkpoint writes and counter increments never
// move. An account set to DELETING by hand (opsctl) has no deletionRequestedAt, so updatedAt is the fallback. An
// account that is not DELETING is an error: nothing may be erased for it.
func StartGate(p Profile, now time.Time) (time.Duration, error) {
	return gateWait(p, now, StartGateDuration)
}

// gateWait is StartGate with the gate length injected (the Lifecycle's test seam).
func gateWait(p Profile, now time.Time, gate time.Duration) (time.Duration, error) {
	if p.Status != AccountStatusDeleting {
		return 0, errors.New("the account is not in status DELETING")
	}
	since := p.DeletionRequestedAt
	if since.IsZero() {
		since = p.UpdatedAt
	}
	return max(gate-now.Sub(since), 0), nil
}

// LifecycleDeps are the dependencies of NewLifecycle.
type LifecycleDeps struct {
	Repo      LifecycleRepo
	Cache     *Cache
	Publisher JobPublisher
	Auth      AuthClient
	// Objects is the private exports bucket; nil makes RequestAccountExport unavailable.
	Objects ObjectStore
	Log     *slog.Logger
	// ProjectID is only used for the Cloud Trace correlation field of job log lines.
	ProjectID       string
	Now             func() time.Time
	ExportRetention time.Duration
	ExportURLTTL    time.Duration
	// WorkBudget and StartGate are test seams; zero means the production values (20 s, 120 s).
	WorkBudget time.Duration
	StartGate  time.Duration
	// ExportBudget is a test seam for the export compose budget; zero means 22 s.
	ExportBudget time.Duration
	// ExportPagesPerDelivery is a test seam: when positive, an export delivery stops after that many section pages and
	// continues in the next delivery (as it does when half its budget is gone), so a test can chain a large export
	// without a slow clock. Zero means no page limit.
	ExportPagesPerDelivery int
	// RetryBackoff is the first jitter ceiling between retries of a failing step (doubled per retry); zero means 200 ms.
	RetryBackoff time.Duration
	// Snapshots and Flags enable the profile_snapshot_refresh job kind: Snapshots rewrites the author
	// snapshot on posts, Flags answers FEATURE_PROFILE_SNAPSHOT. Either nil means every such message is acked
	// without work.
	Snapshots SnapshotWriter
	Flags     FlagChecker
}

// Lifecycle implements AccountLifecycle and the job handlers.
type Lifecycle struct {
	repo       LifecycleRepo
	cache      *Cache
	pub        JobPublisher
	auth       *authAdmin
	objects    ObjectStore
	log        *slog.Logger
	projectID  string
	now        func() time.Time
	retention  time.Duration
	urlTTL     time.Duration
	workBudget time.Duration
	startGate  time.Duration
	// exportBudget bounds the composing of one export (see defaultExportBudget).
	exportBudget time.Duration
	// exportPageCap is the ExportPagesPerDelivery test seam (0 = no limit).
	exportPageCap int
	// retryBackoff is the first jitter ceiling between retries of one failing step.
	retryBackoff time.Duration
	// snapshots and flags serve the profile_snapshot_refresh job; see LifecycleDeps.
	snapshots SnapshotWriter
	flags     FlagChecker

	mu          sync.Mutex
	erasers     []StepEraser
	sections    []ExportSection
	jobHandlers map[string]JobHandler
	sealed      bool
}

var _ AccountLifecycle = (*Lifecycle)(nil)

// NewLifecycle validates the dependencies. It does no I/O.
func NewLifecycle(d LifecycleDeps) (*Lifecycle, error) {
	switch {
	case d.Repo == nil || d.Cache == nil || d.Publisher == nil || d.Auth == nil:
		return nil, errors.New("identity: lifecycle needs Repo, Cache, Publisher and Auth")
	case d.ExportRetention <= 0 || d.ExportURLTTL <= 0:
		return nil, errors.New("identity: lifecycle needs positive ExportRetention and ExportURLTTL")
	}
	l := &Lifecycle{
		repo: d.Repo, cache: d.Cache, pub: d.Publisher, objects: d.Objects, log: d.Log, projectID: d.ProjectID, now: d.Now,
		retention: d.ExportRetention, urlTTL: d.ExportURLTTL,
		workBudget: d.WorkBudget, startGate: d.StartGate, retryBackoff: d.RetryBackoff,
		snapshots: d.Snapshots, flags: d.Flags, exportPageCap: max(d.ExportPagesPerDelivery, 0),
	}
	if l.log == nil {
		l.log = slog.Default()
	}
	if l.now == nil {
		l.now = time.Now
	}
	if l.workBudget <= 0 {
		l.workBudget = defaultWorkBudget
	}
	l.exportBudget = d.ExportBudget
	if l.exportBudget <= 0 {
		l.exportBudget = defaultExportBudget
	}
	if l.retryBackoff <= 0 {
		l.retryBackoff = defaultRetryBackoff
	}
	if l.startGate <= 0 {
		l.startGate = StartGateDuration
	}
	l.auth = newAuthAdmin(d.Auth, l.log)
	return l, nil
}

// RegisterEraser adds a deletion step that runs after the built-in Auth disable and before the identity step, in
// registration order (later slices register their Erasers here). AfterIdentity, a duplicate or
// reserved name, or a registration after the first job ran is a startup error.
func (l *Lifecycle) RegisterEraser(pos Position, s StepEraser) error {
	l.mu.Lock()
	defer l.mu.Unlock()
	switch {
	case pos != BeforeIdentity:
		return fmt.Errorf("identity: eraser %q must be registered BeforeIdentity: the identity step, the Auth user and users/{uid} are always last", s.Name())
	case l.sealed:
		return fmt.Errorf("identity: eraser %q registered after the first job ran", s.Name())
	}
	name := s.Name()
	switch name {
	case "", stepAuthDisable, stepIdentity, stepAuthDelete, stepUserDoc:
		return fmt.Errorf("identity: eraser name %q is empty or reserved", name)
	}
	for _, e := range l.erasers {
		if e.Name() == name {
			return fmt.Errorf("identity: eraser %q registered twice", name)
		}
	}
	l.erasers = append(l.erasers, s)
	return nil
}

// RegisterExportSection adds an export section after the built-in account and profile sections, in registration
// order. A duplicate or reserved name, or a registration after the first job ran, is a startup error.
func (l *Lifecycle) RegisterExportSection(s ExportSection) error {
	l.mu.Lock()
	defer l.mu.Unlock()
	name := s.Name()
	switch name {
	case "", "exportVersion", "generatedAt", "account", "profile":
		return fmt.Errorf("identity: export section name %q is empty or reserved", name)
	}
	if l.sealed {
		return fmt.Errorf("identity: export section %q registered after the first job ran", name)
	}
	for _, e := range l.sections {
		if e.Name() == name {
			return fmt.Errorf("identity: export section %q registered twice", name)
		}
	}
	l.sections = append(l.sections, s)
	return nil
}

// RegisterJobHandler routes jobs-topic messages whose `kind` is kind to h (the media module's `post_delete`).
// The built-in account kinds cannot be overridden; a duplicate kind, an empty kind or a registration after the
// first job ran is a startup error.
func (l *Lifecycle) RegisterJobHandler(kind string, h JobHandler) error {
	l.mu.Lock()
	defer l.mu.Unlock()
	switch {
	case kind == "" || kind == JobKindAccountDelete || kind == JobKindAccountExport || kind == JobKindProfileSnapshot:
		return fmt.Errorf("identity: job kind %q is empty or reserved", kind)
	case h == nil:
		return fmt.Errorf("identity: job kind %q has no handler", kind)
	case l.sealed:
		return fmt.Errorf("identity: job kind %q registered after the first job ran", kind)
	}
	if _, dup := l.jobHandlers[kind]; dup {
		return fmt.Errorf("identity: job kind %q registered twice", kind)
	}
	if l.jobHandlers == nil {
		l.jobHandlers = map[string]JobHandler{}
	}
	l.jobHandlers[kind] = h
	return nil
}

// jobHandler returns the handler registered for kind and seals the registries (like registered).
func (l *Lifecycle) jobHandler(kind string) (JobHandler, bool) {
	l.mu.Lock()
	defer l.mu.Unlock()
	l.sealed = true
	h, ok := l.jobHandlers[kind]
	return h, ok
}

// registered returns copies of the registries and seals them: from the first job on they are read-only.
func (l *Lifecycle) registered() ([]StepEraser, []ExportSection) {
	l.mu.Lock()
	defer l.mu.Unlock()
	l.sealed = true
	return append([]StepEraser(nil), l.erasers...), append([]ExportSection(nil), l.sections...)
}

// StepNames lists the deletion steps in execution order. It reads the registry without sealing it. The names are a
// persisted contract (deletionJob.step in users/{uid}): renaming or removing one strands in-flight deletions, so a
// wiring test pins them.
func (l *Lifecycle) StepNames() []string {
	l.mu.Lock()
	defer l.mu.Unlock()
	names := []string{stepAuthDisable}
	for _, e := range l.erasers {
		names = append(names, e.Name())
	}
	return append(names, stepIdentity, stepAuthDelete, stepUserDoc)
}

// ExportSectionNames lists the registered export sections (after the built-in account and profile) in order, without
// sealing the registry. They are keys of the export file, a user-visible contract.
func (l *Lifecycle) ExportSectionNames() []string {
	l.mu.Lock()
	defer l.mu.Unlock()
	names := make([]string, 0, len(l.sections))
	for _, s := range l.sections {
		names = append(names, s.Name())
	}
	return names
}

// stamp is the current time at Firestore's timestamp precision (microseconds), so a value returned from the call that
// wrote it equals the value a replay later reads back.
func (l *Lifecycle) stamp() time.Time { return l.now().UTC().Truncate(time.Microsecond) }

func (l *Lifecycle) publish(ctx context.Context, msg JobMessage) error {
	data, err := json.Marshal(msg)
	if err != nil {
		return fmt.Errorf("identity: encode job message: %w", err)
	}
	return l.pub.Publish(ctx, data)
}

// DeleteAccount: one transaction sets DELETING + the deletion state (a replay writes nothing), then it disables the
// Auth user (best effort, disableAtRequest) and publishes the job message. A publish failure still returns success (ERROR account_delete_enqueue_failed). A replay re-publishes the current seq only
// when the job has made no progress for deleteRepublishAfter (M2), so a replay storm cannot start duplicate slices;
// the daily backstop covers the rest. The throttle reads deletionJob.progressAt from the profile the replay already
// read, so it adds no Firestore operation. The caller's recent sign-in and the flag are checked by the handler; the
// uid is the token's own, never a request field (IAM control C1).
//
// Rule 4 deviation : idempotency_key is validated but not stored. DELETING is itself
// the idempotency record: a second call, with any key, is a replay of the same one-way transition.
func (l *Lifecycle) DeleteAccount(ctx context.Context, uid, idempotencyKey string) (time.Time, error) {
	logger.SetRequestField(ctx, "account_op", "delete_request")
	if idempotencyKeyIssue(idempotencyKey) {
		logger.SetRequestField(ctx, "outcome", "rejected:validation")
		return time.Time{}, apierr.Validation("idempotency_key", "idempotency_key must be 16-64 chars of [A-Za-z0-9_-]")
	}
	start, err := l.repo.BeginDeletion(ctx, uid, l.stamp())
	if err != nil {
		if isNotFound(err) {
			logger.SetRequestField(ctx, "outcome", "rejected:not_found")
			return time.Time{}, notFoundErr()
		}
		return time.Time{}, logger.RedactErr(fmt.Errorf("identity: begin deletion: %w", err), uid)
	}
	// Reject this uid on this instance at once, from the data just written (no re-read).
	l.cache.SetProfile(start.Profile)
	outcome := "accepted"
	if start.Replay {
		outcome = "replay"
	}
	logger.SetRequestField(ctx, "outcome", outcome)
	job := start.Profile.DeletionJob
	if !start.Replay || l.now().Sub(job.ProgressAt) >= deleteRepublishAfter {
		l.disableAtRequest(ctx, start.Profile)
		if err := l.publish(ctx, JobMessage{Kind: JobKindAccountDelete, UID: uid, Seq: job.Seq}); err != nil {
			mw.ReportError(ctx, l.log, "account_delete_enqueue_failed", logger.RedactErr(fmt.Errorf("account_delete_enqueue_failed: %w", err), uid))
		}
	}
	return start.Profile.DeletionRequestedAt, nil
}

// disableAtRequest disables the Auth user and revokes its refresh tokens as soon as the deletion is committed, so a
// lost first publish no longer leaves the account able to sign in until the backstop runs (audit P2-4). It is best
// effort: a failure is a WARN and never fails the RPC, because the job's gated first delivery disables the user
// again before any eraser runs. It goes through the same C1 target check and C3 audit line as the job.
func (l *Lifecycle) disableAtRequest(ctx context.Context, p Profile) {
	t, err := l.auth.deletionTarget(ctx, p, p.DeletionJob.Seq)
	if err != nil {
		return // refused: the refusal is already an ERROR line
	}
	cctx, cancel := context.WithTimeout(ctx, deleteRequestAuthTimeout)
	defer cancel()
	if err := l.auth.disableAndRevoke(cctx, t); err != nil {
		l.log.WarnContext(ctx, "account_delete_auth_disable_deferred", append([]any{
			"uid_hash", logger.HashUID(p.UserID), "error", logger.CauseChain(err),
		}, logger.TraceAttrs(ctx)...)...)
	}
}

func exportNotFound() error {
	return apierr.New(connect.CodeNotFound, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "export not found")
}

// RequestAccountExport: the first call writes the exports doc; a replay with the same key
// reads the exports doc and writes nothing. The export id is hash(uid, key), so a replay returns the same export. A publish
// failure still returns success (ERROR account_export_enqueue_failed). A replay re-publishes only a PENDING export
// older than exportRepublishAfter (L-4: a lost publish is recovered by the client's retry, without a replay storm
// re-composing the export); the daily backstop covers the rest. The throttle reads createdAt from the doc the replay
// already read, so it adds no Firestore operation.
// A new key while the user already has a PENDING export returns that export instead of starting a second expensive job,
// and is handled like a replay of it. The app polls whichever export comes back, so this needs no client change.
func (l *Lifecycle) RequestAccountExport(ctx context.Context, uid, idempotencyKey string) (ExportView, error) {
	return l.RequestAccountExportFormat(ctx, uid, idempotencyKey, ExportFormatJSON)
}

// RequestAccountExportFormat is RequestAccountExport for an explicit format. The format picks the id's operation name
// and the object's suffix; everything else (the one-export-at-a-time rule, replays, publish) is shared.
func (l *Lifecycle) RequestAccountExportFormat(ctx context.Context, uid, idempotencyKey string, format ExportFormat) (ExportView, error) {
	logger.SetRequestField(ctx, "account_op", "export_request")
	logger.SetRequestField(ctx, "export_format", formatLabel(format))
	if idempotencyKeyIssue(idempotencyKey) {
		logger.SetRequestField(ctx, "outcome", "rejected:validation")
		return ExportView{}, apierr.Validation("idempotency_key", "idempotency_key must be 16-64 chars of [A-Za-z0-9_-]")
	}
	if l.objects == nil {
		logger.SetRequestField(ctx, "outcome", "rejected:unavailable")
		return ExportView{}, apierr.New(connect.CodeUnavailable, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "data export is not available right now")
	}
	rpc := exportRPC
	if format == ExportFormatZIP {
		rpc = exportRPCZip
	}
	id := idempotency.Key(uid, rpc, idempotencyKey)
	now := l.stamp()
	doc, replay, err := l.repo.CreateExport(ctx, CreateExportParams{
		ID: id, UID: uid, ObjectPath: id + format.objectSuffix(), Format: format, Now: now, Retention: l.retention, GiveUpBefore: now.Add(-exportFailAfter),
	})
	if err != nil {
		if store.IsContention(err) || errors.Is(err, context.DeadlineExceeded) || status.Code(err) == codes.DeadlineExceeded {
			// Lost the race to a burst of this user's own writes. Nothing was written, so the same key is safe to retry.
			logger.SetRequestField(ctx, "outcome", "contention")
			return ExportView{}, apierr.New(connect.CodeUnavailable, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "data export is busy, please try again")
		}
		return ExportView{}, logger.RedactErr(fmt.Errorf("identity: create export: %w", err), uid)
	}
	outcome := "accepted"
	switch {
	case doc.ID != id:
		outcome = "already_pending"
	case replay:
		outcome = "replay"
	}
	logger.SetRequestField(ctx, "outcome", outcome)
	logger.SetRequestField(ctx, "export_status", string(doc.Status))
	if !replay || (doc.Status == ExportPending && l.now().Sub(doc.CreatedAt) >= exportRepublishAfter) {
		if err := l.publish(ctx, JobMessage{Kind: JobKindAccountExport, ExportID: doc.ID}); err != nil {
			mw.ReportError(ctx, l.log, "account_export_enqueue_failed", logger.RedactErr(fmt.Errorf("account_export_enqueue_failed: %w", err), uid))
		}
	}
	return ExportView{ID: doc.ID, Status: doc.Status, Format: doc.Format, ExpiresAt: doc.ExpireAt}, nil
}

// formatLabel is the log value for an export format.
func formatLabel(f ExportFormat) string {
	if f == ExportFormatZIP {
		return "zip"
	}
	return "json"
}

// GetAccountExport: one fresh read, never a write. An unknown id, another user's id, a malformed id and an expired
// export all give the same NOT_FOUND, bytes included. READY gets a fresh signed GET URL per call
// that is never stored or logged, but only when withURL is set (the caller's sign-in is recent enough to receive it): a
// status poll without it never reaches the signer, so a signer outage cannot fail it.
func (l *Lifecycle) GetAccountExport(ctx context.Context, uid, exportID string, withURL bool) (ExportView, error) {
	logger.SetRequestField(ctx, "account_op", "export_get")
	now := l.now().UTC()
	if !exportIDPattern.MatchString(exportID) {
		logger.SetRequestField(ctx, "outcome", "not_found")
		return ExportView{}, exportNotFound()
	}
	doc, err := l.repo.GetExport(ctx, exportID)
	if err != nil {
		if isNotFound(err) {
			logger.SetRequestField(ctx, "outcome", "not_found")
			return ExportView{}, exportNotFound()
		}
		return ExportView{}, logger.RedactErr(fmt.Errorf("identity: get export: %w", err), uid)
	}
	if doc.UID != uid || !now.Before(doc.ExpireAt) {
		logger.SetRequestField(ctx, "outcome", "not_found")
		return ExportView{}, exportNotFound()
	}
	logger.SetRequestField(ctx, "export_status", string(doc.Status))
	logger.SetRequestField(ctx, "outcome", "ok")
	view := ExportView{ID: doc.ID, Status: doc.Status, Format: doc.Format, ExpiresAt: doc.ExpireAt}
	if doc.Status != ExportReady || !withURL {
		return view, nil
	}
	if l.objects == nil {
		return ExportView{}, errors.New("identity: export is READY but no export bucket is configured")
	}
	u, err := l.objects.SignedGetURL(ctx, doc.ObjectPath, doc.Format.filename(), l.urlTTL, now)
	if err != nil {
		return ExportView{}, fmt.Errorf("identity: sign export url: %w", err)
	}
	view.DownloadURL = u
	view.URLExpiresAt = now.Add(l.urlTTL)
	return view, nil
}
