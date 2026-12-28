package stories

import (
	"context"
	"errors"
	"fmt"
	"slices"
	"strings"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// maxMatchKeys is Firestore's limit on the values of one array-contains-any filter.
const maxMatchKeys = 30

// MaxFlaggedLinks bounds the links one scam story flags (each link is a few keys; the doc stays small).
const MaxFlaggedLinks = 50

// NewScamLinks builds the posts.ScamLinks seam over Firestore: at most one query per new post that carries links.
func NewScamLinks(client *firestore.Client) posts.ScamLinks { return scamLinks{client: client} }

type scamLinks struct{ client *firestore.Client }

// MatchScam answers the oldest SCAM_WARNING story that flags any of keys ("" for none). Each query is one
// array-contains-any on flaggedUrls (the automatic single-field index; no composite index) over at most maxMatchKeys
// keys, so a post with more keys is asked in chunks (no key is ever dropped); the status is checked here.
func (l scamLinks) MatchScam(ctx context.Context, keys []string) (string, error) {
	var docs []*firestore.DocumentSnapshot
	for chunk := range slices.Chunk(keys, maxMatchKeys) {
		got, err := l.client.Collection(storiesCollection).Where("flaggedUrls", "array-contains-any", chunk).Limit(10).Documents(ctx).GetAll()
		if err != nil {
			return "", fmt.Errorf("stories: match scam links: %w", err)
		}
		docs = append(docs, got...)
	}
	return pickScam(docs), nil
}

func pickScam(docs []*firestore.DocumentSnapshot) string {
	var ids []string
	for _, d := range docs {
		var s storyDoc
		if d.DataTo(&s) == nil && s.Status == storyScam {
			ids = append(ids, d.Ref.ID)
		}
	}
	if len(ids) == 0 {
		return ""
	}
	return slices.Min(ids) // Snowflake ids: the oldest story wins, so the answer is stable
}

// FlagKeys normalizes the links an operator flags into the keys stored on the story: for each link, its keys from
// posts.LinkKeys; a bare domain ("scam.example") flags the whole domain. Entries that are not links or domains are
// reported in bad.
func FlagKeys(links []string) (keys, bad []string) {
	seen := map[string]bool{}
	for _, raw := range links {
		l := strings.TrimSpace(raw)
		if l == "" {
			continue
		}
		var ks []string
		if strings.Contains(l, "://") {
			// The page itself only: its most specific url: key (flagging a page must not flag its whole domain, and
			// flagging youtube.com/watch?v=X must not flag every video).
			for _, k := range posts.LinkKeys(l) {
				if strings.HasPrefix(k, "url:") {
					ks = []string{k} // LinkKeys lists the key with the query last
				}
			}
			if len(ks) == 0 { // a link to a site's root flags the site
				all := posts.LinkKeys(l)
				if len(all) > 0 {
					ks = append(ks, all[0])
				}
			}
		} else if all := posts.LinkKeys("https://" + l); len(all) > 0 {
			ks = append(ks, all[0]) // a bare domain: its own host key
		}
		if len(ks) == 0 {
			bad = append(bad, l)
			continue
		}
		for _, k := range ks {
			if !seen[k] {
				seen[k] = true
				keys = append(keys, k)
			}
		}
	}
	return keys, bad
}

// Operator is the operator lever for Full Story (no RPC: ops tooling only): scam and misleading marks on stories, node
// reviews (review.go) and voter mutes.
type Operator struct {
	client *firestore.Client
	now    func() time.Time
	// links writes posts/{id}.storyId for Unlink (WithLinks); nil refuses Unlink.
	links posts.StoryLinker
}

// NewOperator builds the operator lever on the shared Firestore client.
func NewOperator(client *firestore.Client) *Operator { return &Operator{client: client, now: time.Now} }

// SetMisleading sets or clears a story's misleading mark (Explore's non-follower sources leave its posts out).
func (o *Operator) SetMisleading(ctx context.Context, storyID string, on bool) error {
	_, err := o.client.Collection(storiesCollection).Doc(storyID).Update(ctx, []firestore.Update{
		{Path: "isMisleading", Value: on}, {Path: "updatedAt", Value: o.now().UTC()},
	})
	if status.Code(err) == codes.NotFound {
		return ErrStoryNotFound
	}
	return err
}

// MarkScam makes storyID a SCAM_WARNING story that flags links (replacing its earlier list), or creates it when it does
// not exist (title and storyType are used only then). From then on a new post carrying one of the links is linked to
// it at creation. bad lists entries that are not links or domains (nothing is written when any is bad).
func (o *Operator) MarkScam(ctx context.Context, storyID, title string, links []string) (bad []string, err error) {
	keys, bad := FlagKeys(links)
	switch {
	case len(bad) > 0:
		return bad, nil
	case len(keys) == 0:
		return nil, fmt.Errorf("stories: mark scam: no links")
	case len(links) > MaxFlaggedLinks:
		return nil, fmt.Errorf("stories: mark scam: at most %d links", MaxFlaggedLinks)
	}
	now := o.now().UTC()
	ref := o.client.Collection(storiesCollection).Doc(storyID)
	return nil, o.client.RunTransaction(ctx, func(_ context.Context, tx *firestore.Transaction) error {
		snap, err := tx.Get(ref)
		s := &storyDoc{ID: storyID, Title: title, Type: typeClaim, CreatedAt: now}
		switch {
		case status.Code(err) == codes.NotFound:
			if title == "" {
				return fmt.Errorf("stories: mark scam: a new story needs a title")
			}
		case err != nil:
			return err
		default:
			if s, err = decodeStory(snap); err != nil {
				return err
			}
		}
		s.Status, s.IsMisleading, s.FlaggedURLs, s.UpdatedAt = storyScam, true, keys, now
		s.TitleApproved = true // an operator named or kept it
		return tx.Set(ref, s)
	})
}

// ClearScam takes a story out of SCAM_WARNING (its links stop matching new posts). Posts already linked keep the
// story, now DEVELOPING or VERIFIED by its published nodes; the misleading mark is cleared too.
func (o *Operator) ClearScam(ctx context.Context, storyID string) error {
	ref := o.client.Collection(storiesCollection).Doc(storyID)
	return o.client.RunTransaction(ctx, func(_ context.Context, tx *firestore.Transaction) error {
		snap, err := tx.Get(ref)
		if status.Code(err) == codes.NotFound {
			return ErrStoryNotFound
		}
		if err != nil {
			return err
		}
		s, err := decodeStory(snap)
		if err != nil {
			return err
		}
		s.Status = storyDeveloping
		s.Status = statusAfterPublish(s)
		s.IsMisleading, s.FlaggedURLs, s.UpdatedAt = false, nil, o.now().UTC()
		return tx.Set(ref, s)
	})
}

// MaxShortLinks bounds how many shortened links of one new post are followed, and ShortLinkBudget the time all of them
// may take together (post creation never waits longer for the scam-link check).
const (
	MaxShortLinks   = 3
	ShortLinkBudget = 2500 * time.Millisecond
)

// NewShortLinks builds the posts.ShortLinks seam over a redirect resolver (NewRedirectResolver: public addresses only).
func NewShortLinks(r Redirects) posts.ShortLinks { return shortLinks{r: r} }

type shortLinks struct{ r Redirects }

// ResolveShortLinks follows the shortener links among links (at most MaxShortLinks, within ShortLinkBudget) and answers
// the pages they lead to. A link that cannot be followed in time is left out: the check never fails a post.
func (s shortLinks) ResolveShortLinks(ctx context.Context, links []string) []string {
	if s.r == nil {
		return nil
	}
	ctx, cancel := context.WithTimeout(ctx, ShortLinkBudget)
	defer cancel()
	var out []string
	n := 0
	for _, l := range links {
		if !IsShortener(l) {
			continue
		}
		if n++; n > MaxShortLinks {
			break
		}
		if final, err := s.r.Resolve(ctx, l); err == nil && final != "" && final != l {
			out = append(out, final)
		}
	}
	return out
}

// ScamPostFinder is the posts seam BackfillScam reads through: the ids of posts whose stored link keys contain any of
// keys (posts.FirestoreRepo implements it), after the id after ("" from the start), at most limit.
type ScamPostFinder interface {
	PostIDsWithLinkKeys(ctx context.Context, keys []string, after string, limit int) ([]string, error)
}

// MaxBackfillPosts bounds one BackfillScam run (an operator re-runs it to continue; linked posts are skipped).
const MaxBackfillPosts = 5000

// scamRelinker is the optional posts seam that moves a post already in another story into a SCAM_WARNING story,
// keeping the story it replaces (*posts.FirestoreRepo implements it). Without it such posts are skipped.
type scamRelinker interface {
	StageScamRelink(b store.Batch, postID, storyID, previous string)
}

// scamCopies is the optional posts seam that finds the reposts and quotes of a post and stages their embed's story
// (*posts.FirestoreRepo implements it). Without it copies keep the story frozen when they were made.
type scamCopies interface {
	RepostAndQuoteIDs(ctx context.Context, postID string) ([]string, error)
	StageEmbeddedStory(b store.Batch, postID, storyID string)
}

// BackfillResult is what one BackfillScam run did.
type BackfillResult struct {
	// Linked is the posts linked that had no story; Relinked the posts moved out of another (non-scam) story.
	Linked, Relinked int
	// Skipped is the reposts, the posts in another scam warning, and posts gone meanwhile.
	Skipped int
	// Copies is the reposts and quotes whose embed now carries the scam warning.
	Copies int
}

// BackfillScam links the posts that already carry one of a SCAM_WARNING story's flagged links (stored posts/{id}.linkKeys)
// to the story, so the post that prompted the flag shows the red pill too, not only posts created after it. A post in
// another story is moved into the scam warning (the scam warning wins: a harmless story added first must not shield a
// scam post; the story it replaced is kept on the post), unless that story is itself a scam warning. A REPOST row is
// left as it is. The reposts and quotes of every post it links get the warning on their embed. Each post is linked in
// its own transaction (the link is read again, so a post linked meanwhile is judged on its new story). Posts made before
// linkKeys existed have none and are not found.
func (o *Operator) BackfillScam(ctx context.Context, storyID string) (BackfillResult, error) {
	var res BackfillResult
	finder, ok := o.links.(ScamPostFinder)
	if o.links == nil || !ok {
		return res, ErrNoLinks
	}
	st, err := (&firestoreRepo{client: o.client}).story(ctx, storyID)
	if err != nil {
		return res, err
	}
	if st.Status != storyScam || len(st.FlaggedURLs) == 0 {
		return res, fmt.Errorf("stories: backfill: story %s is not a scam warning with links", storyID)
	}
	seen := map[string]bool{}
	done := func() bool { return res.Linked+res.Relinked >= MaxBackfillPosts }
	for chunk := range slices.Chunk(st.FlaggedURLs, maxMatchKeys) {
		after := ""
		for !done() {
			ids, err := finder.PostIDsWithLinkKeys(ctx, chunk, after, 200)
			if err != nil {
				return res, fmt.Errorf("stories: backfill: find posts: %w", err)
			}
			for _, id := range ids {
				if done() {
					break
				}
				if seen[id] {
					continue
				}
				seen[id] = true
				outcome, err := o.linkForScam(ctx, id, storyID)
				switch {
				case errors.Is(err, posts.ErrNotFound):
					res.Skipped++
					continue
				case err != nil:
					return res, err
				}
				switch outcome {
				case scamLinked:
					res.Linked++
				case scamRelinked:
					res.Relinked++
				case scamAlready:
					// Linked by an earlier run: its copies are marked again (idempotent), so a run that stopped half
					// way is finished by running it again.
				default:
					res.Skipped++
					continue
				}
				n, err := o.markCopies(ctx, id, storyID)
				res.Copies += n
				if err != nil {
					return res, err
				}
			}
			if len(ids) < 200 {
				break
			}
			after = ids[len(ids)-1]
		}
	}
	return res, nil
}

type scamOutcome int

const (
	scamSkipped scamOutcome = iota
	scamLinked
	scamRelinked
	scamAlready
)

// linkForScam links postID to the scam story storyID: when it has no story, or (scamRelinker) when its story is not a
// scam warning. A repost and a post in another scam warning are skipped; a post already in this story is scamAlready.
func (o *Operator) linkForScam(ctx context.Context, postID, storyID string) (scamOutcome, error) {
	outcome := scamSkipped
	err := o.client.RunTransaction(ctx, func(_ context.Context, tx *firestore.Transaction) error {
		outcome = scamSkipped
		kind, current, err := o.links.ReadStoryLink(tx, postID)
		if err != nil {
			return err
		}
		if kind == posts.KindRepost {
			return nil
		}
		if current == storyID {
			outcome = scamAlready
			return nil
		}
		b := store.NewFirestoreTxBatch(tx)
		if current == "" {
			o.links.StageStoryLink(b, postID, storyID)
			outcome = scamLinked
			return b.Err()
		}
		relinker, ok := o.links.(scamRelinker)
		if !ok {
			return nil
		}
		snap, err := tx.Get(o.client.Collection(storiesCollection).Doc(current))
		switch {
		case status.Code(err) == codes.NotFound:
		case err != nil:
			return fmt.Errorf("stories: backfill: read current story: %w", err)
		default:
			cur, err := decodeStory(snap)
			if err != nil {
				return err
			}
			if cur.Status == storyScam {
				return nil // another scam warning already covers the post
			}
		}
		relinker.StageScamRelink(b, postID, storyID, current)
		outcome = scamRelinked
		return b.Err()
	})
	return outcome, err
}

// markCopies gives the reposts and quotes of postID the scam story on their embed (scamCopies), in batches.
func (o *Operator) markCopies(ctx context.Context, postID, storyID string) (int, error) {
	copies, ok := o.links.(scamCopies)
	if !ok {
		return 0, nil
	}
	ids, err := copies.RepostAndQuoteIDs(ctx, postID)
	if err != nil {
		return 0, fmt.Errorf("stories: backfill: find copies: %w", err)
	}
	n := 0
	for chunk := range slices.Chunk(ids, 400) {
		b := store.NewFirestoreBatch(o.client)
		for _, id := range chunk {
			copies.StageEmbeddedStory(b, id, storyID)
		}
		if err := b.Commit(ctx); err != nil {
			return n, fmt.Errorf("stories: backfill: mark copies: %w", err)
		}
		n += len(chunk)
	}
	return n, nil
}

// MaxScamSourceNodes bounds one RejectScamSources run (an operator re-runs it to continue; rejected notes are skipped).
const MaxScamSourceNodes = 2000

// RejectScamSources rejects the notes, in any story, whose source cites one of a SCAM_WARNING story's flagged links:
// a scam link is never evidence (AddStoryNode refuses it as "scam_source"), so a note that cited it before the flag
// leaves the timeline too (a published one leaves its story's counts). The notes' raters are not counted against (the
// link was not known as a scam when they rated it). Notes added before sourceKeys existed are not found. It answers
// how many notes it rejected.
func (o *Operator) RejectScamSources(ctx context.Context, storyID string) (int, error) {
	repo := &firestoreRepo{client: o.client}
	st, err := repo.story(ctx, storyID)
	if err != nil {
		return 0, err
	}
	if st.Status != storyScam || len(st.FlaggedURLs) == 0 {
		return 0, fmt.Errorf("stories: reject scam sources: story %s is not a scam warning with links", storyID)
	}
	rejected := 0
	seen := map[string]bool{}
	for chunk := range slices.Chunk(st.FlaggedURLs, maxMatchKeys) {
		var last *firestore.DocumentSnapshot
		for rejected < MaxScamSourceNodes {
			q := o.client.Collection(nodesCollection).Where("sourceKeys", "array-contains-any", chunk).
				OrderBy(firestore.DocumentID, firestore.Asc).Limit(200)
			if last != nil {
				q = q.StartAfter(last)
			}
			docs, err := q.Documents(ctx).GetAll()
			if err != nil {
				return rejected, fmt.Errorf("stories: reject scam sources: find notes: %w", err)
			}
			for _, d := range docs {
				if seen[d.Ref.ID] || rejected >= MaxScamSourceNodes {
					continue
				}
				seen[d.Ref.ID] = true
				did, err := o.rejectNode(ctx, repo, d.Ref.ID)
				if err != nil {
					return rejected, err
				}
				if did {
					rejected++
				}
			}
			if len(docs) < 200 {
				break
			}
			last = docs[len(docs)-1]
		}
	}
	return rejected, nil
}

// rejectNode applies an operator rejection to one node and its story in one transaction (true when it changed), without
// ReviewNode's count against the node's helpful raters, or against its author's accuracy (nobody knew the link was a scam
// when the note was added). The author does lose the note's context points.
func (o *Operator) rejectNode(ctx context.Context, repo *firestoreRepo, nodeID string) (bool, error) {
	changed := false
	err := o.client.RunTransaction(ctx, func(_ context.Context, tx *firestore.Transaction) error {
		changed = false
		snap, err := tx.Get(repo.nodeRef(nodeID))
		if status.Code(err) == codes.NotFound {
			return nil
		}
		if err != nil {
			return fmt.Errorf("stories: get node: %w", err)
		}
		n, err := decodeNode(snap)
		if err != nil {
			return err
		}
		ss, err := tx.Get(repo.storyRef(n.StoryID))
		if err != nil {
			return fmt.Errorf("stories: get node story: %w", err)
		}
		s, err := decodeStory(ss)
		if err != nil {
			return err
		}
		now := o.now().UTC()
		if changed, err = applyReview(n, s, ReviewReject, now); err != nil || !changed {
			return err
		}
		n.NeutralReject = true
		return repo.stageReviewed(tx, n, s, now)
	})
	return changed, err
}
