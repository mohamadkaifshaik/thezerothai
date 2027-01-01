package posts

import (
	"context"
	"fmt"
	"log/slog"
	"strings"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/graph"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/limits"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// FlagName is the wire name PostService and TimelineService RPCs check (FEATURE_POSTS <-> "posts").
const FlagName = "posts"

// Request-log fields. They ride on the mw.Logging line through logger.RequestInfo; values are
// booleans, counts and enums only, never ids, handles or text.
// posts_op and outcome are set by the RPCs; the Reader sets only the cache field.
const fieldCacheHit = "posts_cache_hit"

// fieldMediaJob records what DeletePost did about the post_delete job: published | publish_failed (absent: no images).
const fieldMediaJob = "post_delete_job"

// Deps is everything New needs.
type Deps struct {
	// PostTextLimit verifies paid access for new long content. Nil keeps 280.
	PostTextLimit func(context.Context, string) (int, error)
	// ScheduleAccess refuses a caller who may not create or edit scheduled posts (Plus). Nil fails closed with
	// SUBSCRIPTION_REQUIRED, like articles. Listing, cancelling, "Post now" and the publish sweep never ask it: what was
	// accepted while the caller paid stays theirs to publish or clean up.
	ScheduleAccess func(ctx context.Context, uid string) error
	Repo           Repo
	Cache          *Cache
	Events         PostEvents
	// Jobs publishes the post_delete job for a deleted post that carried images. Nil disables it.
	Jobs PostDeleteJobs
	// Outbox makes the post_delete publish durable: an item staged in the delete batch, removed once Jobs published.
	// Nil (or a nil Jobs) keeps the best-effort publish.
	Outbox PostDeleteOutbox
	// Directory and Graph are only needed by Create (author profile, handle resolution, block filtering). They
	// are the other modules' api.go interfaces; a Reader-only service may leave them nil.
	Directory identity.Directory
	Graph     graph.Reader
	// PostsPerDay and NewAccountPostsPerDay are the daily CreatePost spam caps (config.QuotaConfig, quota.Posts); the
	// second applies while the account is younger than NewAccountWindow. PostsPerDay 0 turns the cap and the same-day
	// repeat-text check off (tests, opsctl).
	PostsPerDay           int64
	NewAccountPostsPerDay int64
	NewAccountWindow      time.Duration
	// Links releases a deleted REPOST's reposts doc and counters (engagement). Nil: a REPOST deleted through
	// DeletePost leaves its reposts doc to the post_delete job's reconciliation. Wired late (SetRepostLinks).
	Links RepostLinks
	// CursorKey seals GetThread and ListScheduledPosts page tokens (config.CursorHMACKey). Required only for those.
	CursorKey []byte
	// Scheduled and Schedule enable the Scheduler (SchedulePost, ListScheduledPosts, CancelScheduledPost).
	// A nil Scheduled leaves them returning an internal error; the wiring never calls them then (the flag is off).
	Scheduled ScheduledRepo
	Schedule  ScheduleLimits
	// Sweep enables the Sweeper, the scheduled-post publish sweep behind the cron route. A zero value
	// leaves Sweep returning an error; the wiring never mounts the route then.
	Sweep SweepDeps
	// Poll holds the poll creation limits (config.Composer). The zero value rejects every poll.
	Poll PollLimits
	// Now is overridable for tests; nil means time.Now.
	Now func() time.Time
}

type service struct {
	postTextLimit  func(context.Context, string) (int, error)
	scheduleAccess func(context.Context, string) error
	repo           Repo
	cache          *Cache
	threads        *threadCache // the shared first rows of open threads (thread_cache.go)
	events         PostEvents
	jobs           PostDeleteJobs
	outbox         PostDeleteOutbox
	links          RepostLinks
	directory      identity.Directory
	graph          graph.Reader
	now            func() time.Time
	cursorKey      []byte
	scheduled      ScheduledRepo
	schedule       ScheduleLimits
	poll           PollLimits
	sweep          SweepDeps
	// sweepTimeLeft is a test seam: the time left in the sweep run. Nil means the context deadline against real time.
	sweepTimeLeft func(ctx context.Context) time.Duration

	postsPerDay           int64
	newAccountPostsPerDay int64
	newAccountWindow      time.Duration
	// allowAnonymous is set only by WithAllowAnonymous (wired from config.AuthEmulator); the default is false.
	allowAnonymous bool
	// answers joins a quote to the Full Story of the post it quotes (SetStoryAnswers); nil refuses a full_story_reason.
	answers StoryAnswers
	// protected is the protected-set loader (WithProtectedAuthors); nil until it is wired, then nobody is protected.
	protected identity.ProtectedAuthors
	aud       *Audience
	// community is the CreatePost gate (SetCommunityGate); nil = a set community_id is FEATURE_DISABLED.
	community CommunityGate
	// beacons is the plan reader of CreatePost's beacon_id (SetBeaconPlans); nil fails closed with FEATURE_DISABLED.
	beacons BeaconPlans
	// scams is the Full Story scam-link index (SetScamLinks) and reputation the optional outside link check
	// (SetLinkReputation); nil checks nothing.
	scams      ScamLinks
	reputation LinkReputation
	// shortLinks resolves link shorteners in a new post before the scam-link check (SetShortLinks); nil resolves none.
	shortLinks ShortLinks
	// fullStoryOff is FEATURE_FULL_STORY off for everyone (SetFullStoryOff), for the paths that run without a request
	// (a scheduled post published by the sweep or by PublishScheduledPostNow); nil counts as off.
	fullStoryOff func() bool
}

// Option configures New.
type Option func(*service)

// WithAllowAnonymous lets anonymous sign-ins post. Wire it from config.AuthEmulator only:
// never from a request or a global.
func WithAllowAnonymous(allow bool) Option {
	return func(s *service) { s.allowAnonymous = allow }
}

// WithProtectedAuthors wires the loader of the protected-author set that posts.Audience consults.
// Without it nobody is protected and the predicate costs nothing.
func WithProtectedAuthors(p identity.ProtectedAuthors) Option {
	return func(s *service) { s.protected = p }
}

// New builds the posts service. A nil Events defaults to the no-op hook.
func New(d Deps, opts ...Option) Service {
	s := &service{
		postTextLimit: d.PostTextLimit, scheduleAccess: d.ScheduleAccess,
		repo: d.Repo, cache: d.Cache, events: d.Events, jobs: d.Jobs, outbox: d.Outbox, links: d.Links, now: d.Now,
		postsPerDay: d.PostsPerDay, newAccountPostsPerDay: d.NewAccountPostsPerDay, newAccountWindow: d.NewAccountWindow,
		directory: d.Directory, graph: d.Graph, cursorKey: d.CursorKey, scheduled: d.Scheduled, schedule: d.Schedule, poll: d.Poll, sweep: d.Sweep,
	}
	for _, o := range opts {
		o(s)
	}
	s.aud = newAudience(s.protected, s.blockedBy)
	if s.events == nil {
		s.events = NopEvents{}
	}
	if s.now == nil {
		s.now = time.Now
	}
	s.threads = newThreadCache(func() time.Time { return s.now() })
	if s.sweep.Log == nil {
		s.sweep.Log = slog.New(slog.DiscardHandler)
	}
	return s
}

var _ Service = (*service)(nil)

// clampLimit maps a requested query Limit onto 1..MaxLimit (0 or negative means the default page size).
func clampLimit(n int) int {
	return limits.Clamp(n, limits.DefaultPageSize, limits.MaxPageSize)
}

// Get implements Reader.
func (s *service) Get(ctx context.Context, id string) (*Post, error) {
	m, err := s.GetMany(ctx, []string{id})
	if err != nil {
		return nil, err
	}
	p, ok := m[id]
	if !ok {
		return nil, ErrNotFound
	}
	return p, nil
}

// GetMany implements Reader: cache-first, then one GetAll for the misses (rule 6: no reads in a loop). Absence
// is never cached, so a deleted post is NOT_FOUND as soon as its own cache entry expires (<= CACHE_TTL).
func (s *service) GetMany(ctx context.Context, ids []string) (map[string]*Post, error) {
	out := make(map[string]*Post, len(ids))
	var missing []string
	seen := make(map[string]struct{}, len(ids))
	for _, id := range ids {
		if _, dup := seen[id]; dup {
			continue
		}
		// An empty id or one with a path separator is never a post id (Firestore would treat it as another
		// path or reject it); refuse before any cache or read.
		if id == "" || strings.Contains(id, "/") {
			return nil, ErrInvalidID
		}
		seen[id] = struct{}{}
		if len(seen) > MaxGetMany {
			return nil, fmt.Errorf("posts: GetMany of more than %d ids", MaxGetMany)
		}
		if p, ok := s.cache.GetPost(id); ok {
			out[id] = p
			continue
		}
		missing = append(missing, id)
	}
	readAt := s.now()
	// A per-request count: a request that calls several Reader methods sums its hits.
	logger.AddRequestCount(ctx, fieldCacheHit, int64(len(out)))
	if len(missing) == 0 {
		return out, nil
	}
	found, err := s.repo.GetAll(ctx, missing)
	if err != nil {
		return nil, err
	}
	for id, p := range found {
		s.cache.SetPostRead(p, readAt)
		out[id] = p
	}
	return out, nil
}

// ByAuthors implements Reader. No authors means no query.
func (s *service) ByAuthors(ctx context.Context, authorIDs []string, w Window, limit int) ([]*Post, error) {
	if len(authorIDs) == 0 {
		return nil, nil
	}
	if len(authorIDs) > MaxByAuthors {
		return nil, fmt.Errorf("posts: ByAuthors of %d authors exceeds the limit of %d", len(authorIDs), MaxByAuthors)
	}
	if err := w.validate(); err != nil {
		return nil, err
	}
	readAt := s.now()
	out, err := s.repo.ByAuthors(ctx, authorIDs, w, clampLimit(limit))
	if err != nil {
		return nil, err
	}
	s.fill(out, readAt)
	return out, nil
}

// ByAuthor implements Reader.
func (s *service) ByAuthor(ctx context.Context, authorID string, includeReplies bool, w Window, limit int) ([]*Post, error) {
	if authorID == "" {
		return nil, fmt.Errorf("posts: ByAuthor needs an author id")
	}
	if err := w.validate(); err != nil {
		return nil, err
	}
	readAt := s.now()
	out, err := s.repo.ByAuthor(ctx, authorID, includeReplies, w, clampLimit(limit))
	if err != nil {
		return nil, err
	}
	s.fill(out, readAt)
	return out, nil
}

// ByAuthorMedia implements Reader (Q-M). Needs the hasMedia composite index READY.
func (s *service) ByAuthorMedia(ctx context.Context, authorID string, w Window, limit int) ([]*Post, error) {
	if authorID == "" {
		return nil, fmt.Errorf("posts: ByAuthorMedia needs an author id")
	}
	if err := w.validate(); err != nil {
		return nil, err
	}
	readAt := s.now()
	out, err := s.repo.ByAuthorMedia(ctx, authorID, w, clampLimit(limit))
	if err != nil {
		return nil, err
	}
	s.fill(out, readAt)
	return out, nil
}

// ByAuthorKind implements Reader (Q-B). Needs the kind composite index READY.
func (s *service) ByAuthorKind(ctx context.Context, authorID string, kind Kind, w Window, limit int) ([]*Post, error) {
	if authorID == "" {
		return nil, fmt.Errorf("posts: ByAuthorKind needs an author id")
	}
	switch kind {
	case KindPost, KindReply, KindQuote, KindRepost:
	default:
		return nil, fmt.Errorf("posts: ByAuthorKind of unknown kind %q", kind)
	}
	if err := w.validate(); err != nil {
		return nil, err
	}
	readAt := s.now()
	out, err := s.repo.ByAuthorKind(ctx, authorID, kind, w, clampLimit(limit))
	if err != nil {
		return nil, err
	}
	s.fill(out, readAt)
	return out, nil
}

// ByHashtag implements Reader (Q-T).
func (s *service) ByHashtag(ctx context.Context, tag string, w Window, limit int) ([]*Post, error) {
	if tag == "" || strings.ContainsAny(tag, "# \t\r\n") {
		return nil, fmt.Errorf("posts: ByHashtag needs a bare tag body")
	}
	if err := w.validate(); err != nil {
		return nil, err
	}
	readAt := s.now()
	out, err := s.repo.ByHashtag(ctx, tag, w, clampLimit(limit))
	if err != nil {
		return nil, err
	}
	s.fill(out, readAt)
	return out, nil
}

// ByMediaFeed implements Reader (the global media feed).
func (s *service) ByMediaFeed(ctx context.Context, w Window, limit int) ([]*Post, error) {
	return s.globalFeed(ctx, w, limit, s.repo.ByMediaFeed)
}

// ByLatestFeed implements Reader (the global newest-posts feed).
func (s *service) ByLatestFeed(ctx context.Context, w Window, limit int) ([]*Post, error) {
	return s.globalFeed(ctx, w, limit, s.repo.ByLatestFeed)
}

// globalFeed runs one of the global (author-less) Trending feed queries: validate the window, clamp the limit, fill the
// posts cache from the result.
func (s *service) globalFeed(ctx context.Context, w Window, limit int, query func(context.Context, Window, int) ([]*Post, error)) ([]*Post, error) {
	if err := w.validate(); err != nil {
		return nil, err
	}
	readAt := s.now()
	out, err := query(ctx, w, clampLimit(limit))
	if err != nil {
		return nil, err
	}
	s.fill(out, readAt)
	return out, nil
}

// CreatedAfter implements Reader (Q-W). Results are projected (partial) posts and are
// deliberately NOT put in the posts cache or the author-recent cache.
func (s *service) CreatedAfter(ctx context.Context, after Position, limit int) ([]*Post, error) {
	if after.CreatedAt.IsZero() {
		return nil, fmt.Errorf("posts: CreatedAfter needs a watermark time")
	}
	return s.repo.CreatedAfter(ctx, after, limits.Clamp(limit, limits.DefaultPageSize, MaxCreatedAfterLimit))
}

// recentRepo is the newest-first query; FirestoreRepo has it. A Repo without it refuses Recent.
type recentRepo interface {
	Recent(ctx context.Context, limit int) ([]*Post, error)
}

// Recent implements RecentReader. The posts are PROJECTED (see RecentReader) and are never cached.
func (s *service) Recent(ctx context.Context, limit int) ([]*Post, error) {
	r, ok := s.repo.(recentRepo)
	if !ok {
		return nil, fmt.Errorf("posts: Recent needs the newest-first query")
	}
	return r.Recent(ctx, limits.Clamp(limit, MaxRecentLimit, MaxRecentLimit))
}

// fill puts results of a read that started at readAt in the posts cache (every read path fills it),
// skipping posts this instance deleted since the read began.
func (s *service) fill(ps []*Post, readAt time.Time) {
	for _, p := range ps {
		s.cache.SetPostRead(p, readAt)
	}
}

func (w Window) validate() error {
	if w.Before != nil && w.Before.ID == "" {
		return fmt.Errorf("posts: window Before needs a post id")
	}
	if w.After != nil && w.After.ID == "" {
		return fmt.Errorf("posts: window After needs a post id")
	}
	return nil
}

// AuthorRecent implements Reader.
func (s *service) AuthorRecent(authorID string) (Recent, bool) {
	return s.cache.AuthorRecent(authorID)
}

// The posts service is the Reader timeline is wired with: it must keep implementing the batch, or Home silently falls
// back to one cache lock per followee.
var _ AuthorRecentBatcher = (*service)(nil)

// AuthorRecentMany implements AuthorRecentBatcher.
func (s *service) AuthorRecentMany(authorIDs []string) ([]Recent, []bool) {
	return s.cache.AuthorRecentMany(authorIDs)
}

// StoreAuthorRecent implements Reader.
func (s *service) StoreAuthorRecent(authorID string, newest []*Post, truncated bool, loadedAt time.Time) {
	s.cache.StoreAuthorRecent(authorID, newest, truncated, loadedAt)
	s.fill(newest, loadedAt)
}
