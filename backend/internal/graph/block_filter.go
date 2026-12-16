package graph

import (
	"context"
	"slices"
)

// BlockFilter answers, for a read path in another module, which of several users must be hidden from a viewer because
// of a block in either direction: the viewer blocks them, or they block the viewer. It is the one call a module needs
// to apply the block contract ("a user who blocked you, or whom you blocked, does not appear") to rows it did not read
// through the graph itself (Rankings is the first such caller).
type BlockFilter interface {
	// HiddenByBlock returns the candidates hidden from viewerUID by a block either way. The viewer and empty ids are
	// never hidden. Reads: the viewer's snapshot (cached 60 s); only when the viewer's blockedBy overflowed, the
	// candidates' own graph docs, cache first and the misses in batched reads (BlockersAmong), in chunks of
	// MaxBlockLookup. An error means the answer is unknown: the caller must fail closed.
	HiddenByBlock(ctx context.Context, viewerUID string, candidateUIDs []string) (map[string]bool, error)
}

var _ BlockFilter = (*service)(nil)

// HiddenByBlock implements BlockFilter.
func (s *service) HiddenByBlock(ctx context.Context, viewerUID string, candidateUIDs []string) (map[string]bool, error) {
	out := map[string]bool{}
	distinct := make([]string, 0, len(candidateUIDs))
	seen := make(map[string]bool, len(candidateUIDs))
	for _, uid := range candidateUIDs {
		if uid == "" || uid == viewerUID || seen[uid] {
			continue
		}
		seen[uid] = true
		distinct = append(distinct, uid)
	}
	if len(distinct) == 0 {
		return out, nil
	}
	viewer, err := s.Snapshot(ctx, viewerUID)
	if err != nil {
		return nil, err
	}
	var unknown []string
	for _, uid := range distinct {
		switch {
		case viewer.isBlocked(uid), viewer.isBlockedBy(uid):
			out[uid] = true
		case viewer.BlockedByOverflow:
			unknown = append(unknown, uid)
		}
	}
	for chunk := range slices.Chunk(unknown, MaxBlockLookup) {
		blockers, err := s.BlockersAmong(ctx, viewerUID, chunk)
		if err != nil {
			return nil, err
		}
		for uid, blocked := range blockers {
			if blocked {
				out[uid] = true
			}
		}
	}
	return out, nil
}
