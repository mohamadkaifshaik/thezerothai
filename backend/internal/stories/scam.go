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

// BackfillScam links the posts that already carry one of a SCAM_WARNING story's flagged links (stored posts/{id}.linkKeys)
// to the story, so the post that prompted the flag shows the red pill too, not only posts created after it. A post
// already in another story, or a REPOST row, is left as it is (counted in skipped). Each post is linked in its own
// transaction (the link is read again, so a post linked meanwhile is never overwritten). Posts made before linkKeys
// existed have none and are not found.
func (o *Operator) BackfillScam(ctx context.Context, storyID string) (linked, skipped int, err error) {
	finder, ok := o.links.(ScamPostFinder)
	if o.links == nil || !ok {
		return 0, 0, ErrNoLinks
	}
	st, err := (&firestoreRepo{client: o.client}).story(ctx, storyID)
	if err != nil {
		return 0, 0, err
	}
	if st.Status != storyScam || len(st.FlaggedURLs) == 0 {
		return 0, 0, fmt.Errorf("stories: backfill: story %s is not a scam warning with links", storyID)
	}
	seen := map[string]bool{}
	for chunk := range slices.Chunk(st.FlaggedURLs, maxMatchKeys) {
		after := ""
		for linked < MaxBackfillPosts {
			ids, err := finder.PostIDsWithLinkKeys(ctx, chunk, after, 200)
			if err != nil {
				return linked, skipped, fmt.Errorf("stories: backfill: find posts: %w", err)
			}
			for _, id := range ids {
				if linked >= MaxBackfillPosts {
					break
				}
				if seen[id] {
					continue
				}
				seen[id] = true
				did, err := o.linkIfFree(ctx, id, storyID)
				switch {
				case errors.Is(err, posts.ErrNotFound):
					skipped++
				case err != nil:
					return linked, skipped, err
				case did:
					linked++
				default:
					skipped++
				}
			}
			if len(ids) < 200 {
				break
			}
			after = ids[len(ids)-1]
		}
	}
	return linked, skipped, nil
}

// linkIfFree links postID to storyID when the post is not a repost and has no story (true when it wrote).
func (o *Operator) linkIfFree(ctx context.Context, postID, storyID string) (bool, error) {
	did := false
	err := o.client.RunTransaction(ctx, func(_ context.Context, tx *firestore.Transaction) error {
		did = false
		kind, current, err := o.links.ReadStoryLink(tx, postID)
		if err != nil {
			return err
		}
		if current != "" || kind == posts.KindRepost {
			return nil
		}
		b := store.NewFirestoreTxBatch(tx)
		o.links.StageStoryLink(b, postID, storyID)
		did = true
		return b.Err()
	})
	return did, err
}
