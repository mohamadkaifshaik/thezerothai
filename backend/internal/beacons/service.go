package beacons

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"strconv"
	"time"

	"connectrpc.com/connect"
	"golang.org/x/sync/errgroup"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/internal/communities"
	"github.com/dzeroth/dzeroth/backend/internal/graph"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/idempotency"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/mw"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// Request-line fields: counts and enums only, never a beacon id, title or venue.
const (
	fieldOp      = "beacon_op"
	fieldOutcome = "outcome"

	outcomeDone       = "done"
	outcomeReplay     = "replay"
	outcomeNoop       = "noop"
	outcomeNotFound   = "rejected:not_found"
	outcomeContention = "contention"

	// LIMIT_REACHED metadata["limit"] values (beacons.proto header).
	limitOpen         = "beacons_open"
	limitSaved        = "saved_beacons"
	limitParticipants = "beacon_participants"
	limitPending      = "beacon_requests_pending"
	limitEditRows     = "beacon_edit_rows"

	// notFoundText is the one message of every NOT_FOUND this module answers (byte-identical for every cause).
	notFoundText = "beacon not found"
)

type service struct {
	d      Deps
	now    func() time.Time
	counts areaCounts
}

// New builds the beacons service. It never touches Firestore itself; the flag gate is the handler's (Guard), before this
// runs.
func New(d Deps) Service {
	now := d.Now
	if now == nil {
		now = time.Now
	}
	return &service{d: d, now: now}
}

var _ Service = (*service)(nil)

func notFound() *apierr.Error {
	return apierr.New(connect.CodeNotFound, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, notFoundText)
}

// forbidden is PERMISSION_DENIED + FORBIDDEN with metadata["reason"] = reason (not_organiser, not_member, blocked). The
// message is fixed and generic: the client branches on the reason.
func forbidden(reason string) *apierr.Error {
	return apierr.New(connect.CodePermissionDenied, commonv1.ErrorReason_ERROR_REASON_FORBIDDEN, "you cannot do that with this beacon").
		WithMeta("reason", reason)
}

// stateConflict is FAILED_PRECONDITION with metadata["reason"] = reason (ended, cancelled, full, ...).
func stateConflict(reason string) *apierr.Error {
	return apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "the beacon state does not allow that").
		WithMeta("reason", reason)
}

func limitReached(limit, message string) *apierr.Error {
	return apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_LIMIT_REACHED, message).WithMeta("limit", limit)
}

// canonical request bodies for IDEMPOTENCY_KEY_REUSED: every field as sent, an unset optional distinct from its zero value.
func optString(s *string) string {
	if s == nil {
		return "unset"
	}
	return strconv.Quote(*s)
}

func optInt(n *int) string {
	if n == nil {
		return "unset"
	}
	return strconv.Itoa(*n)
}

// createHash is the CreateBeacon request hash. Without an area it is the pre-P2 string byte for byte, so a retry in flight
// across a deploy still matches its stored idempotency record.
func createHash(b Beacon) string {
	s := fmt.Sprintf("community=%s|activity=%s|title=%q|details=%q|venue=%q|start=%d|duration=%d|spots=%d|cost=%s|chat=%s",
		b.CommunityID, b.Activity, b.Title, b.Details, b.Venue, b.StartAt.UnixMicro(), b.DurationMin, b.OpenSpots, b.Cost, b.ChatPref)
	if r := b.Recurrence; r != nil {
		s += fmt.Sprintf("|repeat=%s,%d,%s", r.Frequency, r.DayOfWeek, r.TimeUTC)
	}
	if b.Area.AreaID != "" {
		s += "|area=" + b.Area.AreaID
	}
	return idempotency.HashRequest(s)
}

// updateHash is the UpdateBeacon request hash. Without start_at, duration and cost it is the pre-F28 string byte for
// byte, without an audience the pre-F28b one and without an area the pre-P2 one, so a retry in flight across a deploy
// still matches its stored idempotency record. audience is the requested communityId ("" = public), nil when unset; area
// is the requested area id ("" = remove), nil when unset.
func updateHash(beaconID string, title, details, venue *string, spots *int, sched schedule, audience, area *string) string {
	s := fmt.Sprintf("beacon_id=%s|title=%s|details=%s|venue=%s|open_spots=%s", beaconID, optString(title), optString(details), optString(venue), optInt(spots))
	if sched.set() {
		start := "unset"
		if sched.start != nil {
			start = strconv.FormatInt(sched.start.UnixMicro(), 10)
		}
		cost := "unset"
		if sched.cost != nil {
			cost = string(*sched.cost)
		}
		s += fmt.Sprintf("|start=%s|duration=%s|cost=%s", start, optInt(sched.duration), cost)
	}
	if audience != nil {
		a := "public"
		if *audience != "" {
			a = "c:" + *audience
		}
		s += "|audience=" + a
	}
	if area != nil {
		s += "|area=" + strconv.Quote(*area)
	}
	return idempotency.HashRequest(s)
}

// schedule is the F28 part of an UpdateBeacon request: the start (UTC, microseconds, the stored precision), the duration
// and the cost, each nil when unchanged.
type schedule struct {
	start    *time.Time
	duration *int
	cost     *Cost
}

func (s schedule) set() bool { return s.start != nil || s.duration != nil || s.cost != nil }

// normalizeSchedule validates the F28 fields of in at now (the CreateBeacon rules, VALIDATION naming the field) and
// returns them normalized.
func normalizeSchedule(in UpdateInput, now time.Time) (schedule, error) {
	var out schedule
	if in.StartAt != nil {
		if err := validateStart(*in.StartAt, now); err != nil {
			return schedule{}, err
		}
		start := in.StartAt.UTC().Truncate(time.Microsecond)
		out.start = &start
	}
	if in.DurationMin != nil {
		if err := validateDuration(*in.DurationMin); err != nil {
			return schedule{}, err
		}
		d := *in.DurationMin
		out.duration = &d
	}
	if in.Cost != nil {
		if *in.Cost == "" {
			return schedule{}, apierr.Validation("cost", "cost must be set")
		}
		c := *in.Cost
		out.cost = &c
	}
	return out, nil
}

func cancelHash(beaconID string) string { return idempotency.HashRequest("beacon_id=" + beaconID) }

// profile is the caller's live row, cache-first (the account-status interceptor has just loaded it).
func (s *service) profile(ctx context.Context, uid string) (identity.Profile, error) {
	profiles, err := s.d.Directory.GetProfiles(ctx, []string{uid})
	if err != nil {
		return identity.Profile{}, logger.RedactErr(fmt.Errorf("beacons: load profile: %w", err), uid)
	}
	p, ok := profiles[uid]
	if !ok {
		return identity.Profile{}, apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_PROFILE_REQUIRED, "create a profile first")
	}
	return p, nil
}

// social is uid's cached social context; a nil Graph is an empty one (unit wirings).
func (s *service) social(ctx context.Context, uid string) (graph.Snapshot, error) {
	if s.d.Graph == nil {
		return graph.Snapshot{}, nil
	}
	snap, err := s.d.Graph.Snapshot(ctx, uid)
	if err != nil {
		return graph.Snapshot{}, logger.RedactErr(fmt.Errorf("beacons: load graph: %w", err), uid)
	}
	return snap, nil
}

// requireMember is the community-audience gate: FEATURE_COMMUNITIES (on for the caller when mustBeOn, else not globally
// off), then communityVerdict. write marks a path that adds to the community (CreateBeacon, RequestToJoin, an ACCEPT).
func (s *service) requireMember(ctx context.Context, uid, communityID string, mustBeOn, write bool) error {
	if err := GuardCommunities(ctx, s.d.CommunityFlags, uid, mustBeOn); err != nil {
		return err
	}
	return s.communityVerdict(ctx, uid, communityID, write)
}

// communityVerdict is uid's standing in a community, the flag aside, mirroring communities.PostGate.Admit: the
// community (cache-first, 60 s), then uid's role (cached). A missing community is the one ErrNotFound, the same answer
// as SUSPENDED, so nobody can tell deleted from suspended. On a write the community state decides first, whatever the
// role: SUSPENDED is ErrNotFound for everyone (the platform took it offline), ARCHIVED is COMMUNITY_STATE
// community_archived (communities.StateConflict). On a read SUSPENDED is ErrNotFound to everyone but the community's
// owner. Then a nil reader or a role other than owner, moderator or member (none, banned) is ErrNotMember (fail
// closed). Any other error is returned (not a refusal).
func (s *service) communityVerdict(ctx context.Context, uid, communityID string, write bool) error {
	if s.d.Communities == nil {
		return ErrNotMember
	}
	c, err := s.d.Communities.Get(ctx, communityID)
	if err != nil {
		if errors.Is(err, communities.ErrNotFound) {
			return ErrNotFound
		}
		return logger.RedactErr(fmt.Errorf("beacons: community: %w", err), uid, communityID)
	}
	if write && c.Status == communities.StatusSuspended {
		return ErrNotFound
	}
	if write && c.Status == communities.StatusArchived {
		return communities.StateConflict(communities.StateArchived)
	}
	role, err := s.d.Communities.Role(ctx, communityID, uid)
	if err != nil {
		if errors.Is(err, communities.ErrNotFound) {
			return ErrNotFound
		}
		return logger.RedactErr(fmt.Errorf("beacons: community role: %w", err), uid, communityID)
	}
	if c.Status == communities.StatusSuspended && role != communities.RoleOwner {
		return ErrNotFound
	}
	switch role {
	case communities.RoleOwner, communities.RoleModerator, communities.RoleMember:
		return nil
	}
	return ErrNotMember
}

// communityVerdictWorkers bounds the community lookups of one page in flight.
const communityVerdictWorkers = 5

// communityVerdicts answers communityVerdict (read) for each distinct community of a list page: true renders. A refusal
// (not a member, suspended, missing, FEATURE_COMMUNITIES globally off) is false; any other error fails the page.
func (s *service) communityVerdicts(ctx context.Context, uid string, cids []string) (map[string]bool, error) {
	out := make(map[string]bool, len(cids))
	if len(cids) == 0 || s.d.CommunityFlags == nil || s.d.CommunityFlags.GloballyOff(communities.FlagName) {
		return out, nil
	}
	errs := make([]error, len(cids))
	// The first one alone: it fills the caller's memberships (cached), which every other verdict then reads from there.
	errs[0] = s.communityVerdict(ctx, uid, cids[0], false)
	var g errgroup.Group
	g.SetLimit(communityVerdictWorkers)
	for i, cid := range cids[1:] {
		g.Go(mw.RecoverGo(ctx, slog.Default(), "beacons/community_verdict", func() error {
			errs[i+1] = s.communityVerdict(ctx, uid, cid, false)
			return nil
		}))
	}
	if err := g.Wait(); err != nil { // only a recovered panic
		return nil, err
	}
	for i, cid := range cids {
		switch err := errs[i]; {
		case err == nil:
			out[cid] = true
		case errors.Is(err, ErrNotMember), errors.Is(err, ErrNotFound):
		default:
			return nil, err
		}
	}
	return out, nil
}

// blockCheck answers "is there a block between viewer and other, either way" for one request. The viewer's own graph
// (cached, 60 s) holds both directions until its blockedBy overflowed; past that, a block the other user holds is read
// from their own graph (once per user per request, posts/timeline precedent), and a failed read is an error (the caller
// fails closed).
type blockCheck struct {
	s      *service
	viewer string
	snap   graph.Snapshot
	others map[string]bool
}

func (s *service) blocks(ctx context.Context, viewer string) (*blockCheck, error) {
	snap, err := s.social(ctx, viewer)
	if err != nil {
		return nil, err
	}
	return &blockCheck{s: s, viewer: viewer, snap: snap, others: map[string]bool{}}, nil
}

func (c *blockCheck) blocked(ctx context.Context, other string) (bool, error) {
	if c.snap.Blocked[other] || c.snap.BlockedBy[other] {
		return true, nil
	}
	if !c.snap.BlockedByOverflow {
		return false, nil
	}
	if v, ok := c.others[other]; ok {
		return v, nil
	}
	osnap, err := c.s.social(ctx, other)
	if err != nil {
		return false, err
	}
	v := osnap.Blocked[c.viewer]
	c.others[other] = v
	return v, nil
}

// begin records the op on the request line.
func begin(ctx context.Context, op string) {
	logger.SetRequestField(ctx, fieldOp, op)
}

func noteOutcome(ctx context.Context, o Outcome) {
	switch o {
	case Written:
		logger.SetRequestField(ctx, fieldOutcome, outcomeDone)
	case Replayed:
		logger.SetRequestField(ctx, fieldOutcome, outcomeReplay)
	default:
		logger.SetRequestField(ctx, fieldOutcome, outcomeNoop)
	}
}

// mapErr turns a repository or rule error into the handler's answer. Known sentinels and already shaped apierrs pass
// through; a client that left is CANCELED / DEADLINE_EXCEEDED; contention is a retryable UNAVAILABLE logged at WARN;
// anything else is a redacted internal error. The uid and beacon id are redacted from the chain.
func mapErr(ctx context.Context, op, uid, beaconID string, err error) error {
	var ae *apierr.Error
	switch {
	case errors.Is(err, ErrNotFound):
		logger.SetRequestField(ctx, fieldOutcome, outcomeNotFound)
		return notFound()
	case errors.Is(err, ErrOpenLimit):
		logger.SetRequestField(ctx, fieldOutcome, "rejected:limit_reached")
		logger.SetRequestField(ctx, "limit", limitOpen)
		return limitReached(limitOpen, "open beacon limit reached")
	case errors.Is(err, ErrSavedLimit):
		logger.SetRequestField(ctx, fieldOutcome, "rejected:limit_reached")
		logger.SetRequestField(ctx, "limit", limitSaved)
		return limitReached(limitSaved, "saved beacon limit reached")
	case errors.Is(err, ErrSpotsLimit):
		logger.SetRequestField(ctx, fieldOutcome, "rejected:limit_reached")
		logger.SetRequestField(ctx, "limit", limitParticipants)
		return limitReached(limitParticipants, "open_spots is above the limit")
	case errors.Is(err, ErrNotOrganiser):
		logger.SetRequestField(ctx, fieldOutcome, "rejected:not_organiser")
		return forbidden("not_organiser")
	case errors.Is(err, ErrNotMember):
		logger.SetRequestField(ctx, fieldOutcome, "rejected:not_member")
		return forbidden("not_member")
	case errors.Is(err, ErrEnded):
		logger.SetRequestField(ctx, fieldOutcome, "rejected:ended")
		return stateConflict("ended")
	case errors.Is(err, errStaleRevision):
		return stateConflict("stale_revision")
	case errors.Is(err, errOutsideWindow):
		return stateConflict("outside_checkin_window")
	case errors.Is(err, ErrCancelled):
		logger.SetRequestField(ctx, fieldOutcome, "rejected:cancelled")
		return stateConflict("cancelled")
	case errors.Is(err, ErrStarted):
		logger.SetRequestField(ctx, fieldOutcome, "rejected:started")
		return stateConflict("started")
	case errors.Is(err, ErrEditRows):
		logger.SetRequestField(ctx, fieldOutcome, "rejected:limit_reached")
		logger.SetRequestField(ctx, "limit", limitEditRows)
		return limitReached(limitEditRows, "too many participant rows to reschedule this beacon")
	case errors.Is(err, ErrAudienceNarrowing):
		logger.SetRequestField(ctx, fieldOutcome, "rejected:"+reasonAudienceNarrowing)
		return audienceRefused(reasonAudienceNarrowing, "a plan's audience can only be widened, not narrowed")
	case errors.Is(err, ErrAudienceIncompatible):
		logger.SetRequestField(ctx, fieldOutcome, "rejected:"+reasonAudienceIncompatible)
		return audienceRefused(reasonAudienceIncompatible, "a plan cannot move to another community")
	case errors.Is(err, ErrFull):
		logger.SetRequestField(ctx, fieldOutcome, "rejected:full")
		return stateConflict("full")
	case errors.Is(err, ErrAlreadyRequested):
		logger.SetRequestField(ctx, fieldOutcome, "rejected:already_requested")
		return stateConflict("already_requested")
	case errors.Is(err, ErrNotRequested):
		logger.SetRequestField(ctx, fieldOutcome, "rejected:not_requested")
		return stateConflict("not_requested")
	case errors.Is(err, ErrNotParticipant):
		logger.SetRequestField(ctx, fieldOutcome, "rejected:not_participant")
		return stateConflict("not_participant")
	case errors.Is(err, ErrOrganiser):
		logger.SetRequestField(ctx, fieldOutcome, "rejected:organiser")
		return stateConflict("organiser")
	case errors.Is(err, ErrNoteRequired):
		logger.SetRequestField(ctx, fieldOutcome, "rejected:note_required")
		return stateConflict("note_required")
	case errors.Is(err, ErrPendingLimit):
		logger.SetRequestField(ctx, fieldOutcome, "rejected:limit_reached")
		logger.SetRequestField(ctx, "limit", limitPending)
		return limitReached(limitPending, "pending request limit reached")
	case errors.Is(err, ErrKeyReused):
		logger.SetRequestField(ctx, fieldOutcome, "rejected:key_reused")
		return apierr.New(connect.CodeInvalidArgument, commonv1.ErrorReason_ERROR_REASON_IDEMPOTENCY_KEY_REUSED,
			"this idempotency_key was already used for a different request")
	case errors.As(err, &ae):
		logger.SetRequestField(ctx, fieldOutcome, "rejected:"+ae.Code.String())
		return err
	}
	switch {
	case errors.Is(ctx.Err(), context.Canceled):
		return apierr.New(connect.CodeCanceled, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "request canceled")
	case errors.Is(ctx.Err(), context.DeadlineExceeded):
		return apierr.New(connect.CodeDeadlineExceeded, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "deadline exceeded")
	case store.IsContention(err) || errors.Is(err, context.DeadlineExceeded) || status.Code(err) == codes.DeadlineExceeded:
		logger.SetRequestField(ctx, fieldOutcome, outcomeContention)
		slog.WarnContext(ctx, "beacons_contention", fieldOp, op, "uid_hash", logger.HashUID(uid))
		return apierr.New(connect.CodeUnavailable, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "temporarily busy, please retry").
			WithRetryAfter(time.Second)
	}
	return logger.RedactErr(fmt.Errorf("beacons: %s: %w", op, err), uid, beaconID)
}

// viewerState is the caller's relationship with b at now, from their participant row state ("" when there is none):
// the organiser manages a live beacon; an ACCEPTED participant may leave while it is live; a REQUESTED caller may
// withdraw while it is live; anyone else may request while it is OPEN.
func viewerState(b Beacon, viewer, pstate string, now time.Time) ViewerState {
	st := b.EffectiveStatus(now)
	live := st == StatusOpen || st == StatusFull
	if b.OrganiserID == viewer {
		return ViewerState{Role: RoleOrganiser, CanManage: live}
	}
	vs := ViewerState{Role: RoleNone, ParticipantState: pstate}
	switch pstate {
	case PStateAccepted:
		vs.Role, vs.CanLeave = RoleParticipant, live
	case PStateRequested:
		vs.CanWithdraw = true // a stale request on an ended or cancelled beacon can always be cleared
	default:
		vs.CanRequest = st == StatusOpen
	}
	return vs
}

// view renders b for viewer with no participant row (the organiser's own views).
func (s *service) view(b Beacon, organiser identity.Profile, viewer string) View {
	return s.viewWith(b, organiser, viewer, "")
}

// viewWith renders b for viewer: the effective status and the viewer state from pstate.
func (s *service) viewWith(b Beacon, organiser identity.Profile, viewer, pstate string) View {
	now := s.now()
	b.Status = b.EffectiveStatus(now)
	var version int64
	if s.d.Areas != nil {
		version = s.d.Areas.Version()
	}
	return View{CatalogVersion: version, Beacon: b, Organiser: organiser, Viewer: viewerState(b, viewer, pstate, now), Area: s.areaLabel(b)}
}

// normalizeCreate applies every field rule of CreateBeacon in order (0 reads) and returns the beacon to store.
func (s *service) normalizeCreate(uid string, in CreateInput, now time.Time) (Beacon, error) {
	if err := validateKey(in.Key); err != nil {
		return Beacon{}, err
	}
	if err := validateAudience(in.CommunityID, in.Public); err != nil {
		return Beacon{}, err
	}
	if in.Activity == "" {
		return Beacon{}, apierr.Validation("activity", "activity must be set")
	}
	title, err := validateTitle(in.Title)
	if err != nil {
		return Beacon{}, err
	}
	details, err := validateDetails(in.Details)
	if err != nil {
		return Beacon{}, err
	}
	venue, err := validateVenue(in.Venue)
	if err != nil {
		return Beacon{}, err
	}
	if err := validateStart(in.StartAt, now); err != nil {
		return Beacon{}, err
	}
	if err := validateDuration(in.DurationMin); err != nil {
		return Beacon{}, err
	}
	if err := validateOpenSpots(in.OpenSpots, s.d.Limits.MaxOpenSpots); err != nil {
		return Beacon{}, err
	}
	if in.Cost == "" {
		return Beacon{}, apierr.Validation("cost", "cost must be set")
	}
	if in.ChatPref == "" {
		return Beacon{}, apierr.Validation("chat_preference", "chat_preference must be set")
	}
	start := in.StartAt.UTC()
	return Beacon{
		OrganiserID: uid, CommunityID: in.CommunityID, Activity: in.Activity, Title: title, Details: details, Venue: venue,
		StartAt: start, EndAt: start.Add(time.Duration(in.DurationMin) * time.Minute), DurationMin: in.DurationMin,
		OpenSpots: in.OpenSpots, Cost: in.Cost, ChatPref: in.ChatPref,
	}, nil
}

// CreateBeacon implements Service. Validation first (no reads), the community gate for a community audience (flag, then
// role), the caller's profile (cache-first; it is the response's organiser row), then one repository transaction.
func (s *service) CreateBeacon(ctx context.Context, uid string, in CreateInput) (View, error) {
	begin(ctx, "create")
	b, err := s.normalizeCreate(uid, in, s.now())
	if err != nil {
		return View{}, mapErr(ctx, "create", uid, "", err)
	}
	if r := in.Recurrence; r != nil {
		if err := guard(ctx, func(uid, name string) bool { return s.d.Flags != nil && s.d.Flags.Enabled(uid, name) }, uid, EthicalEngagementFlagName); err != nil {
			return View{}, err
		}
		if b.CommunityID == "" || !r.matches(b.StartAt) {
			return View{}, apierr.Validation("recurrence", "choose a community and a matching UTC start")
		}
		b.Recurrence = r
	}
	if b.Area, err = s.createArea(ctx, uid, in.AreaID); err != nil {
		return View{}, mapErr(ctx, "create", uid, "", err)
	}
	if b.CommunityID != "" {
		if err := s.requireMember(ctx, uid, b.CommunityID, true, true); err != nil {
			return View{}, mapErr(ctx, "create", uid, "", err)
		}
	}
	prof, err := s.profile(ctx, uid)
	if err != nil {
		return View{}, mapErr(ctx, "create", uid, "", err)
	}
	res, err := s.d.Repo.Create(ctx, CreateParams{previousID: in.previousID, precheck: s.acceptable,
		UID: uid, ID: s.d.IDs.Generate(), IdemKey: idempotency.Key(uid, rpcCreateBeacon, in.Key), RequestHash: createHash(b),
		Beacon: b, MaxOpenPerUser: s.d.Limits.MaxOpenPerUser,
	})
	if err != nil {
		return View{}, mapErr(ctx, "create", uid, "", err)
	}
	noteOutcome(ctx, res.Outcome)
	return s.view(res.Beacon, prof, uid), nil
}

// organised proves uid may see the beacon (resolve) and organises it; any other organiser is ErrNotOrganiser.
func (s *service) organised(ctx context.Context, uid, beaconID string) (access, error) {
	a, err := s.resolve(ctx, uid, beaconID)
	if err != nil {
		return access{}, err
	}
	if !a.isOrganiser {
		return access{}, ErrNotOrganiser
	}
	return a, nil
}

// UpdateBeacon implements Service: validation (0 reads), visibility and organiser (resolve), then one transaction.
func (s *service) UpdateBeacon(ctx context.Context, uid string, in UpdateInput) (View, error) {
	begin(ctx, "update")
	if err := validateKey(in.Key); err != nil {
		return View{}, mapErr(ctx, "update", uid, in.BeaconID, err)
	}
	if err := validateBeaconID(in.BeaconID); err != nil {
		return View{}, mapErr(ctx, "update", uid, in.BeaconID, err)
	}
	var title, details, venue *string
	if in.Title != nil {
		t, err := validateTitle(*in.Title)
		if err != nil {
			return View{}, mapErr(ctx, "update", uid, in.BeaconID, err)
		}
		title = &t
	}
	if in.Details != nil {
		d, err := validateDetails(*in.Details)
		if err != nil {
			return View{}, mapErr(ctx, "update", uid, in.BeaconID, err)
		}
		details = &d
	}
	if in.Venue != nil {
		v, err := validateVenue(*in.Venue)
		if err != nil {
			return View{}, mapErr(ctx, "update", uid, in.BeaconID, err)
		}
		venue = &v
	}
	if in.OpenSpots != nil {
		if err := validateOpenSpots(*in.OpenSpots, s.d.Limits.MaxOpenSpots); err != nil {
			return View{}, mapErr(ctx, "update", uid, in.BeaconID, err)
		}
	}
	now := s.now()
	sched, err := normalizeSchedule(in, now)
	if err != nil {
		return View{}, mapErr(ctx, "update", uid, in.BeaconID, err)
	}
	var audience *string
	if in.Audience != nil {
		if err := validateAudience(in.Audience.CommunityID, in.Audience.Public); err != nil {
			return View{}, mapErr(ctx, "update", uid, in.BeaconID, err)
		}
		audience = &in.Audience.CommunityID
	}
	area, err := s.updateArea(ctx, uid, in.AreaID)
	if err != nil {
		return View{}, mapErr(ctx, "update", uid, in.BeaconID, err)
	}
	a, err := s.organised(ctx, uid, in.BeaconID)
	if err != nil {
		return View{}, mapErr(ctx, "update", uid, in.BeaconID, err)
	}
	if err := s.widenGate(ctx, uid, a.beacon, audience); err != nil {
		return View{}, mapErr(ctx, "update", uid, in.BeaconID, err)
	}
	hash := updateHash(in.BeaconID, title, details, venue, in.OpenSpots, sched, audience, in.AreaID)
	if in.ExpectedRevision != nil {
		hash = idempotency.HashRequest(fmt.Sprintf("%s|rev=%d", hash, *in.ExpectedRevision))
	}
	res, err := s.d.Repo.Update(ctx, UpdateParams{
		UID: uid, BeaconID: in.BeaconID, IdemKey: idempotency.Key(uid, rpcUpdateBeacon, in.Key),
		RequestHash: hash, ExpectedRevision: in.ExpectedRevision,
		Title: title, Details: details, Venue: venue, OpenSpots: in.OpenSpots,
		StartAt: sched.start, DurationMin: sched.duration, Cost: sched.cost, AudienceCommunityID: audience, Area: area,
		MaxEditRows: MaxEditRows, Now: now,
	})
	if err != nil {
		return View{}, mapErr(ctx, "update", uid, in.BeaconID, err)
	}
	noteOutcome(ctx, res.Outcome)
	if res.Outcome == Written && res.Widened {
		logger.SetRequestField(ctx, "audience_widened", true)
	}
	if res.Outcome == Written && res.Rescheduled {
		s.notifyUpdated(ctx, res)
	}
	return s.view(res.Beacon, a.organiser, uid), nil
}

// widenGate is F28b before the transaction, on the beacon resolve read: a widening needs the organiser to pass the
// community write gate on the stored community (FEATURE_COMMUNITIES not globally off, JOINED, community ACTIVE:
// SUSPENDED is ErrNotFound, ARCHIVED COMMUNITY_STATE). resolve lets the organiser past the community check so a plan
// always stays cancellable; widening is not that, so a plan cannot leave a community that suspended, archived or banned
// its organiser. Any other move passes here: narrowing and incompatible moves are refused by the repository after its
// idempotency lookup, like every other rule on stored state, so a same-key retry of a request that committed (say, the
// stored community resent) still replays its answer after a later widening.
func (s *service) widenGate(ctx context.Context, uid string, b Beacon, audience *string) error {
	if audience == nil || audienceMove(b.CommunityID, *audience) != AudienceWiden {
		return nil
	}
	return s.requireMember(ctx, uid, b.CommunityID, false, true)
}

// MaxEditRows bounds the participant rows (every state) one reschedule rewrites: each costs a participant write and a
// membership write, so 200 rows plus the beacon, the organiser's membership and the idempotency doc stay under 500 writes
// in the one transaction. ACCEPTED rows are bounded by BEACONS_MAX_OPEN_SPOTS (20); the rest are requests and history.
const MaxEditRows = 200

// notifyUpdated hands a committed change of start, duration or cost to the Events seam with the participants accepted at
// that commit (F28). Nobody accepted means no event. Best effort: the update already committed, so a failure is logged
// and never fails the RPC; a replay of the same key does not re-send (the outcome is Replayed).
func (s *service) notifyUpdated(ctx context.Context, res UpdateResult) {
	logger.SetRequestField(ctx, "notified", len(res.Accepted))
	if s.d.Events == nil || len(res.Accepted) == 0 {
		return
	}
	b := res.Beacon
	e := UpdateEvent{BeaconID: b.ID, OrganiserUID: b.OrganiserID, ParticipantUIDs: res.Accepted, At: b.UpdatedAt}
	if !res.PreviousStartAt.IsZero() {
		e.PreviousStartAt, e.StartAt = res.PreviousStartAt, b.StartAt
	}
	if err := s.d.Events.Updated(ctx, e); err != nil {
		slog.WarnContext(ctx, "beacon_update_notices_failed", "beacon_hash", logger.HashUID(b.ID),
			"err", logger.RedactErr(err, append([]string{b.ID, b.OrganiserID}, res.Accepted...)...).Error())
	}
}
