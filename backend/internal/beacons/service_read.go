package beacons

import (
	"context"
	"errors"
	"fmt"
	"strings"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/cursor"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ids"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/limits"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

const (
	tokenVersion = "v1"
	// Request-line fields of the read side: counts only.
	fieldDroppedHidden  = "rows_dropped_hidden"
	fieldDroppedBlocked = "rows_dropped_blocked"
	fieldDroppedMuted   = "rows_dropped_muted"
	fieldDroppedGone    = "rows_dropped_gone"
	fieldDroppedEnded   = "rows_dropped_ended"
)

// listFloor is the lowest startAt a discovery list reads at now (StartedGrace before it).
func listFloor(now time.Time) time.Time { return now.Add(-StartedGrace) }

// countLive is how many of the live rows (their input indexes, ascending) were among the first countable input rows.
func countLive(liveAt []int, countable int) int {
	n := 0
	for _, i := range liveAt {
		if i < countable {
			n++
		}
	}
	return n
}

// errPageToken is the one answer for a page token that does not open or whose payload does not parse.
func errPageToken() error { return apierr.Validation("page_token", "page_token is invalid or expired") }

// access is what the visibility check proved for one (viewer, beacon): the beacon as stored, its organiser's live
// profile and, for a non-organiser, the viewer's block check (its graph already loaded).
type access struct {
	beacon      Beacon
	organiser   identity.Profile
	isOrganiser bool
	blocks      *blockCheck
}

// resolve is resolveFor a read.
func (s *service) resolve(ctx context.Context, viewer, beaconID string) (access, error) {
	return s.resolveFor(ctx, viewer, beaconID, false)
}

// resolveFor applies the visibility rules once for every read and participation or organiser write. Order, cheapest
// first, each refusal the same ErrNotFound unless noted: the beacon (1 read); a hidden beacon to anyone but its
// organiser; a block in either direction (viewer graph, cached; past an overflowed blockedBy also the organiser's own
// graph, fail closed; before the membership check, R15, so a blocked viewer never learns the beacon exists); a
// community audience needs the community verdict (requireMember: JOINED, ErrNotMember; SUSPENDED is ErrNotFound;
// write refuses ARCHIVED; FEATURE_COMMUNITIES not globally off), except for the organiser, who can always manage their
// own beacon (a beacon must stay cancellable after the organiser leaves the community or it is suspended); an organiser
// who is missing or not ACTIVE (profile, cached).
func (s *service) resolveFor(ctx context.Context, viewer, beaconID string, write bool) (access, error) {
	if !ids.ValidPostID(beaconID) {
		return access{}, ErrNotFound
	}
	b, err := s.d.Repo.Get(ctx, beaconID)
	if err != nil {
		return access{}, err
	}
	a := access{beacon: b, isOrganiser: b.OrganiserID == viewer}
	if b.Hidden && !a.isOrganiser {
		return access{}, ErrNotFound
	}
	if !a.isOrganiser {
		bc, err := s.blocks(ctx, viewer)
		if err != nil {
			return access{}, err
		}
		blocked, err := bc.blocked(ctx, b.OrganiserID)
		if err != nil {
			return access{}, err
		}
		if blocked {
			return access{}, ErrNotFound
		}
		a.blocks = bc
		if b.CommunityID != "" {
			if err := s.requireMember(ctx, viewer, b.CommunityID, false, write); err != nil {
				return access{}, err
			}
		}
	}
	profs, err := s.d.Directory.GetProfiles(ctx, []string{b.OrganiserID})
	if err != nil {
		return access{}, logger.RedactErr(fmt.Errorf("beacons: load organiser profile: %w", err), viewer, b.OrganiserID)
	}
	op, ok := profs[b.OrganiserID]
	if !ok || op.Status != identity.AccountStatusActive {
		return access{}, ErrNotFound
	}
	a.organiser = op
	return a, nil
}

// visibleRow is the per-row rule of ListBeacons and ListMyBeacons, the same as resolve's: a hidden beacon renders only
// to its organiser; a block in either direction with the organiser (bc, overflow-aware) drops it. cause names the drop
// ("hidden", "blocked"); err is a failed graph read (the page fails closed).
func visibleRow(ctx context.Context, bc *blockCheck, viewer string, b Beacon) (cause string, err error) {
	if b.OrganiserID == viewer {
		return "", nil
	}
	if b.Hidden {
		return "hidden", nil
	}
	blocked, err := bc.blocked(ctx, b.OrganiserID)
	if err != nil {
		return "", err
	}
	if blocked {
		return "blocked", nil
	}
	return "", nil
}

// GetBeacon implements Service.
func (s *service) GetBeacon(ctx context.Context, viewer, beaconID string) (View, error) {
	begin(ctx, "get")
	if err := validateBeaconID(beaconID); err != nil {
		return View{}, mapErr(ctx, "get", viewer, beaconID, err)
	}
	a, err := s.resolve(ctx, viewer, beaconID)
	if err != nil {
		return View{}, mapErr(ctx, "get", viewer, beaconID, err)
	}
	pstate, err := s.participantState(ctx, a, viewer)
	if err != nil {
		return View{}, mapErr(ctx, "get", viewer, beaconID, err)
	}
	views := []View{s.viewWith(a.beacon, a.organiser, viewer, pstate)}
	s.markQuickJoin(ctx, viewer, views)
	saved, err := s.d.Repo.Saved(ctx, viewer)
	if err != nil {
		return View{}, mapErr(ctx, "get", viewer, beaconID, err)
	}
	_, views[0].Viewer.Saved = saved[beaconID]
	return views[0], nil
}

// participantState is the viewer's participant row state on a resolved beacon ("" for the organiser or no row): one
// point read for a non-organiser.
func (s *service) participantState(ctx context.Context, a access, viewer string) (string, error) {
	if a.isOrganiser {
		return "", nil
	}
	p, err := s.d.Repo.GetParticipant(ctx, a.beacon.ID, viewer)
	switch {
	case err == nil:
		return p.State, nil
	case errors.Is(err, ErrNotFound):
		return "", nil
	}
	return "", err
}

// participantStates is the viewer's participant row state per beacon id (absent = no row) in one batched read; none
// for an empty page.
func (s *service) participantStates(ctx context.Context, viewer string, beaconIDs []string) (map[string]string, error) {
	out := make(map[string]string, len(beaconIDs))
	if len(beaconIDs) == 0 {
		return out, nil
	}
	rows, err := s.d.Repo.GetParticipants(ctx, viewer, beaconIDs)
	if err != nil {
		return nil, err
	}
	for id, p := range rows {
		out[id] = p.State
	}
	return out, nil
}

// ---- page tokens ----

func (s *service) sealed() error {
	if len(s.d.CursorKey) == 0 {
		return errors.New("beacons: page tokens are not wired (no CursorKey)")
	}
	return nil
}

// listBinding ties a ListBeacons token to the viewer, the audience and the activity filter, so it opens for no one else and
// no other list. Without a filter the binding is the pre-filter one, byte for byte, so tokens issued before the field
// existed still open.
func listBinding(viewer, communityID string, activity Activity) string {
	audience := "public"
	if communityID != "" {
		audience = "c:" + communityID
	}
	b := "beacons|list|" + viewer + "|" + audience
	if activity != "" {
		b += "|a:" + string(activity)
	}
	return b
}

// decodeAfter opens a ListBeacons token to the (startAt, id) of the last row returned. An empty token is the first page.
func (s *service) decodeAfter(binding, token string) (time.Time, string, error) {
	if token == "" {
		return time.Time{}, "", nil
	}
	cur, err := cursor.DecodeAt(s.d.CursorKey, binding, token, s.now())
	if err != nil || cursor.IsFirstPage(cur) {
		return time.Time{}, "", errPageToken()
	}
	v, id, ok := strings.Cut(cur.DocID, ":")
	if !ok || v != tokenVersion || !ids.ValidPostID(id) {
		return time.Time{}, "", errPageToken()
	}
	return cur.CreatedAt, id, nil
}

// windowBinding ties a page token to the time window a list was asked for; "" without one, so a token issued before
// windows existed still resumes.
func windowBinding(from, before time.Time) string {
	if from.IsZero() && before.IsZero() {
		return ""
	}
	unix := func(t time.Time) int64 {
		if t.IsZero() {
			return 0
		}
		return t.Unix()
	}
	return fmt.Sprintf("|w%d-%d", unix(from), unix(before))
}

// validateBefore: a window ends after it starts.
func validateBefore(from, before time.Time) error {
	if !before.IsZero() && !before.After(from) {
		return apierr.Validation("before", "before must be after from")
	}
	return nil
}

func (s *service) encodeAfter(binding string, b Beacon) string {
	return cursor.EncodeAt(s.d.CursorKey, binding, cursor.Cursor{CreatedAt: b.StartAt, DocID: tokenVersion + ":" + b.ID}, s.now())
}

// ListBeacons implements Service (the proto doc comment is the contract). Order of the work: validation and the community
// gate (0 Firestore reads: the role is cached), the token (pure), one query of page_size + 1 docs (the extra row decides
// next_page_token, computed from the raw rows so a filtered page still resumes correctly, R8), the viewer's graph
// (cached; past an overflowed blockedBy each organiser's own graph, once per organiser) to drop beacons across a block,
// hidden beacons dropped unless the viewer organises them, one batched profile read of the organisers (a missing or
// non-ACTIVE organiser drops the row), then one GetAll of the viewer's participant rows on the shown beacons they do
// not organise, so each row carries the same viewer state GetBeacon answers.
func (s *service) ListBeacons(ctx context.Context, viewer string, in ListInput) (Page, error) {
	begin(ctx, "list")
	if err := validateAudience(in.CommunityID, in.Public); err != nil {
		return Page{}, mapErr(ctx, "list", viewer, "", err)
	}
	if in.CommunityID != "" {
		if err := s.requireMember(ctx, viewer, in.CommunityID, false, false); err != nil {
			return Page{}, mapErr(ctx, "list", viewer, "", err)
		}
	}
	if err := s.sealed(); err != nil {
		return Page{}, mapErr(ctx, "list", viewer, "", err)
	}
	if err := validateListActivity(in.Activity); err != nil {
		return Page{}, mapErr(ctx, "list", viewer, "", err)
	}
	binding := listBinding(viewer, in.CommunityID, in.Activity) + windowBinding(time.Time{}, in.Before)
	afterStart, afterID, err := s.decodeAfter(binding, in.PageToken)
	if err != nil {
		return Page{}, mapErr(ctx, "list", viewer, "", err)
	}
	now := s.now()
	// from is a lower bound the client may raise, never lower: below listFloor an ended plan (stored OPEN or FULL until
	// its TTL) would be served.
	from := in.From
	if floor := listFloor(now); from.Before(floor) {
		from = floor
	}
	if err := validateBefore(from, in.Before); err != nil {
		return Page{}, mapErr(ctx, "list", viewer, "", err)
	}
	size := limits.ClampPageSize(in.Limit)
	rows, err := s.d.Repo.ListByAudience(ctx, ListQuery{CommunityID: in.CommunityID, Activity: in.Activity, From: from, Before: in.Before, AfterStartAt: afterStart, AfterID: afterID, Limit: size + 1})
	if err != nil {
		return Page{}, mapErr(ctx, "list", viewer, "", err)
	}
	var out Page
	if len(rows) > size {
		rows = rows[:size]
		out.NextPageToken = s.encodeAfter(binding, rows[size-1])
	}
	shown, profs, err := s.visibleRows(ctx, viewer, rows, len(rows))
	if err != nil {
		return Page{}, mapErr(ctx, "list", viewer, "", err)
	}
	if out.Views, err = s.renderRows(ctx, viewer, shown, profs); err != nil {
		return Page{}, mapErr(ctx, "list", viewer, "", err)
	}
	return out, nil
}

// visibleRows is the row filter of ListBeacons and ListNearby, in order: visibleRow (hidden unless the viewer organises
// it; a block either way, the viewer's graph cached, overflow-aware), then one batched profile read of the organisers (a
// missing or non-ACTIVE organiser drops the row). It records the drop counts of the first countable rows (the ones the
// page shows; ListNearby may filter a longer probe for its count) on the request line and answers the rows kept, in input
// order, with the organiser profiles. 0 reads for an empty input.
func (s *service) visibleRows(ctx context.Context, viewer string, rows []Beacon, countable int) ([]Beacon, map[string]identity.Profile, error) {
	if len(rows) == 0 {
		return nil, nil, nil
	}
	now := s.now()
	droppedEnded := 0
	live := make([]Beacon, 0, len(rows))
	liveAt := make([]int, 0, len(rows)) // each live row's index in rows, so countable still refers to the input
	for i, b := range rows {
		if st := b.EffectiveStatus(now); st == StatusEnded || st == StatusCancelled {
			if i < countable {
				droppedEnded++
			}
			continue
		}
		live = append(live, b)
		liveAt = append(liveAt, i)
	}
	logger.SetRequestField(ctx, fieldDroppedEnded, droppedEnded)
	if len(live) == 0 {
		return nil, nil, nil
	}
	countable = countLive(liveAt, countable)
	rows = live
	bc, err := s.blocks(ctx, viewer)
	if err != nil {
		return nil, nil, err
	}
	kept := make([]Beacon, 0, len(rows))
	keptAt := make([]int, 0, len(rows)) // each kept row's index in rows
	organisers := make([]string, 0, len(rows))
	seen := map[string]bool{}
	droppedHidden, droppedBlocked, droppedMuted := 0, 0, 0
	for i, b := range rows {
		cause, err := visibleRow(ctx, bc, viewer, b)
		if err != nil {
			return nil, nil, err
		}
		if cause == "" && b.OrganiserID != viewer && bc.snap.Muted[b.OrganiserID] {
			// Mute (KK, 2026-12-16): a muted organiser's plans leave the browse feeds (ListBeacons, ListNearby). A direct
			// link, the viewer's own plans (ListMyBeacons) and plans shared in chat still open: mute hides, it never blocks.
			cause = "muted"
		}
		switch {
		case cause == "hidden" && i < countable:
			droppedHidden++
		case cause == "blocked" && i < countable:
			droppedBlocked++
		case cause == "muted" && i < countable:
			droppedMuted++
		}
		if cause != "" {
			continue
		}
		kept = append(kept, b)
		keptAt = append(keptAt, i)
		if !seen[b.OrganiserID] {
			seen[b.OrganiserID] = true
			organisers = append(organisers, b.OrganiserID)
		}
	}
	logger.SetRequestField(ctx, fieldDroppedHidden, droppedHidden)
	logger.SetRequestField(ctx, fieldDroppedBlocked, droppedBlocked)
	logger.SetRequestField(ctx, fieldDroppedMuted, droppedMuted)
	if len(kept) == 0 {
		return nil, nil, nil
	}
	profs, err := s.d.Directory.GetProfiles(ctx, organisers)
	if err != nil {
		return nil, nil, logger.RedactErr(fmt.Errorf("beacons: load organiser profiles: %w", err), organisers...)
	}
	droppedGone := 0
	shown := make([]Beacon, 0, len(kept))
	for k, b := range kept {
		p, ok := profs[b.OrganiserID]
		if !ok || p.Status != identity.AccountStatusActive {
			if keptAt[k] < countable {
				droppedGone++
			}
			continue
		}
		shown = append(shown, b)
	}
	logger.SetRequestField(ctx, fieldDroppedGone, droppedGone)
	return shown, profs, nil
}

// renderRows renders rows visibleRows kept: one GetAll of the viewer's participant rows on the beacons they do not
// organise, so each row carries the same viewer state GetBeacon answers, then the one batched quick-join lookup.
func (s *service) renderRows(ctx context.Context, viewer string, shown []Beacon, profs map[string]identity.Profile) ([]View, error) {
	if len(shown) == 0 {
		return nil, nil
	}
	others := make([]string, 0, len(shown))
	for _, b := range shown {
		if b.OrganiserID != viewer {
			others = append(others, b.ID)
		}
	}
	states, err := s.participantStates(ctx, viewer, others)
	if err != nil {
		return nil, err
	}
	views := make([]View, 0, len(shown))
	for _, b := range shown {
		views = append(views, s.viewWith(b, profs[b.OrganiserID], viewer, states[b.ID]))
	}
	s.markQuickJoin(ctx, viewer, views)
	return views, nil
}
