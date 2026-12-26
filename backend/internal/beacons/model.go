package beacons

import (
	"context"
	"errors"
	"time"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/internal/communities"
	"github.com/dzeroth/dzeroth/backend/internal/graph"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/internal/location"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// Field limits in code points after trim and NFC (docs/beacons-plan.md section 3).
const (
	MinTitleRunes   = 1
	MaxTitleRunes   = 60
	MaxDetailsRunes = 300
	MinVenueRunes   = 1
	MaxVenueRunes   = 80
	MaxNoteRunes    = 140

	// MinDurationMin and MaxDurationMin bound duration_minutes.
	MinDurationMin = 15
	MaxDurationMin = 240
	// MinStartLead and MaxStartLead bound start_at relative to now.
	MinStartLead = 5 * time.Minute
	MaxStartLead = 30 * 24 * time.Hour
	// ExpireAfterStart is the Firestore TTL on expireAt, counted from start_at.
	ExpireAfterStart = 30 * 24 * time.Hour
	// StartedGrace is how long after its start a live plan stays in the discovery lists (ListBeacons, ListNearbyBeacons):
	// the lists read startAt >= now - StartedGrace and drop, in memory, any row already ENDED (a plan shorter than the
	// grace), so a plan that just began and can still be joined stays discoverable and an ended one is never served.
	StartedGrace = 30 * time.Minute
)

// Activity is the stored form of BeaconActivity.
type Activity string

// The seven activities.
const (
	ActivityCoffee   Activity = "coffee"
	ActivityMeal     Activity = "meal"
	ActivityStudy    Activity = "study"
	ActivitySports   Activity = "sports"
	ActivityWalk     Activity = "walk"
	ActivityShopping Activity = "shopping"
	ActivityOther    Activity = "other"
)

// Cost is the stored form of BeaconCost.
type Cost string

// The three cost expectations.
const (
	CostFree            Cost = "free"
	CostEveryonePaysOwn Cost = "everyone_pays_own"
	CostSplitEvenly     Cost = "split_evenly"
)

// ChatPref is the stored form of ChatPreference: an expectation shown on the beacon, never enforced.
type ChatPref string

// The three conversation preferences.
const (
	ChatQuiet       ChatPref = "quiet"
	ChatTaskFocused ChatPref = "task_focused"
	ChatOpen        ChatPref = "open_to_chat"
)

// Status is a beacon's state. Open, Full and Cancelled are stored; Ended is derived at read time and never stored.
type Status string

// The four statuses.
const (
	StatusOpen      Status = "open"
	StatusFull      Status = "full"
	StatusCancelled Status = "cancelled"
	StatusEnded     Status = "ended"
)

// EligibilityEveryone is the only eligibility at v1 (docs/beacons-plan.md D4).
const EligibilityEveryone = "everyone"

// Beacon is one beacons/{beaconId} document as the module sees it.
type Beacon struct {
	SeriesID    string
	Revision    int64
	ID          string
	OrganiserID string
	// CommunityID is "" for a public beacon.
	CommunityID   string
	Activity      Activity
	Title         string
	Details       string
	Venue         string
	StartAt       time.Time
	EndAt         time.Time
	DurationMin   int
	OpenSpots     int
	AcceptedCount int
	Cost          Cost
	ChatPref      ChatPref
	// Status is the stored status; read it through EffectiveStatus.
	Status Status
	// Hidden is the platform hide (opsctl): absent in storage means false. The organiser still sees a hidden beacon.
	Hidden bool
	// Counted: the plan is in its organiser's hosted number.
	Counted   bool
	CreatedAt time.Time
	UpdatedAt time.Time
	ExpireAt  time.Time
	// Area is the plan's optional catalogue area (Location P2): the organiser-chosen area of the meeting point. A zero
	// value (AreaID "") is no area.
	Area AreaFields
	// Recurrence is an optional weekly/biweekly schedule for community beacons (Phase 5, FEATURE_ETHICAL_ENGAGEMENT).
	Recurrence *Recurrence
}

// AreaFields is the stored plan area: areaId, cityId and nearAreaIds (the area and its catalogue neighbours, at most
// 1 + location.MaxNeighbours; a CITY area stores just itself), denormalised from the catalogue on every area write
// (area.go), so a Nearby read is one query. A zero value is no area.
type AreaFields struct {
	AreaID      string
	CityID      string
	NearAreaIDs []string
}

// EffectiveStatus is the status a reader sees at now: CANCELLED is final; otherwise ENDED from EndAt on; otherwise the
// stored OPEN or FULL.
func (b Beacon) EffectiveStatus(now time.Time) Status {
	if b.Status == StatusCancelled {
		return StatusCancelled
	}
	if !now.Before(b.EndAt) {
		return StatusEnded
	}
	return b.Status
}

// Membership roles and states of users/{uid}/beaconMemberships/{beaconId}.
const (
	RoleOrganiser   = "organiser"
	RoleParticipant = "participant"
	RoleRequester   = "requester"
	RoleNone        = "none"
)

// Participant states of beacons/{beaconId}/beaconParticipants/{uid} (the stored strings of ParticipantState).
// REQUESTED -> ACCEPTED | DECLINED | WITHDRAWN; ACCEPTED -> LEFT | REMOVED.
const (
	PStateRequested = "requested"
	PStateAccepted  = "accepted"
	PStateDeclined  = "declined"
	PStateWithdrawn = "withdrawn"
	PStateLeft      = "left"
	PStateRemoved   = "removed"
)

// canRequestAgain reports whether a (possibly absent, "") participant row lets its user request to join: a row that
// ended in DECLINED, WITHDRAWN, LEFT or REMOVED is reused; REQUESTED (already_requested) and ACCEPTED (a no-op success)
// are the caller's to answer.
func canRequestAgain(state string) bool {
	switch state {
	case "", PStateDeclined, PStateWithdrawn, PStateLeft, PStateRemoved:
		return true
	}
	return false
}

// Participant is one beacons/{beaconId}/beaconParticipants/{uid} row.
type Participant struct {
	BeaconID string
	UID      string
	State    string
	// Note is the requester's note (0-140 code points), shown to the organiser on REQUESTED rows only.
	Note        string
	RequestedAt time.Time
	RespondedAt time.Time
	// ExpireAt is the beacon's expireAt (the TTL on this collection group).
	ExpireAt time.Time
}

// ParticipantRow is a participant with their live profile row.
type ParticipantRow struct {
	Participant Participant
	User        identity.Profile
}

// ParticipantsPage is one page of ListParticipants, oldest first, with the opaque next token ("" = no more).
type ParticipantsPage struct {
	Rows          []ParticipantRow
	NextPageToken string
}

// MyBeaconsInput is a ListMyBeacons request after the transport layer. Role is RoleOrganiser, RoleParticipant (accepted
// and requested rows) or "" for all; Past selects beacons whose end passed, else the upcoming ones.
type MyBeaconsInput struct {
	Role      string
	Past      bool
	Limit     int32
	PageToken string
}

// SharedInput is a ListSharedBeacons request after the transport layer: the upcoming beacons the viewer and PeerUID are
// both in.
type SharedInput struct {
	PeerUID   string
	Limit     int32
	PageToken string
}

// ListParticipantsInput is a ListParticipants request after the transport layer: Requested selects the REQUESTED rows
// (organiser only), else the ACCEPTED ones.
type ListParticipantsInput struct {
	BeaconID  string
	Requested bool
	Limit     int32
	PageToken string
}

// Membership is one users/{uid}/beaconMemberships/{beaconId} row: the user's relationship with a beacon, holding no other
// user's uid (R3), so it may dangle after the organiser's erasure.
type Membership struct {
	BeaconID string
	// Role is RoleOrganiser, RoleParticipant or RoleRequester.
	Role string
	// State mirrors the beacon status for the organiser ("open", "cancelled") and the participant state otherwise.
	State string
	// PendingUntil is the beacon's endAt while Role is RoleRequester and State is requested, and zero otherwise: the
	// pending-request cap counts rows with pendingUntil > now, so a request on a beacon that ended stops counting (R10).
	PendingUntil time.Time
	CommunityID  string
	StartAt      time.Time
	EndAt        time.Time
	// ExpireAt is the beacon's expireAt (the row's own TTL), zero on a row written before the field existed.
	ExpireAt time.Time
}

// ViewerState is the caller's relationship with a beacon, so the client renders the right action without a second call.
type ViewerState struct {
	// Role is RoleOrganiser, RoleParticipant or RoleNone.
	Role string
	// ParticipantState is "" when the viewer never requested (PR 3 fills it).
	ParticipantState string
	CanRequest       bool
	CanWithdraw      bool
	CanLeave         bool
	CanManage        bool
	// QuickJoinAllowed: the caller may request with an empty note (FEATURE_BEACON_QUICK_JOIN, the organiser follows the
	// caller). Set by GetBeacon and the list reads (markQuickJoin, one batched lookup per page); false in the
	// participation answers.
	QuickJoinAllowed bool
	// Saved: the caller saved the beacon. Set by GetBeacon and ListSaved.
	Saved bool
}

// View is one beacon as the caller may see it: the beacon with its effective status, the organiser's live profile row and
// the caller's state.
type View struct {
	CatalogVersion int64
	Beacon         Beacon
	Organiser      identity.Profile
	Viewer         ViewerState
	// Area is the plan area's catalogue entry for the label (Beacon.area), nil when the plan has none, the catalogue
	// does not know the id or FEATURE_LOCATION is globally off. A retired area still resolves.
	Area *location.Area
}

// CreateInput is a CreateBeacon request after the transport layer. Exactly one of CommunityID and Public is set.
type CreateInput struct {
	Recurrence  *Recurrence
	previousID  string
	Key         string
	CommunityID string
	Public      bool
	Activity    Activity
	Title       string
	Details     string
	Venue       string
	StartAt     time.Time
	DurationMin int
	OpenSpots   int
	Cost        Cost
	ChatPref    ChatPref
	// AreaID is the optional catalogue area of the meeting point ("" = none, Location P2).
	AreaID string
}

// UpdateInput is an UpdateBeacon request: a nil field is unchanged. StartAt, DurationMin and Cost (F28) may change only
// before the beacon starts; Audience (F28b) may only widen.
type UpdateInput struct {
	ExpectedRevision *int64
	Key              string
	BeaconID         string
	Title            *string
	Details          *string
	Venue            *string
	OpenSpots        *int
	StartAt          *time.Time
	DurationMin      *int
	Cost             *Cost
	Audience         *AudienceInput
	// AreaID (Location P2): nil = unchanged, "" = remove the area, else a catalogue id.
	AreaID *string
}

// AudienceInput is an UpdateBeacon audience as sent (F28b), the CreateBeacon shape: exactly one of CommunityID and Public
// (Public false and no community is VALIDATION "audience").
type AudienceInput struct {
	CommunityID string
	Public      bool
}

// ListInput is a ListBeacons request after the transport layer. Exactly one of CommunityID and Public is set; a zero
// From means now, a zero Before no end; an empty Activity means every activity.
type ListInput struct {
	CommunityID string
	Public      bool
	Activity    Activity
	From        time.Time
	Before      time.Time
	Limit       int32
	PageToken   string
}

// Page is one page of views, soonest first, and the opaque next token ("" = no more; a page may be short while it is set,
// R8).
type Page struct {
	Views         []View
	NextPageToken string
}

// Outcome is how a repository write ended; the service logs it.
type Outcome int

const (
	// Written: the documents changed.
	Written Outcome = iota
	// Replayed: the idempotency record already existed and answered; nothing was written.
	Replayed
	// Unchanged: only the idempotency document was written.
	Unchanged
)

// Errors of the repository and the rules, mapped to Connect codes by the service only.
var (
	// ErrNotFound is the one cause-blind answer for a beacon the caller cannot see (missing, hidden, a block either way).
	ErrNotFound = errors.New("beacons: beacon not found")
	// ErrKeyReused: the idempotency key was used for a different request body.
	ErrKeyReused = errors.New("beacons: idempotency key reused")
	// ErrOpenLimit: the organiser holds BEACONS_MAX_OPEN_PER_USER live OPEN or FULL beacons.
	ErrOpenLimit = errors.New("beacons: open beacon limit reached")
	// ErrSpotsLimit: open_spots is above BEACONS_MAX_OPEN_SPOTS.
	ErrSpotsLimit = errors.New("beacons: open spots limit reached")
	// ErrNotOrganiser: an organiser-only action by someone else.
	ErrNotOrganiser = errors.New("beacons: not the organiser")
	// ErrNotMember: a community beacon and the caller is not a JOINED member (none or banned).
	ErrNotMember = errors.New("beacons: not a member of the community")
	// ErrEnded: a mutation on a beacon whose end time passed.
	ErrEnded = errors.New("beacons: beacon ended")
	// ErrStarted: UpdateBeacon changing start_at, duration or cost once the beacon has started (F28).
	ErrStarted = errors.New("beacons: beacon started")
	// ErrEditRows: a reschedule or a widening would rewrite more participant rows than one transaction may hold (F28).
	ErrEditRows = errors.New("beacons: too many participant rows to reschedule")
	// ErrAudienceNarrowing: UpdateBeacon moving a public beacon into a community (F28b: widen only).
	ErrAudienceNarrowing = errors.New("beacons: audience can only be widened")
	// ErrAudienceIncompatible: UpdateBeacon moving a community beacon into another community (F28b).
	ErrAudienceIncompatible = errors.New("beacons: audience cannot move to another community")
	// ErrCancelled: a mutation on a cancelled beacon.
	ErrCancelled = errors.New("beacons: beacon cancelled")
	// ErrFull: a request or an accept while every seat is taken.
	ErrFull = errors.New("beacons: beacon full")
	// ErrAlreadyRequested: a request while a REQUESTED row exists.
	ErrAlreadyRequested = errors.New("beacons: already requested")
	// ErrNotRequested: a withdraw or a response without a REQUESTED row.
	ErrNotRequested = errors.New("beacons: not requested")
	// ErrNotParticipant: a leave or a removal without an ACCEPTED row.
	ErrNotParticipant = errors.New("beacons: not a participant")
	// ErrPendingLimit: the requester holds BEACONS_MAX_PENDING_REQUESTS live requests.
	ErrPendingLimit = errors.New("beacons: pending request limit reached")
	// ErrOrganiser: the organiser asked to join their own beacon.
	ErrOrganiser = errors.New("beacons: the organiser cannot join")
	// ErrNoteRequired: an empty note under FEATURE_BEACON_QUICK_JOIN from a caller the organiser does not follow.
	ErrNoteRequired = errors.New("beacons: note required")
	// ErrNearbyIndex: Firestore refused a Nearby query for a missing or building composite index (FAILED_PRECONDITION on
	// a real project; the emulator needs none). The service degrades to an empty page and logs a warning.
	ErrNearbyIndex = errors.New("beacons: nearby index not ready")
)

// RequestParams is one RequestToJoin write. Now decides the beacon's state and stamps requestedAt.
//
// Precheck, when set, runs inside the transaction after the idempotency lookup missed and after the beacon and the
// caller's row were checked (organiser, ended, cancelled, full, already requested, accepted), just before the pending
// count: only a request that would be written runs it, a replay never does, and its error refuses the write.
type RequestParams struct {
	UID, BeaconID, IdemKey, RequestHash, Note string
	MaxPending                                int
	Now                                       time.Time
	Precheck                                  func(context.Context) error
}

// ParticipantResult is what the five participation writes answer: the beacon and the caller's (or the target's)
// participant row as stored, or as they are now on a replay.
type ParticipantResult struct {
	Outcome     Outcome
	Beacon      Beacon
	Participant Participant
}

// RespondParams is one RespondToJoinRequest write by the organiser UID on TargetUID's REQUESTED row. Precheck, when
// set, runs inside the transaction after the idempotency lookup missed, using the locked beacon?s community ID: a replay of a
// committed answer never runs it (the stored outcome stands), and its error refuses the write.
type RespondParams struct {
	UID, BeaconID, TargetUID, IdemKey, RequestHash string
	Accept                                         bool
	Now                                            time.Time
	Precheck                                       func(context.Context, *firestore.Transaction, string) error
}

// StateParams is one Withdraw (TargetUID == UID), Leave (TargetUID == UID) or Remove (UID is the organiser) write.
type StateParams struct {
	precheck                                       func(context.Context, *firestore.Transaction, string, string, string) error
	UID, BeaconID, TargetUID, IdemKey, RequestHash string
	Now                                            time.Time
}

// MembershipQuery is one ListMemberships read of users/{UID}/beaconMemberships: Roles filters the role (nil = all); Past
// selects endAt < Now (most recent first) else endAt >= Now (soonest first); resumes after (AfterEndAt, AfterID).
type MembershipQuery struct {
	UID        string
	Roles      []string
	Past       bool
	Now        time.Time
	AfterEndAt time.Time
	AfterID    string
	Limit      int
}

// ParticipantQuery is one ListParticipants read: the rows of BeaconID in State, oldest first (respondedAt for ACCEPTED,
// requestedAt for REQUESTED), resuming after (AfterAt, AfterUID).
type ParticipantQuery struct {
	BeaconID string
	State    string
	AfterAt  time.Time
	AfterUID string
	Limit    int
}

// CreateParams is one CreateBeacon write. Beacon carries every field but Status, AcceptedCount and the timestamps, which
// the repository sets.
type CreateParams struct {
	previousID                    string
	precheck                      func(context.Context, *firestore.Transaction, string, string, string) error
	UID, ID, IdemKey, RequestHash string
	Beacon                        Beacon
	MaxOpenPerUser                int
}

// CreateResult is what Repo.Create answers: the beacon as stored, or as it is now on a replay.
type CreateResult struct {
	Outcome Outcome
	Beacon  Beacon
}

// UpdateParams is one UpdateBeacon write. Now decides ENDED and, for StartAt, DurationMin and Cost, STARTED. MaxEditRows
// bounds the participant rows a reschedule or a widening rewrites in its transaction (ErrEditRows above it).
// AudienceCommunityID (F28b) is the requested communityId ("" = public; nil = unchanged), compared with the stored one by
// audienceMove inside the transaction: a narrowing or incompatible move refuses and writes nothing.
type UpdateParams struct {
	ExpectedRevision                    *int64
	UID, BeaconID, IdemKey, RequestHash string
	Title, Details, Venue               *string
	OpenSpots                           *int
	StartAt                             *time.Time
	DurationMin                         *int
	Cost                                *Cost
	AudienceCommunityID                 *string
	// Area (Location P2) is the requested plan area, nil = unchanged; a zero AreaFields removes the stored one. The stored
	// areaId resent is not a change (nothing written, even when the catalogue neighbours moved since).
	Area        *AreaFields
	MaxEditRows int
	Now         time.Time
}

// UpdateResult is what Repo.Update answers: the beacon after the write (or as it is now on a replay). Rescheduled is set
// on a Written outcome that changed start_at, duration or cost; Accepted then holds the uids ACCEPTED at that commit (the
// people the change is announced to). Widened is set on a Written outcome that made a community beacon public (F28b); it
// announces nothing.
type UpdateResult struct {
	Outcome     Outcome
	Beacon      Beacon
	Rescheduled bool
	Widened     bool
	Accepted    []string
	// PreviousStartAt is the start before this write when it moved; zero otherwise (duration or cost only, a replay).
	PreviousStartAt time.Time
}

// CancelParams is one CancelBeacon write. Now decides ENDED.
type CancelParams struct {
	UID, BeaconID, IdemKey, RequestHash string
	Now                                 time.Time
	// Stage, when set, runs on the Written path only, after every read of the transaction and before its commit, with
	// the transaction's batch and the beacon as read inside it (the cancellation outbox item, B07). It may run once per
	// transaction attempt; the last attempt's call is the one that commits.
	Stage func(b store.Batch, before Beacon)
}

// CancelResult is what Repo.Cancel answers.
type CancelResult struct {
	Outcome Outcome
	Beacon  Beacon
}

// ListQuery is one ListByAudience read: communityId == CommunityID ("" = public), activity == Activity when set, status in
// [open, full], startAt >= From and, when Before is set, < Before, ordered by startAt then id, resuming after
// (AfterStartAt, AfterID) when AfterID is set, at most Limit docs.
type ListQuery struct {
	CommunityID  string
	Activity     Activity
	From         time.Time
	Before       time.Time
	AfterStartAt time.Time
	AfterID      string
	Limit        int
}

// Repo is the storage of the write path and the raw reads (FirestoreRepo in production). Every mutation is one
// transaction that reads the idempotency document first (a replay returns there) and writes it last.
type Repo interface {
	CheckIn(context.Context, StateParams, CancelOutbox) (time.Time, error)
	Create(ctx context.Context, p CreateParams) (CreateResult, error)
	Update(ctx context.Context, p UpdateParams) (UpdateResult, error)
	Cancel(ctx context.Context, p CancelParams) (CancelResult, error)
	// Get reads beacons/{id} outside any transaction: ErrNotFound when it does not exist. It does not decide who may see
	// the beacon; the service applies the visibility rules.
	Get(ctx context.Context, id string) (Beacon, error)
	// ListByAudience runs ListQuery (reads = docs returned, minimum 1). Hidden beacons are returned; filtering is the
	// service's.
	ListByAudience(ctx context.Context, q ListQuery) ([]Beacon, error)
	// ListNearby runs NearbyQuery (reads = docs returned, minimum 1); hidden beacons are returned. ErrNearbyIndex when
	// Firestore refuses the query for a missing or building composite index.
	ListNearby(ctx context.Context, q NearbyQuery) ([]Beacon, error)
	// CountNearby counts NearbyQuery's matches (From only; no cursor), at most q.Limit: one aggregation read per 1,000
	// index entries. ErrNearbyIndex as ListNearby.
	CountNearby(ctx context.Context, q NearbyQuery) (int64, error)
	// ListHosted runs HostedQuery (reads = docs returned, minimum 1), upcoming by end, past newest first; community and
	// hidden beacons are returned.
	ListHosted(ctx context.Context, q HostedQuery) ([]Beacon, error)
	// ListHostedAmong and ParticipantStates are the two queries of ListCommonGround (repo_common.go).
	ListHostedAmong(ctx context.Context, uids []string, now time.Time, limit int) ([]Beacon, error)
	ParticipantStates(ctx context.Context, beaconID string, uids []string) (map[string]string, error)
	// HostedCount is how many counted beacons uid has, live ones included (1 read).
	HostedCount(ctx context.Context, uid string) (int64, error)
	// Saved is uid's saved plans: the end of each by its beacon id (1 read).
	Saved(ctx context.Context, uid string) (map[string]time.Time, error)
	// SetSaved saves a plan or takes it off; ErrSavedLimit at savedMax.
	SetSaved(ctx context.Context, p SavedParams) error

	// Participation (PR 3): one transaction each, idempotency first, the beacon and the participant row read before any
	// write, acceptedCount and status kept on the beacon.
	Request(ctx context.Context, p RequestParams) (ParticipantResult, error)
	Withdraw(ctx context.Context, p StateParams) (ParticipantResult, error)
	Respond(ctx context.Context, p RespondParams) (ParticipantResult, error)
	Leave(ctx context.Context, p StateParams) (ParticipantResult, error)
	Remove(ctx context.Context, p StateParams) (ParticipantResult, error)
	// GetParticipant reads one participant row outside any transaction: ErrNotFound when there is none.
	GetParticipant(ctx context.Context, beaconID, uid string) (Participant, error)
	// GetParticipants reads uid's own participant row on each of beaconIDs in one GetAll, keyed by beacon id; a beacon
	// without a row is absent from the map.
	GetParticipants(ctx context.Context, uid string, beaconIDs []string) (map[string]Participant, error)
	// ListMemberships runs MembershipQuery (reads = rows returned, minimum 1).
	ListMemberships(ctx context.Context, q MembershipQuery) ([]Membership, error)
	// GetMemberships reads uid's own beaconMemberships rows for beaconIDs in one GetAll, keyed by beacon id; a beacon
	// without a row is absent from the map.
	GetMemberships(ctx context.Context, uid string, beaconIDs []string) (map[string]Membership, error)
	// GetBeacons reads the named beacons in one GetAll; missing ids are absent from the map.
	GetBeacons(ctx context.Context, ids []string) (map[string]Beacon, error)
	// ListParticipants runs ParticipantQuery (reads = rows returned, minimum 1).
	ListParticipants(ctx context.Context, q ParticipantQuery) ([]Participant, error)
}

// Service is everything the BeaconService handlers call for the RPCs this PR implements.
type Service interface {
	// CreateBeacon creates a beacon organised by uid. A replay and a beacon at the cap write nothing.
	CreateBeacon(ctx context.Context, uid string, in CreateInput) (View, error)
	// UpdateBeacon changes the set fields of one of uid's OPEN or FULL beacons.
	UpdateBeacon(ctx context.Context, uid string, in UpdateInput) (View, error)
	// CancelBeacon cancels one of uid's OPEN or FULL beacons; already CANCELLED is success with the idempotency doc only
	// (plus, like a replay, a re-run of a still-present cancellation outbox item).
	CancelBeacon(ctx context.Context, uid, key, beaconID string) error
	// SetSaved puts a beacon on uid's private list, or takes it off.
	SetSaved(ctx context.Context, uid, key, beaconID string, saved bool) error
	// ListSaved returns uid's saved beacons that have not ended, soonest first.
	ListSaved(ctx context.Context, uid string) ([]View, error)
	// GetBeacon returns one beacon as viewer may see it.
	GetBeacon(ctx context.Context, viewer, beaconID string) (View, error)
	// ListBeacons returns a page of OPEN and FULL beacons of one audience, soonest first.
	ListBeacons(ctx context.Context, viewer string, in ListInput) (Page, error)

	// Participation (PR 3). Each proves the caller may see the beacon first (NOT_FOUND / not_member), then applies the
	// proto's rules; the organiser-only ones answer FORBIDDEN not_organiser to anyone else.
	RequestToJoin(ctx context.Context, uid, key, beaconID, note string) (ViewerState, error)
	WithdrawJoinRequest(ctx context.Context, uid, key, beaconID string) error
	RespondToJoinRequest(ctx context.Context, uid, key, beaconID, targetUID string, accept bool) (View, error)
	LeaveBeacon(ctx context.Context, uid, key, beaconID string) error
	RemoveParticipant(ctx context.Context, uid, key, beaconID, targetUID string) (View, error)
	// ListMyBeacons returns a page of the caller's own beacons (organised, requested, accepted) from their membership
	// rows: upcoming soonest first or past most recent first; rows whose beacon is gone or hidden are dropped (R13).
	ListMyBeacons(ctx context.Context, uid string, in MyBeaconsInput) (Page, error)
	// ListParticipants returns a page of a beacon's ACCEPTED rows (organiser and accepted participants) or REQUESTED rows
	// with notes (organiser only), oldest first.
	ListParticipants(ctx context.Context, viewer string, in ListParticipantsInput) (ParticipantsPage, error)
	// Previews returns the live preview of each plan viewer may see, keyed by beacon id (an id that is absent is
	// "Plan unavailable"), in one batch read. The consumer is the post embed (FEATURE_POST_BEACON_EMBED).
	Previews(ctx context.Context, viewer string, beaconIDs []string) (map[string]PlanPreview, error)
	// EmbedTarget returns the plan uid may share on a post: their own, not hidden, OPEN or FULL (ErrNotFound,
	// ErrCancelled or ErrEnded otherwise); FEATURE_BEACONS must be on for uid.
	EmbedTarget(ctx context.Context, uid, beaconID string) (PlanPreview, error)
	// ListShared returns the upcoming beacons viewer and in.PeerUID are both in (organiser or ACCEPTED), soonest first,
	// for the chat strip (FEATURE_CHAT_SHARED_PLANS, gated by the handler). Read-only over existing data.
	ListShared(ctx context.Context, viewer string, in SharedInput) (Page, error)
	// ListNearby returns a page of public OPEN and FULL beacons in one area (Explore Nearby, Location P2), soonest first,
	// with the K-anonymous count on the first page. FEATURE_LOCATION on for viewer is checked here, before any read.
	ListNearby(ctx context.Context, viewer string, in NearbyInput) (NearbyPage, error)
	// ListAreaPlanCounts returns the K-anonymous count of every catalogue area that has plans, by id, at most areaCountsTTL
	// old. FEATURE_LOCATION on for viewer is checked here, before any read.
	ListAreaPlanCounts(ctx context.Context, viewer string) ([]AreaPlanCount, error)
	// ListHosted returns the public plans of one user and, UPCOMING, how many they have hosted. NOT_FOUND for a user who is
	// missing, not ACTIVE or across a block.
	ListHosted(ctx context.Context, viewer string, in HostedInput) (HostedPage, error)
	// CheckInBeacon verifies that uid is an ACCEPTED participant during the plan window and records attendance.
	CheckInBeacon(ctx context.Context, uid, key, beaconID string) (time.Time, error)
}

// Limits are the caps the service needs, from config (BeaconsConfig).
type Limits struct {
	MaxOpenPerUser     int
	MaxPendingRequests int
	MaxOpenSpots       int
	// NearbyKMin is LOCATION_NEARBY_K_MIN: the live-plan count from which ListNearbyBeacons shows a number (below it
	// "a few"). 0 means DefaultNearbyKMin.
	NearbyKMin int
}

// IDSource issues beacon ids (a Snowflake node). *snowflake.Node satisfies it.
type IDSource interface {
	Generate() string
}

// TxCommunityReader reads community status and membership in the acceptance transaction.
type TxCommunityReader interface {
	MemberInTx(ctx context.Context, tx *firestore.Transaction, communityID, uid string) (communities.MemberState, error)
	GetInTx(context.Context, *firestore.Transaction, string) (communities.Community, error)
}

// Deps is everything New needs.
type Deps struct {
	TxProfiles    identity.TxProfiles
	TxGraph       graph.TxReader
	TxCommunities TxCommunityReader
	Repo          Repo
	Directory     identity.Directory
	// Graph is the viewer's social context (cache-first, 60 s): a block in either direction hides a beacon.
	Graph graph.Reader
	// Communities answers the viewer's role in a community-audience beacon's community (cache-first, 60 s).
	Communities communities.Reader
	// CommunityFlags is the FEATURE_COMMUNITIES gate a community audience adds (the same registry as the beacons flag).
	CommunityFlags FlagChecker
	// Flags is the beacons sub-flag gate the service reads itself (FEATURE_BEACON_QUICK_JOIN, and FEATURE_BEACONS for
	// ViewerState.quick_join_allowed); the same registry as CommunityFlags. Nil is off for everyone.
	Flags FlagChecker
	// Follows answers "which of these organisers follow the viewer" (graph.FollowLookup: the follow edges, cache-first,
	// batched) for the one-tap join (FEATURE_BEACON_QUICK_JOIN). Nil is "nobody follows": no read, quick_join_allowed
	// false, and an empty note under the flag is note_required.
	Follows graph.FollowLookup
	IDs     IDSource
	// CursorKey seals the page tokens of ListBeacons (cfg.CursorHMACKey).
	CursorKey []byte
	Limits    Limits
	// Events is the outbound seam (notifications); nil drops every event.
	Events Events
	// Outbox makes the cancellation notices durable (B07): an item staged in the cancel transaction, removed once every
	// notice was handed off, re-run by the outbox sweep otherwise. Nil (or a nil Events) keeps the best-effort notice.
	Outbox CancelOutbox
	// Areas is the location catalogue (in memory, no I/O) for plan areas and Nearby (Location P2). Nil refuses every
	// non-empty area_id (VALIDATION "area_id") and labels nothing.
	Areas location.Catalog
	// MyArea reads the caller's stored area for ListNearbyBeacons without an area_id (location.Reader, 1 read). Nil is
	// "no area" (area_not_set).
	MyArea location.Reader
	// Now is the clock; nil means time.Now.
	Now func() time.Time
}

// ParticipationEvent is one join request (ParticipantUID asked OrganiserUID) or one acceptance (OrganiserUID accepted
// ParticipantUID). At is the transaction time.
type ParticipationEvent struct {
	BeaconID, OrganiserUID, ParticipantUID string
	At                                     time.Time
}

// UpdateEvent is one change of start, duration or cost (F28) with the participants accepted at that commit (at most
// Limits.MaxOpenSpots). At is the commit time (the beacon's updatedAt), unique per edit.
type UpdateEvent struct {
	BeaconID, OrganiserUID string
	ParticipantUIDs        []string
	At                     time.Time
	// PreviousStartAt and StartAt are set together when the start moved, zero otherwise.
	PreviousStartAt, StartAt time.Time
}

// CancelEvent is one cancellation with the participants accepted at that moment (at most Limits.MaxOpenSpots).
type CancelEvent struct {
	BeaconID, OrganiserUID string
	ParticipantUIDs        []string
	At                     time.Time
	// HostGone: the plan goes with its organiser's account, so whoever is told must not need that account.
	HostGone bool
}

// Events is the module's outbound seam (docs/beacons-plan.md PR 5, R23): called after a commit whose Outcome is
// Written, never on a replay or a no-op, never inside a transaction. The one exception is
// Cancelled, which the cancellation outbox may also re-run (the sweep, or a replayed or no-op CancelBeacon whose item
// is still present) and the eraser fires for the plans still to come of an account being deleted: it must be safe to
// repeat. A decline, a withdraw, a leave, a remove and an update of title, details, venue or open_spots fire nothing; an update that changes start, duration or cost fires Updated. The composition root adapts it to notifications.Emitter.
type Events interface {
	// JoinRequested: ParticipantUID asked to join; the organiser is told.
	JoinRequested(ctx context.Context, e ParticipationEvent)
	// RequestAccepted: the organiser accepted ParticipantUID; the participant is told.
	RequestAccepted(ctx context.Context, e ParticipationEvent)
	// Cancelled: the organiser cancelled; each accepted participant is told. An error means some participants' notices
	// were not handed off; the caller runs it again later (the cancellation outbox), so it must be safe to repeat (the
	// notification row id is deterministic per beacon and recipient).
	Cancelled(ctx context.Context, e CancelEvent) error
	// Updated: the organiser changed the start, duration or cost; each accepted participant is told once per edit
	// (F28). Best effort, like JoinRequested: an error is logged by the caller and never fails the committed update.
	Updated(ctx context.Context, e UpdateEvent) error
}
