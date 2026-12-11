package stories

import (
	"context"
	"fmt"
	"slices"
	"strings"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/internal/posts"
)

// maxMatchKeys is Firestore's limit on the values of one array-contains-any filter.
const maxMatchKeys = 30

// MaxFlaggedLinks bounds the links one scam story flags (each link is a few keys; the doc stays small).
const MaxFlaggedLinks = 50

// NewScamLinks builds the posts.ScamLinks seam over Firestore: at most one query per new post that carries links.
func NewScamLinks(client *firestore.Client) posts.ScamLinks { return scamLinks{client: client} }

type scamLinks struct{ client *firestore.Client }

// MatchScam answers the oldest SCAM_WARNING story that flags any of keys ("" for none). The query is one
// array-contains-any on flaggedUrls (the automatic single-field index; no composite index), the status is checked here.
func (l scamLinks) MatchScam(ctx context.Context, keys []string) (string, error) {
	if len(keys) == 0 {
		return "", nil
	}
	keys = keys[:min(len(keys), maxMatchKeys)]
	docs, err := l.client.Collection(storiesCollection).Where("flaggedUrls", "array-contains-any", keys).Limit(10).Documents(ctx).GetAll()
	if err != nil {
		return "", fmt.Errorf("stories: match scam links: %w", err)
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
			// The page itself only: its url: key (flagging a page must not flag its whole domain).
			for _, k := range posts.LinkKeys(l) {
				if strings.HasPrefix(k, "url:") {
					ks = append(ks, k)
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
