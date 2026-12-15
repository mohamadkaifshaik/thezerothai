// lifecycle_types.go declares the account-lifecycle seams: the deletion/export job state stored on
// users/{uid} and exports/{id}, the consumer-side interfaces other modules' adapters implement (StepEraser,
// ExportSection, the D-C pattern also used by BlockChecker), and the infrastructure seams (job publisher, export
// object store, Firebase Auth client). identity imports nothing from graph or posts.
package identity

import (
	"context"
	"errors"
	"io"
	"time"

	fbauth "firebase.google.com/go/v4/auth"
)

// Job kinds carried in JobMessage.Kind on the shared `jobs` Pub/Sub topic (push path /internal/pubsub/jobs).
const (
	JobKindAccountDelete = "account_delete"
	JobKindAccountExport = "account_export"
)

// JobMessage is the payload of a job message. The uid / export id in it is only a lookup key: a job never acts on
// a message's word alone (IAM control C1), it re-reads the document and checks its state.
type JobMessage struct {
	Kind string `json:"kind"`
	// UID and Seq are set for account_delete. Seq has no omitempty: seq 0 is the first message.
	UID string `json:"uid,omitempty"`
	Seq int64  `json:"seq"`
	// ExportID is set for account_export.
	ExportID string `json:"exportId,omitempty"`
	// SnapshotVersion is set for profile_snapshot_refresh: the users.snapshotVersion the edit produced. It
	// is informational: the job always rewrites the profile's current version.
	SnapshotVersion int64 `json:"snapshotVersion,omitempty"`
}

// DeletionJob is the deletion state on users/{uid}.deletionJob: Seq dedupes deliveries, Step is the
// step to resume at ("" = the first), Checkpoint is that step's opaque resume token, ProgressAt the last delivery in
// which a step call succeeded (the request time until then), and Stalls the number of deliveries in a row in which none
// did (audit P1-3). A delivery that only timed out moves neither ProgressAt nor the step, so the backstop and the
// overdue check see a stuck job as stuck.
type DeletionJob struct {
	Seq        int64
	Step       string
	Checkpoint []byte
	ProgressAt time.Time
	Stalls     int
}

type deletionJobDoc struct {
	Seq        int64     `firestore:"seq"`
	Step       string    `firestore:"step"`
	Checkpoint []byte    `firestore:"checkpoint"`
	ProgressAt time.Time `firestore:"progressAt"`
	Stalls     int       `firestore:"stalls,omitempty"`
}

func (d *deletionJobDoc) toDomain() *DeletionJob {
	if d == nil {
		return nil
	}
	return &DeletionJob{Seq: d.Seq, Step: d.Step, Checkpoint: d.Checkpoint, ProgressAt: d.ProgressAt, Stalls: d.Stalls}
}

func deletionJobToDoc(j *DeletionJob) *deletionJobDoc {
	if j == nil {
		return nil
	}
	return &deletionJobDoc{Seq: j.Seq, Step: j.Step, Checkpoint: j.Checkpoint, ProgressAt: j.ProgressAt, Stalls: j.Stalls}
}

func ptrTime(t time.Time) *time.Time {
	if t.IsZero() {
		return nil
	}
	return &t
}

func derefTime(t *time.Time) time.Time {
	if t == nil {
		return time.Time{}
	}
	return *t
}

// ExportStatus is the exports/{id}.status value.
type ExportStatus string

const (
	ExportPending ExportStatus = "PENDING"
	ExportReady   ExportStatus = "READY"
	ExportFailed  ExportStatus = "FAILED"
)

// ExportFormat is the archive an export is delivered as. The zero value is the single JSON object (the default).
// ZIP is stored as "zip" on exports/{id}.format; an absent field reads as JSON, so every export written before the
// ZIP format reads exactly as before.
type ExportFormat string

const (
	ExportFormatJSON ExportFormat = ""
	ExportFormatZIP  ExportFormat = "zip"
)

// objectSuffix is the object name's suffix for the format. The JSON suffix is unchanged; ZIP gets its own, so a ZIP
// export never overwrites or shares an object with a JSON one (the id differs too: see lifecycle.go).
func (f ExportFormat) objectSuffix() string {
	if f == ExportFormatZIP {
		return ".zip"
	}
	return ".json"
}

// contentType is the Content-Type the object is stored with.
func (f ExportFormat) contentType() string {
	if f == ExportFormatZIP {
		return "application/zip"
	}
	return "application/json"
}

// filename is what a downloaded export is called.
func (f ExportFormat) filename() string {
	if f == ExportFormatZIP {
		return exportFilenameZip
	}
	return exportFilename
}

// ExportDoc is exports/{id}: the export's job state. UpdateTime is Firestore's, for the
// status-change precondition.
type ExportDoc struct {
	ID         string
	UID        string
	Status     ExportStatus
	ObjectPath string
	Format     ExportFormat
	CreatedAt  time.Time
	ExpireAt   time.Time
	// LeaseUntil is the export job's lease (L-4): while now < LeaseUntil one delivery is composing the export and
	// others back off. Zero = never claimed. The status stays PENDING while leased, so every PENDING-based query,
	// the status mapping and the backstop are unchanged, and a crashed run is simply a PENDING doc with an expired lease.
	LeaseUntil time.Time
	// Job is the saved progress of an export too large for one delivery (audit P1-4); nil until the first delivery
	// runs out of time, which is every export that finishes in one delivery.
	Job        *ExportJob
	UpdateTime time.Time
}

// ExportJob is exports/{id}.job: where a chained export stands (audit P1-4). The export is written item by item (account,
// profile, then each registered section) into part objects, <objectPath>.parts/<item>/<seq>, and once every item is
// written one delivery streams the parts, in order, into the export object.
type ExportJob struct {
	// GeneratedAt is the export's generatedAt, fixed when the export first chained so every part and the final object
	// agree on it.
	GeneratedAt time.Time
	// Item is the item being written ("" = the first); Checkpoint is that item's resume token from its last page.
	Item       string
	Checkpoint []byte
	// Parts counts the part objects written for each item, in order (<item>/00000 first).
	Parts map[string]int
	// Assemble is set once every item is written: what is left is streaming the parts into the export object.
	Assemble bool
	// Stalls counts the deliveries in a row that saved nothing (a page or an item that did not finish in time).
	// After one the next delivery writes a single page; exportStallLimit fails the export as too large.
	Stalls int
}

// BackstopCursor is the position of a backstop page: the progress timestamp and document id of the last document
// returned. The zero value starts from the oldest document.
type BackstopCursor struct {
	At time.Time
	ID string
}

// IsZero reports the start-of-scan cursor.
func (c BackstopCursor) IsZero() bool { return c.At.IsZero() && c.ID == "" }

// Errors of the lifecycle repo.
var (
	// ErrJobConflict means a state write lost its precondition: another delivery or instance changed the document
	// since it was read. The caller re-reads and decides; it is never fatal.
	ErrJobConflict = errors.New("identity: job state changed concurrently")
	// ErrAuthAdminRefused is returned by the Firebase Auth wrapper when the document it was asked to act for is
	// not in the state that justifies the call (IAM control C1). It is always logged at ERROR.
	ErrAuthAdminRefused = errors.New("identity: auth admin operation refused")
	// ErrAuthUserNotFound is returned when an operator auth-baseline rebaseline finds no Firebase Auth user for the uid.
	ErrAuthUserNotFound = errors.New("identity: auth user not found")
)

// StepEraser is one resumable step of the deletion job. Run does at most a bounded amount of work
// per call and returns the opaque checkpoint to resume from; done reports that the step has nothing left.
// Implementations must be idempotent: a crash after any call re-runs it from the last saved checkpoint, and two
// deliveries may run it concurrently (their Erasers use Exists preconditions, so counters are never decremented
// twice). Implemented by consumer-side adapters in internal/apiserver over graph.Eraser and posts.Eraser, which
// is why identity does not import those packages.
// PermanentStepError is the marker an eraser's error carries when no retry can fix it (a data mismatch, not an
// outage). The deletion then quarantines the step: it reports account_delete_step_quarantined to Error Reporting and
// moves on to the next step instead of retrying until the job dead-letters (audit P2-10). Matched with errors.As, so
// a module implements the method on its own error type without importing identity.
type PermanentStepError interface {
	error
	PermanentStepError()
}

type StepEraser interface {
	Name() string
	Run(ctx context.Context, uid string, checkpoint []byte) (next []byte, done bool, err error)
}

// ExportSection writes one section of the account export: WriteSection writes exactly one JSON
// value (it may end with whitespace) for uid to w, streaming, with every query limited.
type ExportSection interface {
	Name() string
	WriteSection(ctx context.Context, uid string, w io.Writer) error
}

// PagedExportSection is an ExportSection that can stop between pages, so an export too large for one delivery resumes
// inside it (audit P1-4). WriteSectionPage writes the next piece of the section's JSON value for uid to w: from the start
// when checkpoint is nil, otherwise from where the call that returned checkpoint stopped. done reports that the value is
// complete. Written one after another, the pieces are exactly the bytes WriteSection writes. One call reads a bounded
// page; the export stops only between calls. A checkpoint is opaque to identity and saved on exports/{id}.
type PagedExportSection interface {
	ExportSection
	WriteSectionPage(ctx context.Context, uid string, checkpoint []byte, w io.Writer) (next []byte, done bool, err error)
}

// Position constrains where a registered step runs. Only BeforeIdentity is allowed: the identity step, the Auth
// user deletion and the final users/{uid} delete always come last.
type Position int

const (
	// BeforeIdentity runs the step after the built-in Auth disable and before the identity step.
	BeforeIdentity Position = iota + 1
	// AfterIdentity is not allowed: RegisterEraser rejects it at startup.
	AfterIdentity
)

// JobHandler handles one message of a job kind registered with Lifecycle.RegisterJobHandler (`post_delete`).
// The shared `jobs` topic and its push endpoint are identity's; other modules' kinds ride on them
// instead of getting a topic of their own. Handle runs one delivery: a nil error acknowledges (outcome is the log
// value, for example "done" or "duplicate"), a non-nil error nacks and Pub/Sub redelivers. It must be idempotent
// (a message is delivered at least once) and must never act on the message's word alone. Like the deletion
// orchestrator, a registered handler is never gated by a feature flag or DEGRADED_MODE.
type JobHandler interface {
	Handle(ctx context.Context, data []byte) (outcome string, err error)
}

// JobPublisher publishes one message to the shared `jobs` topic. *pubsubpublish.Publisher implements it.
type JobPublisher interface {
	Publish(ctx context.Context, data []byte) error
}

// ObjectStore is the private exports bucket. *objstore.Store implements it.
type ObjectStore interface {
	Put(ctx context.Context, object, contentType string, write func(io.Writer) error) error
	// ReadTo streams the whole object to w (the parts of a chained export). A missing object is objstore.ErrObjectNotFound.
	ReadTo(ctx context.Context, object string, w io.Writer) (int64, error)
	Delete(ctx context.Context, object string) error
	SignedGetURL(ctx context.Context, object, filename string, ttl time.Duration, now time.Time) (string, error)
}

// AuthClient is the four-method slice of the Firebase Admin Auth client identity needs (IAM control C2).
// *fbauth.Client implements it. It is built in apiserver.Build and handed only to identity's constructor; the
// unexported authAdmin wrapper (authadmin.go) is the only caller, and a CI test forbids every other file (except
// cmd/opsctl and tests), including other files of this package, from calling these methods on the interface or on
// the SDK client (M3).
type AuthClient interface {
	GetUser(ctx context.Context, uid string) (*fbauth.UserRecord, error)
	UpdateUser(ctx context.Context, uid string, user *fbauth.UserToUpdate) (*fbauth.UserRecord, error)
	RevokeRefreshTokens(ctx context.Context, uid string) error
	DeleteUser(ctx context.Context, uid string) error
}

var _ AuthClient = (*fbauth.Client)(nil)

// AuthBaselineClient is the read-only two-method slice of Firebase Admin Auth needed by the sign-in baseline backfill
// (batch GetUsers, up to 100 uids per call) and operator rebaseline (GetUser). *fbauth.Client implements it. Guarded
// by TestAuthAdminConfinement (C2) alongside AuthClient so only internal/identity/authadmin.go and cmd/opsctl may call it.
type AuthBaselineClient interface {
	GetUser(ctx context.Context, uid string) (*fbauth.UserRecord, error)
	GetUsers(ctx context.Context, identifiers []fbauth.UserIdentifier) (*fbauth.GetUsersResult, error)
}

var _ AuthBaselineClient = (*fbauth.Client)(nil)

// DeletionStart is BeginDeletion's result: the profile as written (status DELETING, deletion state set) and
// whether the call was a replay (which writes nothing).
type DeletionStart struct {
	Profile Profile
	Replay  bool
}

// HandleOutcome is DeleteHandleIfOwned's result, and DeletePublicIDIfOwned's (the same lookup shape).
type HandleOutcome int

const (
	// HandleAbsent: handles/{h} did not exist.
	HandleAbsent HandleOutcome = iota
	// HandleDeleted: handles/{h} was owned by the uid and is deleted.
	HandleDeleted
	// HandleOwnerMismatch: handles/{h} belongs to another uid (corrupt data); left alone.
	HandleOwnerMismatch
)

// CreateExportParams is the input of LifecycleRepo.CreateExport.
type CreateExportParams struct {
	ID         string
	UID        string
	ObjectPath string
	Format     ExportFormat
	Now        time.Time
	Retention  time.Duration
	// GiveUpBefore: a PENDING export created at or before this instant no longer holds the user's one export slot. The
	// backstop only runs daily, so without it a stuck export could block new requests long after it was given up.
	GiveUpBefore time.Time
}

// LifecycleRepo is the storage seam of the account lifecycle; repo_lifecycle_firestore.go implements it and the
// unit tests use an in-memory fake with the same precondition semantics.
type LifecycleRepo interface {
	// BeginDeletion (DeleteAccount): one transaction reads users/{uid} fresh and, unless the account is
	// already DELETING with job state, sets status DELETING, updatedAt, deletionRequestedAt and deletionJob{seq 0}
	// in a single write. A replay writes nothing. ErrNotFound when the profile is absent.
	BeginDeletion(ctx context.Context, uid string, now time.Time) (DeletionStart, error)
	// GetJobState reads users/{uid} fresh with its Firestore update time. ErrNotFound when absent.
	GetJobState(ctx context.Context, uid string) (Profile, time.Time, error)
	// SaveJobState writes users/{uid}.deletionJob (not updatedAt, not deletionRequestedAt) with a LastUpdateTime
	// precondition. ErrJobConflict when the doc changed since updateTime or no longer exists (Firestore
	// reports a missing document as a failed precondition); callers re-read to tell the two apart.
	SaveJobState(ctx context.Context, uid string, updateTime time.Time, job DeletionJob) error

	// CreateExport (RequestAccountExport): creates the PENDING doc, unless the uid already has one newer than
	// GiveUpBefore: exports are expensive, so a user runs one at a time. That existing doc is returned with replay=true
	// and nothing is written, so doc.ID can differ from p.ID. A replay of the same id returns the existing doc and writes
	// nothing. Exact under concurrent requests.
	CreateExport(ctx context.Context, p CreateExportParams) (doc ExportDoc, replay bool, err error)
	// GetExport reads exports/{id} fresh. ErrNotFound when absent.
	GetExport(ctx context.Context, id string) (ExportDoc, error)
	// SetExportStatus sets exports/{id}.status with a LastUpdateTime precondition. ErrJobConflict on a
	// lost precondition, which is also what a missing doc reports; callers re-read to tell the two apart.
	SetExportStatus(ctx context.Context, id string, status ExportStatus, updateTime time.Time) error
	// ClaimExport sets exports/{id}.leaseUntil with a LastUpdateTime precondition (status unchanged) and
	// returns the document's new update time, which the claimant uses for its later SetExportStatus. ErrJobConflict
	// when another delivery claimed or changed the doc since updateTime (a missing doc reports the same).
	ClaimExport(ctx context.Context, id string, updateTime, leaseUntil time.Time) (time.Time, error)
	// SaveExportJob writes exports/{id}.job and clears leaseUntil (so the continuation runs at once) with a
	// LastUpdateTime precondition, status unchanged. ErrJobConflict when the doc changed since updateTime or is gone.
	SaveExportJob(ctx context.Context, id string, updateTime time.Time, job ExportJob) error

	// Identity-step operations, each idempotent.
	// ListExports lists the uid's exports docs, Limit(limit).
	ListExports(ctx context.Context, uid string, limit int) ([]ExportDoc, error)
	// DeleteExportDocs deletes the docs in one batch (deletes = len(ids)); a missing doc is not an error.
	DeleteExportDocs(ctx context.Context, ids []string) error
	// DeletePrivate deletes up to limit docs of users/{uid}/private and returns the count.
	DeletePrivate(ctx context.Context, uid string, limit int) (int, error)
	// DeleteHandleIfOwned deletes handles/{handleLower} only when it points at uid.
	DeleteHandleIfOwned(ctx context.Context, handleLower, uid string) (HandleOutcome, error)
	// DeletePublicIDIfOwned deletes publicIds/{publicID} only when it points at uid ("" = nothing to do, HandleAbsent).
	// It runs in the identity step, so the lookup is gone before users/{uid} is.
	DeletePublicIDIfOwned(ctx context.Context, publicID, uid string) (HandleOutcome, error)
	// RemoveFromProtectedSet removes uid from privacy/protectedAuthors (a
	// field-level ArrayRemove; a missing set doc is success and is never created). Idempotent and unconditional.
	RemoveFromProtectedSet(ctx context.Context, uid string) error
	// DeleteQuotas deletes quotas/{uid}; a missing doc is success.
	DeleteQuotas(ctx context.Context, uid string) error
	// DeleteUserDoc deletes users/{uid} in one transaction only while it is still DELETING with
	// deletionJob.seq == seq; a missing doc is success; anything else is ErrJobConflict and nothing is deleted.
	// Always the last step.
	DeleteUserDoc(ctx context.Context, uid string, seq int64) error

	// Backstop queries (daily-maintenance), every one limited.
	// ListDeleting returns up to limit DELETING accounts whose deletionJob.progressAt <= noProgressSince, oldest
	// progress first, strictly after cursor (L-6). Accounts without job state are
	// not returned. Needs the composite index users(status, deletionJob.progressAt).
	ListDeleting(ctx context.Context, noProgressSince time.Time, after BackstopCursor, limit int) ([]Profile, error)
	// CountOverdueDeletions counts the accounts whose deletionRequestedAt <= requestedBefore, at most limit (one
	// aggregation query on the automatic single-field index). Only BeginDeletion writes the field and users/{uid} is
	// the last thing a deletion removes, so every match is a deletion still in progress (audit P1-3).
	CountOverdueDeletions(ctx context.Context, requestedBefore time.Time, limit int) (int64, error)
	// ListPendingExports returns up to limit PENDING exports with createdAt <= createdBefore, oldest first, strictly
	// after cursor (L-6). A leased (RUNNING in spirit) export is still PENDING, so
	// a crashed run is included once it is old enough. Needs the composite index exports(status, createdAt).
	ListPendingExports(ctx context.Context, createdBefore time.Time, after BackstopCursor, limit int) ([]ExportDoc, error)

	// GetProfile is Repo.GetProfile, used by the export job for the profile section and the DELETING check.
	GetProfile(ctx context.Context, uid string) (Profile, error)
}

// AccountLifecycle is what the Connect handler needs for the three account-lifecycle RPCs (flag, recent sign-in
// and proto conversion stay in server.go). *Lifecycle implements it.
type AccountLifecycle interface {
	// DeleteAccount starts (or replays) the deletion of uid's own account and returns deletion_requested_at.
	DeleteAccount(ctx context.Context, uid, idempotencyKey string) (time.Time, error)
	// RequestAccountExport starts (or replays) an export of uid's own data, as the JSON object.
	RequestAccountExport(ctx context.Context, uid, idempotencyKey string) (ExportView, error)
	// RequestAccountExportFormat is RequestAccountExport for an explicit format (ZIP or JSON).
	RequestAccountExportFormat(ctx context.Context, uid, idempotencyKey string, format ExportFormat) (ExportView, error)
	// GetAccountExport returns the status of uid's export; NOT_FOUND for anything else. withURL asks for a signed
	// download URL on a READY export; without it nothing is signed.
	GetAccountExport(ctx context.Context, uid, exportID string, withURL bool) (ExportView, error)
}

// ExportView is the client-facing view of an export.
type ExportView struct {
	ID     string
	Status ExportStatus
	Format ExportFormat
	// DownloadURL and URLExpiresAt are set only when Status is READY and the URL was asked for (withURL).
	DownloadURL  string
	URLExpiresAt time.Time
	ExpiresAt    time.Time
}
