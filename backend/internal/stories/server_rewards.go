package stories

import (
	"context"
	"errors"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	sv "github.com/dzeroth/dzeroth/backend/gen/dzeroth/stories/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ids"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// The pages of ListMyStoryNodes.
const (
	defaultMyNodes = 20
	maxMyNodes     = 50
)

// maxNamedAuthors bounds the authors one GetStory names (one Directory batch); the rest of a very long timeline reads as
// anonymous.
const maxNamedAuthors = 50

// People answers the public faces of accounts (identity and graph in apiserver).
type People interface {
	// Visible is the snapshots of those of uids that viewer may see: active accounts, with no block in either direction.
	// At most maxNamedAuthors uids.
	Visible(ctx context.Context, viewer string, uids []string) (map[string]*commonv1.AuthorSnapshot, error)
}

// WithPeople wires the names of authors who chose to show theirs.
func WithPeople(p People) Option { return func(s *Server) { s.people = p } }

// rewardsOn reports whether FEATURE_STORY_REWARDS is on for uid.
func (s *Server) rewardsOn(uid string) bool {
	return s.flags != nil && s.flags.Enabled(uid, RewardsFlagName)
}

// guardRewards is guard plus FEATURE_STORY_REWARDS (FEATURE_DISABLED, feature=story_rewards).
func (s *Server) guardRewards(ctx context.Context) (string, error) {
	uid, err := s.guard(ctx)
	if err != nil {
		return "", err
	}
	if !s.rewardsOn(uid) {
		return "", flags.DisabledError().WithMeta("feature", RewardsFlagName)
	}
	return uid, nil
}

// authorNames is who signs the published notes of one GetStory.
type authorNames struct {
	people map[string]*commonv1.AuthorSnapshot
	totals map[string]*contributorDoc
}

// sign puts the author on w when n is published and signed and the viewer may see the author.
func (a authorNames) sign(w *sv.StoryNode, n *nodeDoc) {
	if n.Status != nodePublished || !n.ShowAuthor {
		return
	}
	p, ok := a.people[n.AuthorID]
	if !ok {
		return
	}
	w.Author = p
	if c, ok := a.totals[n.AuthorID]; ok {
		w.AuthorTier = tierToWire(c.Named.Tier)
	}
}

// names reads who signs nodes for viewer. A name is an extra: a failed read leaves the notes anonymous and never fails the
// timeline.
func (s *Server) names(ctx context.Context, viewer string, nodes []*nodeDoc) authorNames {
	var out authorNames
	if s.people == nil {
		return out
	}
	var uids []string
	seen := map[string]bool{}
	for _, n := range nodes {
		if n.Status == nodePublished && n.ShowAuthor && n.AuthorID != "" && !seen[n.AuthorID] && len(uids) < maxNamedAuthors {
			seen[n.AuthorID] = true
			uids = append(uids, n.AuthorID)
		}
	}
	if len(uids) == 0 {
		return out
	}
	var err error
	if out.people, err = s.people.Visible(ctx, viewer, uids); err != nil {
		logger.SetRequestField(ctx, "story_author_names_failed", true)
		return authorNames{}
	}
	if s.rewardsOn(viewer) {
		if out.totals, err = s.repo.contributors(ctx, uids); err != nil {
			logger.SetRequestField(ctx, "story_author_tiers_failed", true)
		}
	}
	return out
}

// GetContributorStats implements StoryService.GetContributorStats.
func (s *Server) GetContributorStats(ctx context.Context, req *connect.Request[sv.GetContributorStatsRequest]) (*connect.Response[sv.GetContributorStatsResponse], error) {
	uid, err := s.guardRewards(ctx)
	if err != nil {
		return nil, err
	}
	target := req.Msg.GetUserId()
	own := target == "" || target == uid
	if own {
		target = uid
	} else {
		if !ids.ValidUID(target) {
			return nil, apierr.Validation("user_id", "user_id is not a user id")
		}
		// An account the caller may not see answers like one without notes.
		var seen map[string]*commonv1.AuthorSnapshot
		if s.people != nil {
			if seen, err = s.people.Visible(ctx, uid, []string{target}); err != nil {
				return nil, unavailable(logger.RedactErr(err, uid, target))
			}
		}
		if seen[target] == nil {
			return connect.NewResponse(&sv.GetContributorStatsResponse{Stats: &sv.ContributorStats{}}), nil
		}
	}
	got, err := s.repo.contributors(ctx, []string{target})
	if err != nil {
		return nil, logger.RedactErr(err, uid, target)
	}
	c := got[target]
	if c == nil {
		c = &contributorDoc{}
	}
	stats := statsToWire(c.Named)
	if own {
		stats = ownStatsToWire(c)
	}
	return connect.NewResponse(&sv.GetContributorStatsResponse{Stats: stats}), nil
}

func statsToWire(t tally) *sv.ContributorStats {
	out := &sv.ContributorStats{
		HelpfulCount: clampInt32(t.Helpful), RatedCount: clampInt32(t.Helpful + t.NotHelpful),
		ContextPoints: t.Points, PeopleHelped: t.PeopleHelped, Tier: tierToWire(t.Tier),
	}
	if t.Helpful+t.NotHelpful >= AccuracyShownAt {
		acc := clampInt32(t.accuracy())
		out.AccuracyPercent = &acc
	}
	return out
}

func ownStatsToWire(c *contributorDoc) *sv.ContributorStats {
	out := statsToWire(c.All)
	out.TierPaused, out.HasNotes = c.paused(), c.Added > 0
	if next := tierRank(c.All.Tier); next < len(tierRules) {
		out.NextTier = tierToWire(tierRules[next].tier)
		out.NextTierHelpfulCount = clampInt32(tierRules[next].helpful)
		out.NextTierAccuracyPercent = clampInt32(tierRules[next].acc100)
	}
	return out
}

// ListMyStoryNodes implements StoryService.ListMyStoryNodes. The page token is the last note's id, read back as the
// caller's own.
func (s *Server) ListMyStoryNodes(ctx context.Context, req *connect.Request[sv.ListMyStoryNodesRequest]) (*connect.Response[sv.ListMyStoryNodesResponse], error) {
	uid, err := s.guardRewards(ctx)
	if err != nil {
		return nil, err
	}
	size := int(req.Msg.GetPageSize())
	if size <= 0 {
		size = defaultMyNodes
	}
	size = min(size, maxMyNodes)
	after := req.Msg.GetPageToken()
	if after != "" && !ids.ValidPostID(after) {
		return nil, apierr.Validation("page_token", "page_token is not valid")
	}
	nodes, err := s.repo.myNodes(ctx, uid, after, size+1)
	if errors.Is(err, ErrNodeNotFound) {
		return nil, apierr.Validation("page_token", "page_token is not valid")
	}
	if err != nil {
		return nil, logger.RedactErr(err, uid)
	}
	out := &sv.ListMyStoryNodesResponse{}
	if len(nodes) > size {
		nodes = nodes[:size]
		out.NextPageToken = nodes[size-1].ID
	}
	for _, n := range nodes {
		out.Nodes = append(out.Nodes, &sv.MyStoryNode{
			Node: nodeToWire(n, nil, uid), PostId: n.PostID, ContextPoints: clampInt32(n.RewardPoints), ShowsAuthor: n.ShowAuthor,
		})
	}
	return connect.NewResponse(out), nil
}

func tierToWire(t string) sv.ContributorTier {
	switch t {
	case tierContributor:
		return sv.ContributorTier_CONTRIBUTOR_TIER_CONTRIBUTOR
	case tierContextBuilder:
		return sv.ContributorTier_CONTRIBUTOR_TIER_CONTEXT_BUILDER
	case tierTrusted:
		return sv.ContributorTier_CONTRIBUTOR_TIER_TRUSTED_CONTRIBUTOR
	}
	return sv.ContributorTier_CONTRIBUTOR_TIER_UNSPECIFIED
}

// wireReasons maps the quick reasons both ways.
var wireReasons = map[sv.StoryReason]string{
	sv.StoryReason_STORY_REASON_UNSPECIFIED:     "",
	sv.StoryReason_STORY_REASON_MISSING_CONTEXT: whyMissingContext,
	sv.StoryReason_STORY_REASON_OLD_CLIP:        whyOldClip,
	sv.StoryReason_STORY_REASON_MISLEADING:      whyMisleading,
	sv.StoryReason_STORY_REASON_EDITED_OR_AI:    whyEditedOrAI,
	sv.StoryReason_STORY_REASON_SCAM_OR_FAKE:    whyScamOrFake,
	sv.StoryReason_STORY_REASON_LATER_UPDATE:    whyLaterUpdate,
}

func reasonFromWire(r sv.StoryReason) (string, error) {
	why, ok := wireReasons[r]
	if !ok {
		return "", apierr.Validation("reason", "reason is not one of the offered reasons")
	}
	return why, nil
}

func reasonToWire(why string) sv.StoryReason {
	for r, w := range wireReasons {
		if w == why {
			return r
		}
	}
	return sv.StoryReason_STORY_REASON_UNSPECIFIED
}
