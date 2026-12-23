// repo_impressions.go is the Firestore side of RecordImpressions (F1 post views): users/{uid}/impressions/{day}
// {day, posts, createdAt, expireAt}, ONE document per viewer and IST day that lists the ids of the posts whose view was
// counted that day. It is the dedupe record of a view and holds no one else's uid. A call reads and writes it once however
// many posts it reports; one document per post (the layout until 2026-12-23, {postId}_{day}) cost a read, a write and a TTL
// delete for each. expireAt = createdAt + 48 h is the Firestore TTL field (the TTL policy is an owner step); the account
// erasure deletes the subcollection outright (purge_impressions.go), documents of the old layout included, because TTL alone
// is not erasure. The old documents are not consulted: on the day this ships, a post a viewer had already seen that day can
// count once more. The shard increment and the rollup marker are posts' writes, staged through posts.ViewWriter in the same
// transaction.
//
//	Q-I1 users/{uid}/impressions LIMIT 500   -> no index (a plain collection read; erasure)
//
// No field of an impression doc is ever queried: day, posts, createdAt and expireAt can be exempt from indexing. posts must
// be: an indexed array writes an index entry per element.
package engagement

import (
	"context"
	"fmt"
	"strings"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/quota"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

const (
	// ImpressionsSubcollection is users/{uid}/impressions (lifecycle tables).
	ImpressionsSubcollection = "impressions"
	// ImpressionTTL is expireAt - createdAt: two days, so a day's document lives past the end of its IST day.
	ImpressionTTL = 48 * time.Hour
	// maxImpressionsPerDay bounds posts, the ids one viewer's day keeps (about 100 KB): past it their views stop counting
	// until the next IST day. IMPRESSIONS_RECORDED_PER_DAY bounds the calls long before a person gets there.
	maxImpressionsPerDay = 5000
	// impressionRuns is how many times a contended transaction is run again after the SDK's own attempts.
	impressionRuns = 2
)

var _ ImpressionRepo = (*FirestoreRepo)(nil)

// ImpressionDay is the IST day key (yyyymmdd) of t: the dedupe period of one viewer's views of one post. The day
// rolls over at IST midnight (18:30 UTC), the same boundary as the daily quotas.
func ImpressionDay(t time.Time) string {
	return strings.ReplaceAll(quota.TodayAt(t), "-", "")
}

// impressionDoc is users/{uid}/impressions/{day}.
type impressionDoc struct {
	Day       string    `firestore:"day"`
	Posts     []string  `firestore:"posts"`
	CreatedAt time.Time `firestore:"createdAt"`
	// ExpireAt is the TTL field: CreatedAt + ImpressionTTL.
	ExpireAt time.Time `firestore:"expireAt"`
}

func newImpressionDoc(day string, postIDs []string, now time.Time) impressionDoc {
	now = now.UTC()
	return impressionDoc{Day: day, Posts: postIDs, CreatedAt: now, ExpireAt: now.Add(ImpressionTTL)}
}

func (r *FirestoreRepo) impressionRef(uid, day string) *firestore.DocumentRef {
	return r.client.Collection(usersCollection).Doc(uid).Collection(ImpressionsSubcollection).Doc(day)
}

// RecordImpressions implements ImpressionRepo.
func (r *FirestoreRepo) RecordImpressions(ctx context.Context, uid string, postIDs []string, now time.Time) (int, error) {
	if r.w.Views == nil {
		return 0, fmt.Errorf("engagement: repo has no posts view writer configured")
	}
	if len(postIDs) == 0 {
		return 0, nil
	}
	day := ImpressionDay(now)
	ref := r.impressionRef(uid, day)
	counted, committed := 0, func() {}
	attempts, err := store.RunTransactionRetry(ctx, r.client, store.TxnRetry{MaxRuns: impressionRuns, Backoff: 50 * time.Millisecond},
		func(_ context.Context, tx *firestore.Transaction) error {
			counted, committed = 0, func() {} // a re-run starts over
			var seen impressionDoc
			snap, err := tx.Get(ref)
			switch {
			case status.Code(err) == codes.NotFound:
			case err != nil:
				return fmt.Errorf("read: %w", err)
			default:
				if err := snap.DataTo(&seen); err != nil {
					return fmt.Errorf("decode: %w", err)
				}
			}
			fresh := unseen(seen.Posts, postIDs)
			if len(fresh) == 0 {
				return nil
			}
			b := store.NewFirestoreTxBatch(tx)
			if snap == nil || !snap.Exists() {
				b.Create(ref, newImpressionDoc(day, fresh, now))
			} else {
				add := make([]any, len(fresh))
				for i, id := range fresh {
					add[i] = id
				}
				b.Update(ref, []firestore.Update{{Path: "posts", Value: firestore.ArrayUnion(add...)}})
			}
			counted, committed = len(fresh), r.w.Views.StageViews(b, fresh, now)
			return b.Err()
		})
	store.NoteTxnAttempts(ctx, "engagement_txn_contention", attempts)
	if err != nil {
		return 0, fmt.Errorf("engagement: record impressions: %w", err)
	}
	committed()
	return counted, nil
}

// unseen is the ids of postIDs that are not in seen, each once, in order, as many as the day still has room for.
func unseen(seen, postIDs []string) []string {
	have := make(map[string]struct{}, len(seen)+len(postIDs))
	for _, id := range seen {
		have[id] = struct{}{}
	}
	room := max(maxImpressionsPerDay-len(seen), 0)
	out := make([]string, 0, len(postIDs))
	for _, id := range postIDs {
		if _, dup := have[id]; dup || len(out) == room {
			continue
		}
		have[id] = struct{}{}
		out = append(out, id)
	}
	return out
}
