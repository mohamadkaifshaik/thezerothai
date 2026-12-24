package communities

import (
	"context"
	"errors"
	"fmt"
)

// commonCommunities is how many of the caller's newest communities CommunitiesWith looks into.
const commonCommunities = 5

// CommunitiesWith returns, for each of peers, the newest of viewer's communities they are in too: the communities half of
// graph's ListCommonGround, reached through a consumer-side seam wired in apiserver, which has already left out anyone
// blocked either way. Every community's member list is public to read. Reads: viewer's memberships and the communities
// (cached 60 s), and one member query per ACTIVE community and 30 peers, billed as its matches (minimum 1); it stops once
// everyone has one.
func (s *service) CommunitiesWith(ctx context.Context, viewer string, peers []string) (map[string]Community, error) {
	ms, err := s.membershipsCached(ctx, viewer)
	if err != nil {
		return nil, fmt.Errorf("communities: common memberships: %w", err)
	}
	out := map[string]Community{}
	left := peers
	for i := len(ms.Joined) - 1; i >= max(0, len(ms.Joined)-commonCommunities) && len(left) > 0; i-- {
		c, err := s.loadCommunity(ctx, ms.Joined[i])
		if errors.Is(err, ErrNotFound) {
			continue
		}
		if err != nil {
			return nil, fmt.Errorf("communities: common community: %w", err)
		}
		if c.Status != StatusActive {
			continue
		}
		joined, err := s.d.Repo.JoinedAmong(ctx, c.ID, left)
		if err != nil {
			return nil, err
		}
		var next []string
		for _, uid := range left {
			if joined[uid] {
				out[uid] = c
			} else {
				next = append(next, uid)
			}
		}
		left = next
	}
	return out, nil
}
