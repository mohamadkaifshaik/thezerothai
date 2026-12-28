package stories

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"math/rand/v2"
	"slices"
	"strconv"
	"time"

	"cloud.google.com/go/firestore"
	"connectrpc.com/connect"

	sv "github.com/dzeroth/dzeroth/backend/gen/dzeroth/stories/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/cache"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ids"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/outbox"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// People helped. An open of a published timeline is one increment of storyReadCounts/{window}_{storyId}_{shard}; the cron
// tick (ReadRollup) moves the counts of closed windows onto the totals of the accounts whose notes the timeline shows, and
// tells an author when a milestone is reached. A count and the totals it moves to change in one transaction that also
// deletes the count, so a repeated or overlapping run credits nothing twice.
//
// Nothing about who read what is stored: repeats are dropped by an in-memory memo, so a person who comes back through
// another instance, or after a day, counts again. The number is "about how many people", never an exact audience.
const (
	readCountsCollection = "storyReadCounts"
	// readWindow is how long one count document collects; a window is folded once a full one has passed since it closed, so
	// a late commit is not stranded.
	readWindow = 5 * time.Minute
	// readShards spreads a very hot story's opens over several documents (about one write a second each).
	readShards = 5
	// readerMemo is how many (account, story) pairs an instance remembers, and for how long.
	readerMemo    = 50_000
	readerMemoTTL = 24 * time.Hour

	readRollupPage  = 200
	readRollupPages = 10
)

// readCountDoc is storyReadCounts/{window}_{storyId}_{shard}.
type readCountDoc struct {
	StoryID string `firestore:"storyId"`
	Window  int64  `firestore:"window"`
	Count   int64  `firestore:"count"`
}

func newReaders() *cache.LRU[string, struct{}] {
	return cache.New[string, struct{}](readerMemo, readerMemoTTL)
}

func readWindowOf(t time.Time) int64 { return t.Unix() / int64(readWindow/time.Second) }

func (r *firestoreRepo) addRead(ctx context.Context, storyID string, now time.Time) error {
	w := readWindowOf(now)
	shard := rand.IntN(readShards) //nolint:gosec // G404: spreads writes over documents, nothing secret
	id := strconv.FormatInt(w, 10) + "_" + storyID + "_" + strconv.Itoa(shard)
	_, err := r.client.Collection(readCountsCollection).Doc(id).Set(ctx,
		map[string]any{"storyId": storyID, "window": w, "count": firestore.Increment(1)}, firestore.MergeAll)
	if err != nil {
		return fmt.Errorf("stories: count read: %w", err)
	}
	return nil
}

// RecordStoryRead implements StoryService.RecordStoryRead.
func (s *Server) RecordStoryRead(ctx context.Context, req *connect.Request[sv.RecordStoryReadRequest]) (*connect.Response[sv.RecordStoryReadResponse], error) {
	uid, err := s.guardRewards(ctx)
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
	done := connect.NewResponse(&sv.RecordStoryReadResponse{})
	memo := uid + "|" + id
	if s.readers != nil {
		if _, seen := s.readers.Get(memo); seen {
			return done, nil
		}
	}
	st, err := s.repo.story(ctx, id)
	if errors.Is(err, ErrStoryNotFound) {
		return nil, errStoryNotFound()
	}
	if err != nil {
		return nil, err
	}
	if st.PublishedNodeCount <= 0 {
		return done, nil // nothing was read; not remembered, the notes may be published later
	}
	own, err := s.repo.wroteIn(ctx, uid, id)
	if err != nil {
		return nil, logger.RedactErr(err, uid)
	}
	if !own {
		if err = s.repo.addRead(ctx, id, s.now().UTC()); err != nil {
			return nil, err
		}
	}
	if s.readers != nil {
		s.readers.Set(memo, struct{}{})
	}
	return done, nil
}

// MilestoneOutboxKind is the outbox kind of a milestone whose notification is not handed off yet.
const MilestoneOutboxKind = "story_milestone"

// MilestoneWork is its payload.
type MilestoneWork struct {
	UserID    string `json:"userId"`
	Milestone int64  `json:"milestone"`
	AtMillis  int64  `json:"atMillis"`
}

func (w MilestoneWork) validate() error {
	if !ids.ValidUID(w.UserID) || !slices.Contains(ImpactMilestones, w.Milestone) {
		return errors.New("stories: milestone work: invalid account or milestone")
	}
	return nil
}

func (w MilestoneWork) entry() (outbox.Entry, error) {
	if err := w.validate(); err != nil {
		return outbox.Entry{}, err
	}
	data, err := json.Marshal(w)
	if err != nil {
		return outbox.Entry{}, fmt.Errorf("stories: encode milestone work: %w", err)
	}
	e := outbox.Entry{Kind: MilestoneOutboxKind, Key: w.UserID + "_" + strconv.FormatInt(w.Milestone, 10), UID: w.UserID, Payload: data}
	return e, e.Validate()
}

// DecodeMilestoneWork parses an outbox payload.
func DecodeMilestoneWork(data []byte) (MilestoneWork, error) {
	var w MilestoneWork
	if err := json.Unmarshal(data, &w); err != nil {
		return w, fmt.Errorf("stories: decode milestone work: %w", err)
	}
	return w, w.validate()
}

// MilestoneOutbox makes the notification durable (*outbox.Outbox).
type MilestoneOutbox interface {
	Stage(b store.Batch, e outbox.Entry) error
	Done(ctx context.Context, e outbox.Entry) error
}

// ReadRollup folds the counted opens into the authors' totals.
type ReadRollup struct {
	Client *firestore.Client
	Outbox MilestoneOutbox
	// Tell hands one milestone to notifications. Its error leaves the outbox item for the sweep.
	Tell func(ctx context.Context, w MilestoneWork) error
	// Enabled reports FEATURE_STORY_REWARDS for an account: one it is off for is credited but told nothing (its milestone is
	// told once the flag is on). Off reports it globally off: the run does nothing.
	Enabled  func(uid string) bool
	Off      func() bool
	ReadOnly bool
	Now      func() time.Time
}

// ReadRollupResult is what one run did (counts only).
type ReadRollupResult struct {
	Stories, Opens, Credited, Milestones int
	// More is true when counts were left for the next run.
	More bool
}

// Run folds every closed window, at most readRollupPages pages of it. A story that fails is left for the next run and does
// not hold up the others of its page; the run then stops there with the errors.
func (r ReadRollup) Run(ctx context.Context) (ReadRollupResult, error) {
	var res ReadRollupResult
	if r.ReadOnly || (r.Off != nil && r.Off()) {
		return res, nil
	}
	now := time.Now
	if r.Now != nil {
		now = r.Now
	}
	before := readWindowOf(now()) - 1
	for range readRollupPages {
		docs, err := r.Client.Collection(readCountsCollection).Where("window", "<", before).OrderBy("window", firestore.Asc).
			Limit(readRollupPage).Documents(ctx).GetAll()
		if err != nil {
			return res, fmt.Errorf("stories: read rollup: list counts: %w", err)
		}
		byStory := map[string][]*firestore.DocumentRef{}
		var order []string
		var errs []error
		for _, d := range docs {
			var c readCountDoc
			if err = d.DataTo(&c); err != nil {
				errs = append(errs, fmt.Errorf("stories: read rollup: decode count: %w", err))
				continue
			}
			if _, ok := byStory[c.StoryID]; !ok {
				order = append(order, c.StoryID)
			}
			byStory[c.StoryID] = append(byStory[c.StoryID], d.Ref)
		}
		for _, id := range order {
			if err = r.fold(ctx, id, byStory[id], now().UTC(), &res); err != nil {
				errs = append(errs, err)
			}
		}
		if len(errs) > 0 {
			return res, errors.Join(errs...)
		}
		if len(docs) < readRollupPage {
			return res, nil
		}
	}
	res.More = true
	return res, nil
}

// fold credits one story's counts to the authors of the notes on its timeline now.
func (r ReadRollup) fold(ctx context.Context, storyID string, counts []*firestore.DocumentRef, now time.Time, res *ReadRollupResult) error {
	repo := &firestoreRepo{client: r.Client}
	docs, err := r.Client.Collection(nodesCollection).Where("storyId", "==", storyID).Where("status", "==", nodePublished).
		Limit(MaxNodesEver).Documents(ctx).GetAll()
	if err != nil {
		return fmt.Errorf("stories: read rollup: list notes: %w", err)
	}
	named := map[string]bool{}
	var authors []string
	for _, d := range docs {
		n, err := decodeNode(d)
		if err != nil {
			return err
		}
		if n.AuthorID == "" {
			continue
		}
		if _, ok := named[n.AuthorID]; !ok {
			authors = append(authors, n.AuthorID)
		}
		named[n.AuthorID] = named[n.AuthorID] || n.ShowAuthor
	}
	var opens int64
	var credited int
	var told []MilestoneWork
	var entries []outbox.Entry
	err = r.Client.RunTransaction(ctx, func(_ context.Context, tx *firestore.Transaction) error {
		opens, credited, told, entries = 0, 0, nil, nil
		snaps, err := tx.GetAll(counts)
		if err != nil {
			return err
		}
		for _, s := range snaps {
			if !s.Exists() {
				continue // another run folded it
			}
			var c readCountDoc
			if err = s.DataTo(&c); err != nil {
				return err
			}
			opens += c.Count
		}
		if opens == 0 {
			return nil
		}
		refs := make([]*firestore.DocumentRef, len(authors))
		for i, uid := range authors {
			refs[i] = repo.contributorRef(uid)
		}
		var totals []*firestore.DocumentSnapshot
		if len(refs) > 0 {
			if totals, err = tx.GetAll(refs); err != nil {
				return err
			}
		}
		b := store.NewFirestoreTxBatch(tx)
		for i, s := range totals {
			if !s.Exists() {
				continue // erased, or never settled: there is no one to credit
			}
			c := &contributorDoc{}
			if err = s.DataTo(c); err != nil {
				return err
			}
			uid := authors[i]
			last := c.LastMilestone
			milestone := c.credit(opens, named[uid])
			if milestone > 0 && r.Enabled != nil && !r.Enabled(uid) {
				c.LastMilestone, milestone = last, 0
			}
			c.UpdatedAt = now
			b.Set(s.Ref, c)
			credited++
			if milestone == 0 {
				continue
			}
			w := MilestoneWork{UserID: uid, Milestone: milestone, AtMillis: now.UnixMilli()}
			e, err := w.entry()
			if err != nil {
				return err
			}
			if r.Outbox != nil {
				if err = r.Outbox.Stage(b, e); err != nil {
					return err
				}
			}
			told, entries = append(told, w), append(entries, e)
		}
		for _, ref := range counts {
			b.Delete(ref)
		}
		return b.Err()
	})
	if err != nil {
		return fmt.Errorf("stories: read rollup: fold: %w", logger.RedactErr(err, authors...))
	}
	res.Stories++
	res.Opens += int(opens)
	res.Credited += credited
	res.Milestones += len(told)
	for i, w := range told {
		if r.Tell == nil || r.Tell(ctx, w) != nil {
			continue // the outbox sweep tells it
		}
		if r.Outbox != nil {
			_ = r.Outbox.Done(ctx, entries[i]) // best effort: the notification row id is deterministic
		}
	}
	return nil
}
