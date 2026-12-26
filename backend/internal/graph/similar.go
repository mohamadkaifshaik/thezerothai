// similar.go is ListSimilarUsers: beside a profile, the people its followers also follow.
package graph

import (
	"cmp"
	"context"
	"fmt"
	"slices"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ids"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

const (
	// similarFollowers is how many of the newest followers are looked at, similarEdges how many of their newest follows:
	// together the read bound of one person on a cold cache.
	similarFollowers = 30
	similarEdges     = 50
	// similarKept is how many candidates are kept per person, enough for a viewer who follows most of them.
	similarKept = 20
	// similarCapacity bounds the instance cache: 20 ids a person, 2,000 people are about 2 MiB.
	similarCapacity = 2_000
)

// ListSimilarUsers implements Service (the proto doc comment is the contract). The candidates of a person are the same for
// every viewer and are kept for SUGGESTIONS_CACHE_TTL; who may be shown to this one is decided on every call.
func (s *service) ListSimilarUsers(ctx context.Context, callerUID, targetUID string, maxResults int32) (_ []ListItem, err error) {
	defer begin(ctx, "similar_users")(&err)
	if err := s.checkFlag(callerUID); err != nil {
		return nil, err
	}
	if !s.flags.Enabled(callerUID, FollowSuggestionsFlagName) {
		logger.SetRequestField(ctx, "feature", FollowSuggestionsFlagName)
		return nil, flags.DisabledError().WithMeta("feature", FollowSuggestionsFlagName)
	}
	if targetUserIDIssue(targetUID) {
		return nil, apierr.Validation("user_id", ids.UIDMessage)
	}
	if callerUID != targetUID {
		blockedBy, err := s.IsBlockedBy(ctx, callerUID, targetUID)
		if err != nil {
			return nil, s.internalErr("similar users", err, callerUID, targetUID)
		}
		if blockedBy {
			return nil, identity.ProfileNotFoundError()
		}
	}
	profiles, err := s.directory.GetProfiles(ctx, []string{targetUID})
	if err != nil {
		return nil, s.internalErr("similar users", err, callerUID, targetUID)
	}
	if _, ok := profiles[targetUID]; !ok {
		return nil, identity.ProfileNotFoundError()
	}
	snap, err := s.Snapshot(ctx, callerUID)
	if err != nil {
		return nil, s.internalErr("similar users", err, callerUID)
	}
	// Who follows a protected account is not for a stranger, not even as a hint; an overflowed blockedBy cannot rule out
	// a candidate who blocked the caller.
	if snap.BlockedByOverflow || snap.isBlocked(targetUID) || s.refuseProtectedList(ctx, callerUID, targetUID, snap) != nil {
		return nil, nil
	}
	similar, hit := s.similar.Get(targetUID)
	logger.SetRequestField(ctx, "similar_cache_hit", hit)
	if !hit {
		if similar, err = s.similarTo(ctx, targetUID); err != nil {
			return nil, s.internalErr("similar users", err, callerUID, targetUID)
		}
		s.similar.Set(targetUID, similar)
	}
	candidates := s.usableCandidates(callerUID, snap, similar)
	if len(candidates) == 0 {
		return nil, nil
	}
	if profiles, err = s.directory.GetProfiles(ctx, candidates); err != nil {
		return nil, s.internalErr("similar users hydrate", err, append([]string{callerUID}, candidates...)...)
	}
	want := clampMaxResults(maxResults, s.suggestions.MaxResults)
	items := make([]ListItem, 0, want)
	for _, uid := range candidates {
		if p, ok := profiles[uid]; ok && len(items) < want {
			items = append(items, ListItem{User: p, Relationship: relationshipFor(snap, uid)})
		}
	}
	return items, nil
}

// similarTo is who the newest followers of targetUID also follow, by how many of them do, then the newest follow first.
func (s *service) similarTo(ctx context.Context, targetUID string) ([]string, error) {
	in, err := s.repo.ListEdges(ctx, EdgeQuery{UID: targetUID, Followers: true, Limit: similarFollowers})
	if err != nil || len(in) == 0 {
		return nil, err
	}
	// Whom a protected account follows is for its followers only, and this answer is shared by every caller.
	var protected identity.ProtectedSet
	if s.protected != nil {
		if protected, err = s.protected.Current(ctx); err != nil {
			return nil, fmt.Errorf("graph: similar users: protected set: %w", err)
		}
	}
	followers := make([]string, 0, len(in))
	for _, e := range in {
		if protected == nil || !protected.Has(e.FollowerID) {
			followers = append(followers, e.FollowerID)
		}
	}
	if len(followers) == 0 {
		return nil, nil
	}
	out, err := s.repo.ListEdgesByFollowers(ctx, followers, similarEdges)
	if err != nil {
		return nil, err
	}
	counts := map[string]int{}
	var order []string
	for _, e := range out {
		if e.FolloweeID == targetUID {
			continue
		}
		if counts[e.FolloweeID] == 0 {
			order = append(order, e.FolloweeID)
		}
		counts[e.FolloweeID]++
	}
	slices.SortStableFunc(order, func(a, b string) int { return cmp.Compare(counts[b], counts[a]) })
	return capLen(order, similarKept), nil
}
