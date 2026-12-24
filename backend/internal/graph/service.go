package graph

import (
	"context"
	"errors"
	"fmt"
	"slices"
	"time"

	"connectrpc.com/connect"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/cache"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// graphFlagName is the wire name GraphService RPCs check (FEATURE_GRAPH <-> "graph").
const graphFlagName = "graph"

// FlagChecker is the minimal seam graph needs from pkg/platform/flags.Registry (depend on interfaces, not the concrete platform type).
type FlagChecker interface {
	Enabled(uid, name string) bool
}

// MutationOutcome is Created, Replay or Noop for the state-setting mutations (Follow/Block/Mute); the
// log field "outcome" (created|replay|noop|rejected:<reason>).
type MutationOutcome string

const (
	OutcomeCreated MutationOutcome = "created"
	OutcomeReplay  MutationOutcome = "replay"
	OutcomeNoop    MutationOutcome = "noop"
)

// Repo is graph's storage seam; service.go depends on this, repo_firestore.go implements it against
// Firestore (identity.Counters is wired into the FirestoreRepo itself via SetCounters, since the counter
// increments must land in the same transaction/batch as the edge change), unit tests use an
// in-memory fake.
type Repo interface {
	// GetSnapshot reads graph/{uid} (Reader.Snapshot's cache-miss path). Missing doc -> empty Snapshot, no error.
	GetSnapshot(ctx context.Context, uid string) (Snapshot, error)
	// GetSnapshots reads graph/{uid} for every uid in one batched read (BlockLookup's cache-miss path). A missing
	// doc is an empty Snapshot, no error. The error text names no uid.
	GetSnapshots(ctx context.Context, uids []string) (map[string]Snapshot, error)

	// Follow runs the whole Follow transaction (the target's users doc is read inside it, so the
	// repo decides edge versus request; the returned FollowState says which).
	Follow(ctx context.Context, callerUID, targetUID string, now time.Time) (Relationship, MutationOutcome, error)
	// Unfollow reads the edge, then runs one batch (follow_churn.go): changed=false, nil error means "wasn't following" (nothing is written).
	Unfollow(ctx context.Context, callerUID, targetUID string, now time.Time) (changed bool, err error)
	// WithdrawRequest is Unfollow's second blind batch, run only when Unfollow found no edge: it deletes the
	// caller's pending follow request to targetUID and the `requested` entry. changed=false means nothing to withdraw (nothing is written).
	WithdrawRequest(ctx context.Context, callerUID, targetUID string, now time.Time) (changed bool, err error)

	// HealOutgoing repairs drift on the caller's side of one pair, in a transaction that reads the caller graph, the
	// edge doc and the request doc: a `following` entry with no edge doc and a `requested` entry with no request doc are
	// removed. No counter moves (counters count the edge docs). healed=false means nothing was out of step.
	HealOutgoing(ctx context.Context, callerUID, targetUID string, now time.Time) (healed bool, err error)

	// Block runs the whole Block transaction.
	Block(ctx context.Context, callerUID, targetUID string, now time.Time) (BlockResult, error)
	// changed=false means "wasn't blocking" (nothing is written).
	Unblock(ctx context.Context, callerUID, targetUID string, now time.Time) (rel Relationship, changed bool, err error)
	// Mute runs the whole Mute transaction.
	Mute(ctx context.Context, callerUID, targetUID string, now time.Time) (Relationship, MutationOutcome, error)
	// changed=false means "wasn't muting" (nothing is written).
	Unmute(ctx context.Context, callerUID, targetUID string, now time.Time) (rel Relationship, changed bool, err error)

	// GetLists reads graph/{uid} once and returns the ordered blocked/muted arrays (insertion order,
	// oldest first) plus the same doc as a Snapshot. Missing doc -> empty Lists, no error.
	GetLists(ctx context.Context, uid string) (Lists, error)
	// RemoveOwnArrayEntries ArrayRemoves uids from the caller's own blocked[]/muted[]. One write, no read.
	RemoveOwnArrayEntries(ctx context.Context, callerUID, kind string, uids []string, now time.Time) error
	// ListEdgesByFollowers returns the newest follow edges made by any of followers (1 to 30 uids), newest first, at
	// most limit (1 to 50): the ListSuggestedUsers friends-of-friends query. <= limit reads, minimum 1.
	ListEdgesByFollowers(ctx context.Context, followers []string, limit int) ([]Edge, error)

	Eraser

	// ListEdgesToAmong returns at most limit follow edges into followeeUID made by any of followerUIDs (1 to 30):
	// ListMutuals' per-chunk query and ListCommonGround's per person, billed as its matches (minimum 1).
	ListEdgesToAmong(ctx context.Context, followeeUID string, followerUIDs []string, limit int) ([]Edge, error)

	// ListEdges returns one page of follow edges, newest first. <= q.Limit reads.
	ListEdges(ctx context.Context, q EdgeQuery) ([]Edge, error)
	// FollowEdgeExists reports whether follows/{followerUID}_{followeeUID} exists: one point read whether or
	// not the document is there (GetProfileRelationship). A missing document is false, not an error.
	FollowEdgeExists(ctx context.Context, followerUID, followeeUID string) (bool, error)
	// FollowEdgesExist reports, for each follower, whether follows/{follower}_{followeeUID} exists: one batched read
	// (GetAll) of the distinct followers' edge docs (FollowLookup's cache-miss path). A missing document is false. The
	// error text names no uid.
	FollowEdgesExist(ctx context.Context, followeeUID string, followerUIDs []string) (map[string]bool, error)

	// RespondToRequest answers one pending follow request in a single transaction: accept, decline,
	// or a replay (the request is gone) that writes nothing. A requester at the 5,000 following cap is a LimitReachedError.
	RespondToRequest(ctx context.Context, a RespondArgs) (RespondOutcome, error)
	// CountRequests counts the pending requests addressed to uid, capped at 1,000.
	CountRequests(ctx context.Context, uid string) (int64, error)
}

// Deps are service's constructor dependencies.
type Deps struct {
	Repo  Repo
	Cache *Cache
	Flags FlagChecker
	// CursorKey signs opaque page tokens (config.CursorHMACKey).
	CursorKey []byte
	// ReadOnly is true when DEGRADED_MODE=readonly (config.DegradedReadonly). The list RPCs are
	// NO_SIDE_EFFECTS, so the degraded interceptor lets them through; ReadOnly makes the lazy clean-up
	// skip its one write so that mode stays write-free.
	ReadOnly bool
	// Events receives the post-commit FollowEvents.Followed hook (apiserver wires the notifications adapter).
	// Nil keeps the no-op.
	Events FollowEvents

	// Suggestions are the ListSuggestedUsers limits and curated list; zero or out-of-range values
	// fall back to the config defaults and bounds (SuggestionLimits.normalized).
	Suggestions SuggestionLimits
	// Suggester overrides the candidate source of ListSuggestedUsers (friends of friends with the curated fallback by
	// default). It is the seam for another candidate source or a precomputed list: callers see no change.
	Suggester Suggester

	// Protected is the one protected-author loader of the instance (built once in apiserver). Nil means nobody
	// is protected (the earlier behaviour): ListFollowers and ListFollowing then never answer PROTECTED_ACCOUNT.
	Protected identity.ProtectedAuthors
}

// service is the default Service implementation. It also implements Reader, FollowEvents, Eraser and
// identity.BlockChecker (all on this one concrete type — see the method set below and in follow.go,
// block.go, etc. as they land) so apiserver.Build wires a single object into every seam.
//
// directory (identity.Directory) is set after construction via SetDirectory, because identity.New needs
// this service as its BlockChecker and this service needs identity.Directory: apiserver.Build breaks that
// cycle by constructing this service first (without a directory), then identity.New with this service as
// BlockChecker, then calling SetDirectory(identitySvc) — safe because it happens once, synchronously, at
// startup before any request is served (cold-start wiring).
type service struct {
	repo      Repo
	cache     *Cache
	flags     FlagChecker
	cursorKey []byte
	directory identity.Directory
	now       func() time.Time
	readOnly  bool
	events    FollowEvents

	suggestions SuggestionLimits
	suggester   Suggester
	protected   identity.ProtectedAuthors
	common      CommonSource // nil until SetCommonSource
	// suggested is the per-viewer ListSuggestedUsers result cache (suggestion_cache.go).
	suggested *suggestionCache
	// similar holds the candidates of ListSimilarUsers per person, followNames the names SearchFollowing looks in per caller.
	similar     *cache.LRU[string, []string]
	followNames *cache.LRU[string, []followName]
}

// New builds the graph Service. Call SetDirectory once identity.Directory is available.
func New(d Deps) *service {
	s := &service{
		events:      d.Events,
		repo:        d.Repo,
		cache:       d.Cache,
		flags:       d.Flags,
		cursorKey:   d.CursorKey,
		now:         time.Now,
		readOnly:    d.ReadOnly,
		suggestions: d.Suggestions.normalized(),
		suggester:   d.Suggester,
		protected:   d.Protected,
	}
	s.suggested = newSuggestionCache(s.suggestions.CacheTTL)
	s.similar = cache.New[string, []string](similarCapacity, s.suggestions.CacheTTL)
	s.followNames = cache.New[string, []followName](followNamesCapacity, followNamesTTL)
	if s.events == nil {
		s.events = s // the no-op Followed below
	}
	if s.suggester == nil {
		fof := newFriendsOfFriends(s.repo, s.suggestions, func() time.Time { return s.now() })
		fof.inactive = s.knownInactive
		s.suggester = fof
	}
	return s
}

// SetDirectory wires identity.Directory after construction (see service's doc comment).
func (s *service) SetDirectory(d identity.Directory) {
	s.directory = d
}

// knownInactive is the friends-of-friends suggester's cache-only status probe (L-5): which uids the Directory's
// profile cache already knows are not ACTIVE. It looks at s.directory when called, because SetDirectory runs after New;
// a Directory that does not implement inactiveProber (a fake) knows nothing, so nothing is skipped.
func (s *service) knownInactive(uids []string) map[string]bool {
	if p, ok := s.directory.(inactiveProber); ok {
		return p.KnownInactive(uids)
	}
	return nil
}

var _ Service = (*service)(nil)
var _ Reader = (*service)(nil)
var _ BlockLookup = (*service)(nil)
var _ FollowEvents = (*service)(nil)
var _ identity.BlockChecker = (*service)(nil)
var _ identity.FollowRequestCounter = (*service)(nil)

var _ BatchReader = (*service)(nil)

// Snapshot implements Reader: cache-first read of graph/{uid}, 60s TTL.
func (s *service) Snapshot(ctx context.Context, uid string) (Snapshot, error) {
	if snap, ok := s.cache.Get(uid); ok {
		noteCacheHit(ctx, true)
		return snap, nil
	}
	noteCacheHit(ctx, false)
	snap, err := s.repo.GetSnapshot(ctx, uid)
	if err != nil {
		return Snapshot{}, err
	}
	s.cache.Set(uid, snap)
	return snap, nil
}

// Snapshots implements BatchReader: cache-first batched read of graph/{uid} for distinct uids, fetching misses in
// chunks of blockLookupChunk via repo.GetSnapshots and populating the 60s snapshot cache.
func (s *service) Snapshots(ctx context.Context, uids []string) (map[string]Snapshot, error) {
	out := make(map[string]Snapshot, len(uids))
	var misses []string
	seen := make(map[string]struct{}, len(uids))
	for _, uid := range uids {
		if uid == "" {
			continue
		}
		if _, dup := seen[uid]; dup {
			continue
		}
		seen[uid] = struct{}{}
		if snap, ok := s.cache.Get(uid); ok {
			noteCacheHit(ctx, true)
			out[uid] = snap
		} else {
			noteCacheHit(ctx, false)
			misses = append(misses, uid)
		}
	}
	for i := 0; i < len(misses); i += blockLookupChunk {
		chunk := misses[i:min(i+blockLookupChunk, len(misses))]
		got, err := s.repo.GetSnapshots(ctx, chunk)
		if err != nil {
			return nil, err
		}
		for _, uid := range chunk {
			snap := got[uid]
			s.cache.Set(uid, snap)
			out[uid] = snap
		}
	}
	return out, nil
}

// IsBlockedBy implements identity.BlockChecker: true if targetUID has blocked viewerUID, trusting the
// viewer's own cached blockedBy set unless it may be incomplete (overflow fallback), in which
// case it also reads targetUID's own .blocked array directly (cached 60s like every other read
// path; D8).
func (s *service) IsBlockedBy(ctx context.Context, viewerUID, targetUID string) (bool, error) {
	viewerSnap, err := s.Snapshot(ctx, viewerUID)
	if err != nil {
		return false, err
	}
	if viewerSnap.isBlockedBy(targetUID) {
		return true, nil
	}
	if !viewerSnap.BlockedByOverflow {
		return false, nil
	}
	targetSnap, err := s.Snapshot(ctx, targetUID)
	if err != nil {
		return false, err
	}
	return targetSnap.isBlocked(viewerUID), nil
}

// blockLookupChunk is how many graph docs one batched read of BlockersAmong fetches.
const blockLookupChunk = 25

// BlockersAmong implements BlockLookup: IsBlockedBy for many targets at once. It reads the viewer's snapshot (cached);
// without overflow that answers every candidate. With overflow, each candidate's own snapshot is taken from the cache,
// and the misses are read in batched GetAlls of blockLookupChunk docs, each cached like any Snapshot read (60 s) as
// soon as it lands. Reads: 0 or 1 for the viewer, plus at most MaxBlockLookup docs in at most 4 batched reads.
func (s *service) BlockersAmong(ctx context.Context, viewerUID string, candidateUIDs []string) (map[string]bool, error) {
	seen := make(map[string]bool, len(candidateUIDs))
	distinct := make([]string, 0, len(candidateUIDs))
	for _, uid := range candidateUIDs {
		if uid == "" || uid == viewerUID || seen[uid] {
			continue
		}
		seen[uid] = true
		distinct = append(distinct, uid)
	}
	if len(distinct) > MaxBlockLookup {
		return nil, fmt.Errorf("graph: block lookup of %d users exceeds %d", len(distinct), MaxBlockLookup)
	}
	out := map[string]bool{}
	if len(distinct) == 0 {
		return out, nil
	}
	viewer, err := s.Snapshot(ctx, viewerUID)
	if err != nil {
		return nil, fmt.Errorf("graph: block lookup: viewer graph: %w", err)
	}
	var misses []string
	for _, uid := range distinct {
		switch {
		case viewer.isBlockedBy(uid):
			out[uid] = true
		case !viewer.BlockedByOverflow:
			// The viewer's blockedBy is complete: not in it means not blocked.
		default:
			if snap, ok := s.cache.Get(uid); ok {
				noteCacheHit(ctx, true)
				if snap.isBlocked(viewerUID) {
					out[uid] = true
				}
				continue
			}
			misses = append(misses, uid)
		}
	}
	if len(misses) == 0 {
		return out, nil
	}
	noteCacheHit(ctx, false)
	// Chunked so one slow or failing batch costs only its own docs: each chunk is cached as soon as it lands, and a
	// later chunk's failure fails the call (the caller fails closed) without discarding the reads already made, so a
	// retry reads only what is still missing. At most MaxBlockLookup/blockLookupChunk (4) batched reads.
	for chunk := range slices.Chunk(misses, blockLookupChunk) {
		snaps, err := s.repo.GetSnapshots(ctx, chunk)
		if err != nil {
			return nil, fmt.Errorf("graph: block lookup: %w", err)
		}
		for _, uid := range chunk {
			snap := snaps[uid] // a missing doc is an empty Snapshot: nobody blocked
			s.cache.Set(uid, snap)
			if snap.isBlocked(viewerUID) {
				out[uid] = true
			}
		}
	}
	return out, nil
}

// IsFollowing implements identity.BlockChecker: whether viewerUID follows targetUID, from the viewer's cached snapshot
// (GetProfile has just loaded it for IsBlockedBy, so it is normally a cache hit).
func (s *service) IsFollowing(ctx context.Context, viewerUID, targetUID string) (bool, error) {
	snap, err := s.Snapshot(ctx, viewerUID)
	if err != nil {
		return false, err
	}
	return snap.isFollowing(targetUID), nil
}

// Followed implements FollowEvents as the default no-op; Deps.Events replaces it.
func (s *service) Followed(context.Context, string, string, time.Time) {}

// FollowRequested and FollowRequestAccepted implement FollowEvents as default no-ops; Deps.Events
// replaces them, and the follow-request paths call them.
func (s *service) FollowRequested(context.Context, string, string, time.Time)       {}
func (s *service) FollowRequestAccepted(context.Context, string, string, time.Time) {}

func notFoundErr() error {
	return apierr.New(connect.CodeNotFound, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "user not found")
}

func targetBlockedErr() error {
	return apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_TARGET_BLOCKED, "you have blocked this account; unblock first")
}

func limitReachedErr(limit string) error {
	return apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_LIMIT_REACHED, "limit reached").WithMeta("limit", limit)
}

// contentionErr is the retryable answer for a write that kept losing lock races (D1): UNAVAILABLE, never
// INTERNAL, so clients and the SLO alert treat it as transient.
func contentionErr() error {
	return apierr.New(connect.CodeUnavailable, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "temporarily busy, please retry").
		WithRetryAfter(time.Second)
}

// internalErr is the one place a mutation's unexpected repo error is shaped: lost lock races become the
// retryable contentionErr; anything else is wrapped with the raw uids redacted (security review L4), because
// mw.ErrorMapping logs the whole cause chain at ERROR and Firestore's own error text embeds document paths.
func (s *service) internalErr(op string, err error, uids ...string) error {
	if errors.Is(err, ErrContention) || store.IsContention(err) {
		return contentionErr()
	}
	// A client disconnect or deadline is not a server fault: no INTERNAL, no ERROR line (S4).
	switch {
	case errors.Is(err, context.Canceled) || status.Code(err) == codes.Canceled:
		return apierr.New(connect.CodeCanceled, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "request canceled")
	case errors.Is(err, context.DeadlineExceeded) || status.Code(err) == codes.DeadlineExceeded:
		return apierr.New(connect.CodeDeadlineExceeded, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "deadline exceeded")
	}
	return logger.RedactErr(fmt.Errorf("graph: %s: %w", op, err), uids...)
}

func selfActionErr(field string) error {
	return apierr.Validation(field, "cannot target yourself")
}

var _ Eraser = (*service)(nil)

// PurgeUser implements Eraser by delegating to the repo; the local cache entry for uid is
// dropped so this instance stops serving the purged graph.
func (s *service) PurgeUser(ctx context.Context, uid string, cp Checkpoint) (Checkpoint, bool, error) {
	logger.SetRequestField(ctx, fieldOp, "purge")
	next, done, err := s.repo.PurgeUser(ctx, uid, cp)
	s.cache.Invalidate(uid)
	return next, done, err
}
