package stories

import (
	"cmp"
	"context"
	"errors"
	"fmt"
	"net/http"
	"slices"
	"strings"
	"time"

	"cloud.google.com/go/firestore"
	"connectrpc.com/connect"
	"google.golang.org/protobuf/types/known/timestamppb"

	sv "github.com/dzeroth/dzeroth/backend/gen/dzeroth/stories/v1"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/stories/v1/storiesv1connect"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/cache"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/idempotency"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ids"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// AddStoryNodeDeadline bounds one AddStoryNode call (source resolve <= 3 s, RDAP <= 2 s, then the transaction).
const AddStoryNodeDeadline = 8 * time.Second

// IDs draws 19-digit Snowflake ids (*snowflake.Node).
type IDs interface{ Generate() string }

// Server is StoryService. Every RPC runs flag -> validation -> idempotency -> policy -> repo, and takes the caller from
// the verified token only.
type Server struct {
	storiesv1connect.UnimplementedStoryServiceHandler
	repo     repository
	audience Audience
	accounts Accounts
	flags    posts.FlagChecker
	ids      IDs
	now      func() time.Time
	// The anti-brigading seams (Options); each nil one skips its rule.
	follows Follows
	domains DomainAges
	hasher  *VoteHasher
	// scam matches a source link against the operator scam list (WithScamLinks).
	scam posts.ScamLinks
	// identityGate requires a verified email (or a Google or Apple sign-in) to add context (WithVerifiedEmail).
	identityGate, allowAnonymous bool
	// redirects resolves source links to their final page (WithRedirects); nil keeps the typed link (the shortener
	// denylist still applies).
	redirects Redirects
	// people names the authors who chose to be named (WithPeople); nil names nobody.
	people People
	// answers makes the join of an answer durable (WithAnswers); nil only tries it once.
	answers WorkOutbox
	// outcomes follows up a note that ratings published or dismissed (WithOutcomes); nil follows nothing up.
	outcomes *Outcomes
	// readers remembers who opened which story lately, so a repeat counts once (reads.go).
	readers *cache.LRU[string, struct{}]
}

// Option configures the anti-brigading seams of the Server.
type Option func(*Server)

// WithFollows wires follow-graph isolation (a vote that serves an account the voter follows does not count).
func WithFollows(f Follows) Option { return func(s *Server) { s.follows = f } }

// WithDomainAges wires the source domain-age rule (sources registered less than 90 days ago are refused).
func WithDomainAges(d DomainAges) Option { return func(s *Server) { s.domains = d } }

// WithVoteHasher wires device and network vote deduplication.
func WithVoteHasher(h *VoteHasher) Option { return func(s *Server) { s.hasher = h } }

// WithRedirects sets the source-link redirect resolver (NewRedirectResolver).
func WithRedirects(r Redirects) Option { return func(s *Server) { s.redirects = r } }

// WithScamLinks refuses source links on the operator scam list ("scam_source").
func WithScamLinks(l posts.ScamLinks) Option { return func(s *Server) { s.scam = l } }

// WithVerifiedEmail applies the identity gate posting uses (authn.RequireVerifiedEmail) to AddStoryNode;
// allowAnonymous is true only against the emulator.
func WithVerifiedEmail(allowAnonymous bool) Option {
	return func(s *Server) { s.identityGate, s.allowAnonymous = true, allowAnonymous }
}

// WithAnswers wires the outbox of the posts that answer with a full story (answers.go).
func WithAnswers(o WorkOutbox) Option { return func(s *Server) { s.answers = o } }

// WithOutcomes wires what follows a published or dismissed note: notifications and the copies of its post.
func WithOutcomes(o *Outcomes) Option {
	return func(s *Server) {
		s.outcomes = o
		if r, ok := s.repo.(*firestoreRepo); ok {
			r.outbox = o.Outbox
		}
	}
}

var _ storiesv1connect.StoryServiceHandler = (*Server)(nil)

// NewServer builds StoryService on Firestore. links is the posts repo (the story link), audience the posts service
// (who may see the post), accounts the identity adapter (the troll gate).
func NewServer(client *firestore.Client, links PostLinker, audience Audience, accounts Accounts, fc posts.FlagChecker, idGen IDs, opts ...Option) *Server {
	s := &Server{repo: newFirestoreRepo(client, links), audience: audience, accounts: accounts, flags: fc, ids: idGen, now: time.Now, readers: newReaders()}
	for _, o := range opts {
		o(s)
	}
	return s
}

// guard is the flag check, before any read: FEATURE_DISABLED (metadata feature=full_story) while it is off for the caller.
func (s *Server) guard(ctx context.Context) (string, error) {
	uid, ok := authn.UIDFromContext(ctx)
	if !ok || uid == "" {
		return "", apierr.New(connect.CodeUnauthenticated, 0, "unauthenticated")
	}
	var enabled func(uid, name string) bool
	if s.flags != nil {
		enabled = s.flags.Enabled
	}
	if err := flags.Guard(ctx, enabled, uid, FlagName); err != nil {
		var ae *apierr.Error
		if errors.As(err, &ae) {
			return "", ae.WithMeta("feature", FlagName)
		}
		return "", err
	}
	return uid, nil
}

func keyValid(key string) error {
	if !idempotency.KeyFormatValid(key) {
		return apierr.Validation("idempotency_key", "idempotency_key must be 16-64 characters of [A-Za-z0-9_-]")
	}
	return nil
}

func nodeIDValid(id string) error {
	if !ids.ValidPostID(id) {
		return apierr.Validation("node_id", "node_id must be a 19-digit id")
	}
	return nil
}

// authorizeStory is the read rule of every story RPC: the caller acts through postID, a post they may see
// (posts.Service.GetForViewer) that belongs to storyID (for a repost row the client sends the original's id). Anything
// else is the one NOT_FOUND, so a story id alone never reveals a story, and a story reached through a post the caller
// may not see (a blocked author, a private account, a hidden post) stays hidden.
func (s *Server) authorizeStory(ctx context.Context, uid, postID, storyID string) error {
	if !ids.ValidPostID(postID) {
		return apierr.Validation("post_id", "post_id must be a 19-digit id")
	}
	p, err := s.audience.GetForViewer(ctx, uid, postID)
	if err != nil {
		if errors.Is(err, posts.ErrNotFound) || apierr.ToConnect(err).Code() == connect.CodeNotFound {
			return errStoryNotFound()
		}
		return fmt.Errorf("stories: authorize story post: %w", err)
	}
	if p.StoryID == "" || p.StoryID != storyID {
		return errStoryNotFound()
	}
	return nil
}

// GetStory implements StoryService.GetStory.
func (s *Server) GetStory(ctx context.Context, req *connect.Request[sv.GetStoryRequest]) (*connect.Response[sv.GetStoryResponse], error) {
	uid, err := s.guard(ctx)
	if err != nil {
		return nil, err
	}
	id := req.Msg.GetStoryId()
	if !ids.ValidPostID(id) {
		return nil, apierr.Validation("story_id", "story_id must be a 19-digit id")
	}
	if err = s.authorizeStory(ctx, uid, req.Msg.GetPostId(), id); err != nil {
		return nil, err
	}
	st, err := s.repo.story(ctx, id)
	if errors.Is(err, ErrStoryNotFound) {
		return nil, errStoryNotFound()
	}
	if err != nil {
		return nil, err
	}
	nodes, err := s.repo.nodes(ctx, id)
	if err != nil {
		return nil, err
	}
	nodes = slices.DeleteFunc(nodes, func(n *nodeDoc) bool { return n.Status == nodeRejected })
	nodeIDs := make([]string, len(nodes))
	for i, n := range nodes {
		nodeIDs[i] = n.ID
	}
	mine, err := s.repo.votes(ctx, uid, nodeIDs)
	if err != nil {
		return nil, err
	}
	out := &sv.GetStoryResponse{Story: storyToWire(st)}
	// Unreviewed notes (pending, held, frozen) are for the people who can rate them: accounts that earn a vote, the
	// note's author, and anyone who already voted on or reported it (so an excluded voter still sees its own vote).
	// Every other reader sees only the published timeline (Full Story audit P2-1).
	rater := s.canRate(ctx, uid)
	names := s.names(ctx, uid, nodes)
	for _, n := range orderNodes(nodes) {
		w := nodeToWire(n, mine[n.ID], uid)
		switch {
		case n.Status == nodePublished:
			names.sign(w, n)
			out.Published = append(out.Published, w)
		case rater || n.AuthorID == uid || mine[n.ID] != nil:
			out.Pending = append(out.Pending, w)
		}
	}
	return connect.NewResponse(out), nil
}

// orderNodes is the sheet's order: PUBLISHED nodes by phase (BEFORE first), then helpful_count descending, then oldest
// first; PENDING nodes newest first. The relative order of the two groups does not matter (GetStory splits them).
func orderNodes(ns []*nodeDoc) []*nodeDoc {
	out := slices.Clone(ns)
	phaseRank := func(p string) int {
		if p == phaseBefore {
			return 0
		}
		return 1
	}
	slices.SortStableFunc(out, func(a, b *nodeDoc) int {
		ap, bp := a.Status == nodePublished, b.Status == nodePublished
		switch {
		case ap != bp:
			if ap {
				return -1
			}
			return 1
		case ap:
			if c := cmp.Compare(phaseRank(a.Phase), phaseRank(b.Phase)); c != 0 {
				return c
			}
			if c := cmp.Compare(b.Helpful, a.Helpful); c != 0 {
				return c
			}
			return a.CreatedAt.Compare(b.CreatedAt)
		default:
			if c := b.CreatedAt.Compare(a.CreatedAt); c != 0 {
				return c
			}
			return strings.Compare(b.ID, a.ID)
		}
	})
	return out
}

// AddStoryNode implements StoryService.AddStoryNode.
func (s *Server) AddStoryNode(ctx context.Context, req *connect.Request[sv.AddStoryNodeRequest]) (*connect.Response[sv.AddStoryNodeResponse], error) {
	// One deadline for the whole call: the outside checks (redirects, RDAP) and the transaction together.
	ctx, cancel := context.WithTimeout(ctx, AddStoryNodeDeadline)
	defer cancel()
	uid, err := s.guard(ctx)
	if err != nil {
		return nil, err
	}
	m := req.Msg
	if err = keyValid(m.GetIdempotencyKey()); err != nil {
		return nil, err
	}
	in, err := s.validateAdd(m)
	if err != nil {
		return nil, err
	}
	in.UID = uid
	if s.identityGate {
		if err = authn.RequireVerifiedEmail(ctx, s.allowAnonymous, "adding context"); err != nil {
			return nil, err
		}
	}
	in.IdemKey = idempotency.Key(uid, rpcAddStoryNode, m.GetIdempotencyKey())
	// A retry is answered from its record before any network check: the source may have changed since (a redirect
	// added, a lookup failing) and must not turn a node that was created into an error.
	if res, ok, err := s.repo.replayed(ctx, in); err != nil {
		return nil, err
	} else if ok {
		return connect.NewResponse(&sv.AddStoryNodeResponse{Story: summaryToWire(res.Story), Node: nodeToWire(res.Node, nil, uid)}), nil
	}
	if err = s.gate(ctx, uid); err != nil {
		return nil, err
	}
	p, err := s.audience.GetForViewer(ctx, uid, in.PostID)
	if err != nil {
		if errors.Is(err, posts.ErrNotFound) || apierr.ToConnect(err).Code() == connect.CodeNotFound {
			return nil, errPostNotFound()
		}
		return nil, fmt.Errorf("stories: authorize post: %w", err)
	}
	if p.Kind == posts.KindRepost {
		return nil, precondition(reasonPostKind, "add context to the original post, not the repost")
	}
	if in.SourceURL != "" {
		// The source is judged, and stored, as the page it finally lands on (no shorteners, redirects followed).
		if in.SourceURL, err = s.resolveSource(ctx, in.SourceURL); err != nil {
			return nil, err
		}
		if err = s.checkSource(ctx, in.SourceURL, p.Text); err != nil {
			return nil, err
		}
	}
	in.PostAuthorID = p.AuthorID
	in.Now = s.now().UTC()
	in.NewStoryID, in.NewNodeID = s.ids.Generate(), s.ids.Generate()
	in.AuthorNetwork = s.hasher.subnet(in.NewNodeID, req.Header())
	res, err := s.repo.add(ctx, in)
	if err != nil {
		return nil, err
	}
	logger.SetRequestField(ctx, "story_node_added", true)
	return connect.NewResponse(&sv.AddStoryNodeResponse{Story: summaryToWire(res.Story), Node: nodeToWire(res.Node, nil, uid)}), nil
}

// validateAdd is AddStoryNode's field rules (0 reads) and its idempotency hash over the normalized request.
func (s *Server) validateAdd(m *sv.AddStoryNodeRequest) (addInput, error) {
	in := addInput{PostID: m.GetPostId(), StoryID: m.GetStoryId()}
	if !ids.ValidPostID(in.PostID) {
		return in, apierr.Validation("post_id", "post_id must be a 19-digit id")
	}
	if in.StoryID != "" && !ids.ValidPostID(in.StoryID) {
		return in, apierr.Validation("story_id", "story_id must be a 19-digit id")
	}
	switch m.GetPhase() {
	case sv.StoryPhase_STORY_PHASE_BEFORE:
		in.Phase = phaseBefore
	case sv.StoryPhase_STORY_PHASE_AFTER:
		in.Phase = phaseAfter
	default:
		return in, apierr.Validation("phase", "phase must be BEFORE or AFTER")
	}
	switch m.GetStoryType() {
	case sv.StoryType_STORY_TYPE_UNSPECIFIED, sv.StoryType_STORY_TYPE_EVENT:
		in.Type = typeEvent
	case sv.StoryType_STORY_TYPE_CLAIM:
		in.Type = typeClaim
	default:
		return in, apierr.Validation("story_type", "story_type must be EVENT or CLAIM")
	}
	var err error
	if in.Summary, err = validateSummary(m.GetSummary()); err != nil {
		return in, err
	}
	// The link is optional; one that is given is checked in full.
	if strings.TrimSpace(m.GetSourceUrl()) != "" {
		if in.SourceURL, err = validateSourceURL(m.GetSourceUrl()); err != nil {
			return in, err
		}
	}
	if in.Reason, err = reasonFromWire(m.GetReason()); err != nil {
		return in, err
	}
	in.ShowAuthor = m.GetShowAuthor()
	if strings.TrimSpace(m.GetTitle()) != "" {
		if in.Title, err = validateTitle(m.GetTitle()); err != nil {
			return in, err
		}
	}
	parts := []string{
		"post=" + in.PostID, "story=" + in.StoryID, "title=" + in.Title, "type=" + in.Type, "phase=" + in.Phase,
		"summary=" + in.Summary, "source=" + in.SourceURL,
	}
	// Only when set, so a request without them hashes as it did before they existed (a retry across a deploy).
	if in.Reason != "" {
		parts = append(parts, "reason="+in.Reason)
	}
	if in.ShowAuthor {
		parts = append(parts, "named=1")
	}
	in.RequestHash = idempotency.HashRequest(strings.Join(parts, "\x00"))
	return in, nil
}

// gate is the troll gate: an account at least MinAccountAge old, or one with a verified badge. A failed read fails
// closed (the error passes through).
func (s *Server) gate(ctx context.Context, uid string) error {
	if s.accounts == nil {
		return precondition(reasonAccountTooNew, "new accounts can add context after 7 days")
	}
	created, verified, err := s.accounts.Standing(ctx, uid)
	if err != nil {
		return logger.RedactErr(fmt.Errorf("stories: account standing: %w", err), uid)
	}
	if verified || (!created.IsZero() && s.now().Sub(created) >= MinAccountAge) {
		return nil
	}
	return precondition(reasonAccountTooNew, "new accounts can add context after 7 days")
}

func voteFromWire(v sv.StoryVote) (string, error) {
	switch v {
	case sv.StoryVote_STORY_VOTE_HELPFUL:
		return voteHelpful, nil
	case sv.StoryVote_STORY_VOTE_UNHELPFUL:
		return voteUnhelpful, nil
	case sv.StoryVote_STORY_VOTE_NO_CONTEXT_NEEDED:
		return voteNoContext, nil
	}
	return "", apierr.Validation("vote", "vote must be HELPFUL, UNHELPFUL or NO_CONTEXT_NEEDED")
}

// VoteStoryNode implements StoryService.VoteStoryNode. The vote doc is a natural key (one per account per node), so the
// idempotency_key is validated for format only.
func (s *Server) VoteStoryNode(ctx context.Context, req *connect.Request[sv.VoteStoryNodeRequest]) (*connect.Response[sv.VoteStoryNodeResponse], error) {
	uid, err := s.guard(ctx)
	if err != nil {
		return nil, err
	}
	m := req.Msg
	if err = keyValid(m.GetIdempotencyKey()); err != nil {
		return nil, err
	}
	if err = nodeIDValid(m.GetNodeId()); err != nil {
		return nil, err
	}
	v, err := voteFromWire(m.GetVote())
	if err != nil {
		return nil, err
	}
	in, err := s.earnedInput(ctx, uid, m.GetPostId(), m.GetNodeId(), m.GetDeviceToken(), v, req.Header(), "you cannot rate your own context")
	if err != nil {
		return nil, err
	}
	res, err := s.repo.vote(ctx, in)
	if errors.Is(err, ErrNodeNotFound) {
		return nil, errNodeNotFound()
	}
	if err != nil {
		return nil, err
	}
	if res.Transition != transitionNone {
		logger.SetRequestField(ctx, "story_node_transition", string(res.Transition))
	}
	if res.Mine != nil {
		logger.SetRequestField(ctx, "story_vote_counted", res.Mine.Weight > 0)
	}
	s.outcomes.now(ctx, res.Outcome)
	return connect.NewResponse(&sv.VoteStoryNodeResponse{Node: nodeToWire(res.Node, res.Mine, uid), Story: summaryToWire(res.Story)}), nil
}

// earnedInput is the part VoteStoryNode and ReportStoryNode share: the device token rule, the node (NOT_FOUND), the
// story read rule through postID (authorizeStory, NOT_FOUND as for an unknown node), the caller's own node refused
// before any other read, the earned-vote eligibility of this vote ("" for a report) and the per-node device and network
// hashes. Every vote type and every report is weighed this way, so dismissal (no_context_needed) and the report freeze
// cannot be brigaded either.
func (s *Server) earnedInput(ctx context.Context, uid, postID, nodeID, deviceToken, vote string, h http.Header, ownMsg string) (voteInput, error) {
	if err := validateDeviceToken(deviceToken); err != nil {
		return voteInput{}, err
	}
	if !ids.ValidPostID(postID) {
		return voteInput{}, apierr.Validation("post_id", "post_id must be a 19-digit id")
	}
	n, err := s.repo.node(ctx, nodeID)
	if errors.Is(err, ErrNodeNotFound) {
		return voteInput{}, errNodeNotFound()
	}
	if err != nil {
		return voteInput{}, err
	}
	if err = s.authorizeStory(ctx, uid, postID, n.StoryID); err != nil {
		if apierr.ToConnect(err).Code() == connect.CodeNotFound {
			return voteInput{}, errNodeNotFound()
		}
		return voteInput{}, err
	}
	if n.AuthorID == uid {
		return voteInput{}, precondition(reasonOwnNode, ownMsg)
	}
	eligible, err := s.eligible(ctx, uid, n, vote)
	if err != nil {
		return voteInput{}, err
	}
	if s.hasher != nil && deviceToken == "" {
		// Device dedup is on and the call names no device: it would dodge the one-account-per-device rule (a scripted
		// client simply leaves the token out; the app always sends one), so it is recorded but never counted.
		eligible = false
	}
	return voteInput{
		UID: uid, NodeID: n.ID, Vote: vote, Eligible: eligible, Now: s.now().UTC(),
		DeviceHash: s.hasher.device(n.ID, deviceToken), SubnetHash: s.hasher.subnet(n.ID, h),
	}, nil
}

// ReportStoryNode implements StoryService.ReportStoryNode (natural key, as VoteStoryNode).
func (s *Server) ReportStoryNode(ctx context.Context, req *connect.Request[sv.ReportStoryNodeRequest]) (*connect.Response[sv.ReportStoryNodeResponse], error) {
	uid, err := s.guard(ctx)
	if err != nil {
		return nil, err
	}
	m := req.Msg
	if err = keyValid(m.GetIdempotencyKey()); err != nil {
		return nil, err
	}
	if err = nodeIDValid(m.GetNodeId()); err != nil {
		return nil, err
	}
	in, err := s.earnedInput(ctx, uid, m.GetPostId(), m.GetNodeId(), m.GetDeviceToken(), voteNone, req.Header(), "you cannot report your own context")
	if err != nil {
		return nil, err
	}
	res, err := s.repo.report(ctx, in)
	if errors.Is(err, ErrNodeNotFound) {
		return nil, errNodeNotFound()
	}
	if err != nil {
		return nil, err
	}
	if res.Transition != transitionNone {
		logger.SetRequestField(ctx, "story_node_transition", string(res.Transition))
	}
	if res.Mine != nil {
		logger.SetRequestField(ctx, "story_report_counted", res.Mine.ReportWeight > 0)
	}
	s.outcomes.now(ctx, res.Outcome)
	return connect.NewResponse(&sv.ReportStoryNodeResponse{}), nil
}

// Wire conversion.

func storyTypeToWire(t string) sv.StoryType {
	if t == typeClaim {
		return sv.StoryType_STORY_TYPE_CLAIM
	}
	return sv.StoryType_STORY_TYPE_EVENT
}

func storyStatusToWire(s string) sv.StoryStatus {
	switch s {
	case storyVerified:
		return sv.StoryStatus_STORY_STATUS_VERIFIED
	case storyDisputed:
		return sv.StoryStatus_STORY_STATUS_DISPUTED
	case storyScam:
		return sv.StoryStatus_STORY_STATUS_SCAM_WARNING
	}
	return sv.StoryStatus_STORY_STATUS_DEVELOPING
}

func clampInt32(v int64) int32 {
	return int32(min(max(v, 0), 1<<31-1)) //nolint:gosec // clamped to the int32 range on the line itself
}

// visibleTitle is the title readers may see: an approved one, or a SCAM_WARNING story's (operators wrote it). An
// unreviewed title, written by whoever started the story, is never on the wire.
func visibleTitle(s *storyDoc) string {
	if s.TitleApproved || s.Status == storyScam {
		return s.Title
	}
	return ""
}

func summaryToWire(s *storyDoc) *sv.StorySummary {
	out := &sv.StorySummary{
		StoryId: s.ID, Title: visibleTitle(s), Status: storyStatusToWire(s.Status), StoryType: storyTypeToWire(s.Type),
		PublishedNodeCount: clampInt32(s.PublishedNodeCount), PendingNodeCount: clampInt32(pendingCount(s)), IsMisleading: s.IsMisleading || s.Status == storyScam,
	}
	if l := visibleLead(s); l != nil {
		out.LeadNote = &sv.LeadNote{NodeId: l.NodeID, Summary: l.Summary, SourceDomain: l.SourceDomain, Reason: l.Reason, AnswerPostId: l.AnswerPostID}
	}
	return out
}

func storyToWire(s *storyDoc) *sv.Story {
	return &sv.Story{Summary: summaryToWire(s), CreatedAt: timestamppb.New(s.CreatedAt), UpdatedAt: timestamppb.New(s.UpdatedAt)}
}

func voteToWire(v string) sv.StoryVote {
	switch v {
	case voteHelpful:
		return sv.StoryVote_STORY_VOTE_HELPFUL
	case voteUnhelpful:
		return sv.StoryVote_STORY_VOTE_UNHELPFUL
	case voteNoContext:
		return sv.StoryVote_STORY_VOTE_NO_CONTEXT_NEEDED
	}
	return sv.StoryVote_STORY_VOTE_UNSPECIFIED
}

// nodeToWire is a node for viewer uid, with the viewer's own vote (mine nil: none). It never names the author: only GetStory
// does, on a published note whose author asked for it (authorNames.sign).
func nodeToWire(n *nodeDoc, mine *voteDoc, uid string) *sv.StoryNode {
	helpful, unhelpful, noContext := n.Helpful, n.Unhelpful, n.NoContext
	if mine != nil && mine.Weight == 0 {
		// The shadow-mute stays invisible: the caller's own uncounted vote shows in the counts it is given.
		switch mine.Vote {
		case voteHelpful:
			helpful++
		case voteUnhelpful:
			unhelpful++
		case voteNoContext:
			noContext++
		}
	}
	out := &sv.StoryNode{
		NodeId: n.ID, Summary: n.Summary, SourceUrl: n.SourceURL, SourceDomain: DisplayDomain(RootDomain(n.SourceURL)),
		HelpfulCount: clampInt32(helpful), UnhelpfulCount: clampInt32(unhelpful), NoContextNeededCount: clampInt32(noContext),
		CreatedAt: timestamppb.New(n.CreatedAt), AuthoredByViewer: n.AuthorID == uid,
		Reason: reasonToWire(n.Reason), AnswerPostId: n.AnswerPostID,
	}
	if n.isAnswer() && n.AuthorID != uid {
		out.Summary = "" // the post says it, to whom may see it
	}
	if n.Phase == phaseAfter {
		out.Phase = sv.StoryPhase_STORY_PHASE_AFTER
	} else {
		out.Phase = sv.StoryPhase_STORY_PHASE_BEFORE
	}
	switch n.Status {
	case nodePublished:
		out.Status = sv.StoryNodeStatus_STORY_NODE_STATUS_PUBLISHED
	case nodeRejected:
		out.Status = sv.StoryNodeStatus_STORY_NODE_STATUS_REJECTED
	case nodeFlagged:
		out.Status = sv.StoryNodeStatus_STORY_NODE_STATUS_FLAGGED_FOR_REVIEW
	default:
		out.Status = sv.StoryNodeStatus_STORY_NODE_STATUS_PENDING
	}
	if mine != nil {
		out.ViewerVote = voteToWire(mine.Vote)
		out.ReportedByViewer = mine.Reported
	}
	return out
}
