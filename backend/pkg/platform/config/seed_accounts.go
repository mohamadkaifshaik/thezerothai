package config

import (
	"fmt"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/ids"
)

// MaxSeedAccountUIDs is the most uids SEED_ACCOUNT_UIDS may list.
const MaxSeedAccountUIDs = 50

// SeedAccountsConfig is SEED_ACCOUNT_UIDS: the founder's starter accounts (provisioned by cmd/seedstudio). They are
// normal accounts to everyone who sees them, and they may be the curated "who to follow" fallback (SUGGESTED_USER_IDS),
// but their activity is not organic, so it never counts toward what measures real activity:
//   - rankings: their engagement earns no creator points, and they are on no leaderboard;
//   - trends: their posts add nothing to a tag's count;
//   - creator insights: their likes, reposts, replies, quotes and follows are not staged on anyone's daily stats, on
//     cold posts (identity.DailyStatsRepo drops them) and hot ones (posts marks them on the counter shard and the fold
//     leaves them out).
//
// Not covered: the visible counts (a seed account's like still adds to likeCount) and what ranks by them, and the
// follow graph behind the friends-of-friends suggestions.
//
// Changing the list is not retroactive. An account added after it engaged keeps its earlier points, trend counts and
// stats, and its later undos are dropped too (an unlike leaves the +1 in place). An account removed from the list has its
// later undos counted against engagements that never were, so its stats can read below zero for a day (readers clamp).
//
// Comma-separated uids, at most MaxSeedAccountUIDs, each a valid uid, de-duplicated in order. Empty (the default) means
// no seed accounts. A Terraform variable, not a secret.
type SeedAccountsConfig struct {
	UIDs []string
}

// Set returns the uids as a set (empty, never nil, when there are none). The caller must not modify it.
func (c SeedAccountsConfig) Set() map[string]struct{} {
	out := make(map[string]struct{}, len(c.UIDs))
	for _, uid := range c.UIDs {
		out[uid] = struct{}{}
	}
	return out
}

// loadSeedAccounts reads and validates SEED_ACCOUNT_UIDS. An invalid uid or too many fail startup.
func loadSeedAccounts() (SeedAccountsConfig, error) {
	var c SeedAccountsConfig
	seen := map[string]struct{}{}
	for _, uid := range splitCSV(getenv("SEED_ACCOUNT_UIDS", "")) {
		if !ids.ValidUID(uid) {
			return SeedAccountsConfig{}, fmt.Errorf("config: SEED_ACCOUNT_UIDS has an invalid uid (want 1-128 characters of [A-Za-z0-9-])")
		}
		if _, dup := seen[uid]; dup {
			continue
		}
		seen[uid] = struct{}{}
		c.UIDs = append(c.UIDs, uid)
	}
	if len(c.UIDs) > MaxSeedAccountUIDs {
		return SeedAccountsConfig{}, fmt.Errorf("config: SEED_ACCOUNT_UIDS lists %d uids, at most %d", len(c.UIDs), MaxSeedAccountUIDs)
	}
	return c, nil
}
