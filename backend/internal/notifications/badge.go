package notifications

import (
	"context"
	"fmt"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/graph"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// unreadVisible is the badge count: the unseen rows whose displayed actor the caller may see, by the same rule as
// List (visible): hidden when the displayed actor is blocked or muted by the caller or blocks the caller, including
// the F-04 overflow lookup. Folded actors only change a row's actor count, never whether it shows, so they are not read.
//
// It does NOT apply List's account-status rule (activeActors): a row whose displayed actor is SUSPENDED or DELETING
// still counts here until the purge sweeps it, so the badge can exceed the rows List shows by those rows. Applying the
// rule would cost a Directory lookup of up to UnreadBadgeCap actors on every GetMe miss and retire the count() path.
//
// Reads, per call (GetMe caches the answer 30 s per uid):
//   - the caller's graph snapshot (graph's 60 s cache; one graph/{uid} read on a miss), shared with every other read path;
//   - a caller whose snapshot hides nobody (no blocked, muted or blockedBy entry, no overflow): one count() aggregation,
//     Limit UnreadBadgeCap, billed as one read, the same query identity ran before;
//   - otherwise: one query for the newest UnreadBadgeWindow unseen rows projected to actor.userId, billed one read per
//     row returned (at most UnreadBadgeWindow; one when none), filtered in memory against the snapshot. Only when that
//     window comes back full: one more count() aggregation, Limit UnreadBadgeCap (one read), and the rows past the
//     window are added unfiltered (P1-7: at most UnreadBadgeWindow+1 row reads instead of UnreadBadgeCap);
//   - and only when blockedBy overflowed: one graph.BlockLookup call for the distinct displayed actors in the window not
//     already hidden (at most UnreadBadgeWindow <= graph.MaxBlockLookup), answered from the graph cache or batched
//     GetAlls of up to 25 docs.
//
// It never reads in a loop and never falls back to the raw count on a failure: any failed read is an error (identity
// turns it into a WARN and a badge of 0, so GetMe still answers). A row that does not decode is skipped, not counted
// (see FirestoreRepo.UnreadActors).
//
// Accuracy: with at most UnreadBadgeWindow unseen rows the count is exact. Past the window, a hidden row older than the
// newest UnreadBadgeWindow unseen rows is counted: the badge can then over-count by such rows, by design, and only
// once it already reads above UnreadBadgeWindow. List itself never shows those rows, and the count carries no actor.
func (b *UnreadBadge) unreadVisible(ctx context.Context, uid string, since time.Time) (int64, error) {
	snap, err := b.social.Snapshot(ctx, uid)
	if err != nil {
		return 0, logger.RedactErr(fmt.Errorf("notifications: unread badge: caller graph: %w", err), uid)
	}
	if !snapHidesAnyone(snap) {
		n, err := b.store.CountUnread(ctx, uid, since, UnreadBadgeCap)
		if err != nil {
			return 0, logger.RedactErr(fmt.Errorf("notifications: unread badge: %w", err), uid)
		}
		return n, nil
	}
	actors, err := b.store.UnreadActors(ctx, uid, since, UnreadBadgeWindow)
	if err != nil {
		return 0, logger.RedactErr(fmt.Errorf("notifications: unread badge: %w", err), uid)
	}
	var ov *overflowBlocks
	if snap.BlockedByOverflow && len(actors) > 0 {
		rows := make([]Notification, len(actors))
		for i, id := range actors {
			rows[i] = Notification{Actor: Actor{UserID: id}}
		}
		if ov, err = lookupOverflowBlockers(ctx, b.blocks, uid, rows, snap); err != nil {
			return 0, err
		}
	}
	hidden := hiddenRule(snap, ov)
	var n int64
	for _, id := range actors {
		if !hidden(id) {
			n++
		}
	}
	if len(actors) < UnreadBadgeWindow {
		return n, nil
	}
	total, err := b.store.CountUnread(ctx, uid, since, UnreadBadgeCap)
	if err != nil {
		return 0, logger.RedactErr(fmt.Errorf("notifications: unread badge: %w", err), uid)
	}
	return min(n+max(total-int64(len(actors)), 0), UnreadBadgeCap), nil
}

// snapHidesAnyone reports whether the snapshot can hide any row: otherwise every unseen row is visible and the badge
// is the plain count.
func snapHidesAnyone(snap graph.Snapshot) bool {
	return snap.BlockedByOverflow || len(snap.Blocked) > 0 || len(snap.Muted) > 0 || len(snap.BlockedBy) > 0
}
