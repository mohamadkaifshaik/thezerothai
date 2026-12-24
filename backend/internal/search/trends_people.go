// trends_people.go: the few people shown beside a trend. The trends documents hold no user id on purpose (an erased account
// leaves nothing behind there), so the people are read from the tags' newest posts and kept on the instance only.
package search

import (
	"context"
	"log/slog"
	"time"

	"golang.org/x/sync/errgroup"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/internal/graph"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
)

const (
	// trendPeopleTags is how many trends, best first, name people; trendPeopleShown how many each names. The rest of
	// trendPeopleKept stand in for people one viewer may not see.
	trendPeopleTags  = 10
	trendPeopleShown = 3
	trendPeopleKept  = 6
	// trendPeoplePosts is how many of a tag's newest posts are looked at: with trendPeopleTags the read bound, 100 posts,
	// once per trendPeopleTTL and instance.
	trendPeoplePosts = 10
	trendPeopleTTL   = time.Hour
	// trendPeopleReads is how many tags are read at once.
	trendPeopleReads = 5
)

// TaggedPosts is the part of posts.Reader that finds who used a tag.
type TaggedPosts interface {
	ByHashtag(ctx context.Context, tag string, window posts.Window, limit int) ([]*posts.Post, error)
}

// TrendsPeopleDeps wires the people of GetTrends. All four are needed: without one, no trend names anybody.
type TrendsPeopleDeps struct {
	Posts     TaggedPosts
	Protected identity.ProtectedAuthors
	Authors   AuthorDirectory
	Graph     graph.Reader
}

// WithTrendsPeople wires the people beside each trend. Order among options does not matter.
func WithTrendsPeople(d TrendsPeopleDeps) Option { return func(s *service) { s.trendsPeople = d } }

func (d TrendsPeopleDeps) ready() bool {
	return d.Posts != nil && d.Protected != nil && d.Authors != nil && d.Graph != nil
}

// trendAuthors is who used each tag, newest first, as last read. Only the load of trendsCache uses it, one at a time.
type trendAuthors struct {
	at    time.Time
	byTag map[string][]string
}

// loadPeople gives the first trends of l their people: ACTIVE accounts that are not protected. A failed read leaves them out
// and is tried again with the next copy; the list itself never depends on it.
func (c *trendsCache) loadPeople(ctx context.Context, l *trendsServed) {
	if !c.people.ready() || len(l.Items) == 0 {
		return
	}
	top := l.Items[:min(len(l.Items), trendPeopleTags)]
	protected, err := c.people.Protected.Current(ctx)
	if err != nil {
		slog.WarnContext(ctx, "trends_people_skipped", "reason", "protected_set")
		return
	}
	if err := c.readAuthors(ctx, top); err != nil {
		slog.WarnContext(ctx, "trends_people_skipped", "reason", "posts")
		return
	}
	var uids []string
	seen := map[string]bool{}
	for _, it := range top {
		for _, uid := range c.authors.byTag[it.Tag] {
			if !seen[uid] && !protected.Has(uid) {
				seen[uid] = true
				uids = append(uids, uid)
			}
		}
	}
	profiles := map[string]identity.Profile{}
	for len(uids) > 0 {
		n := min(len(uids), authorBatch)
		got, err := c.people.Authors.GetProfiles(ctx, uids[:n])
		if err != nil {
			slog.WarnContext(ctx, "trends_people_skipped", "reason", "profiles")
			return
		}
		for uid, p := range got {
			profiles[uid] = p
		}
		uids = uids[n:]
	}
	l.People = make(map[string][]identity.Profile, len(top))
	for _, it := range top {
		for _, uid := range c.authors.byTag[it.Tag] {
			if p, ok := profiles[uid]; ok {
				l.People[it.Tag] = append(l.People[it.Tag], p)
			}
		}
	}
}

// readAuthors refreshes c.authors when it is older than trendPeopleTTL or lacks one of the tags.
func (c *trendsCache) readAuthors(ctx context.Context, top []TrendItem) error {
	now := c.now()
	fresh := now.Sub(c.authors.at) < trendPeopleTTL
	for _, it := range top {
		_, known := c.authors.byTag[it.Tag]
		fresh = fresh && known
	}
	if fresh {
		return nil
	}
	found := make([][]string, len(top))
	g, gctx := errgroup.WithContext(ctx)
	g.SetLimit(trendPeopleReads)
	for i, it := range top {
		g.Go(func() error {
			rows, err := c.people.Posts.ByHashtag(gctx, it.Tag, posts.Window{}, trendPeoplePosts)
			if err == nil {
				found[i] = authorsOf(rows)
			}
			return err
		})
	}
	if err := g.Wait(); err != nil {
		return err
	}
	byTag := make(map[string][]string, len(top))
	for i, it := range top {
		byTag[it.Tag] = found[i]
	}
	c.authors = trendAuthors{at: now, byTag: byTag}
	return nil
}

// authorsOf is who wrote rows, each once, from the posts everybody may see.
func authorsOf(rows []*posts.Post) []string {
	var out []string
	seen := map[string]bool{}
	for _, p := range rows {
		if !countsForTrends(p) || seen[p.AuthorID] || len(out) == trendPeopleKept {
			continue
		}
		seen[p.AuthorID] = true
		out = append(out, p.AuthorID)
	}
	return out
}

// countsForTrends is the rule of the sweep, the Latest row and the people alike: a visible post of its author's own that is in
// no private community and was not held back or hidden by a community.
func countsForTrends(p *posts.Post) bool {
	return p.Visible() && (!p.IsReply || !p.CommunityHidden) && p.PrivateCommunityID == "" && !p.HeldByCommunity() &&
		p.Kind != posts.KindRepost
}

// trendPeople is who a viewer sees beside a trend: nobody across a block or a mute, and nobody at all when the viewer's own
// graph cannot be read or cannot say who blocked them.
type trendPeople struct {
	snap graph.Snapshot
	ok   bool
}

func (s *service) trendPeopleFor(ctx context.Context, uid string, list *trendsServed) trendPeople {
	if len(list.People) == 0 {
		return trendPeople{}
	}
	snap, err := s.trends.people.Graph.Snapshot(ctx, uid)
	if err != nil {
		slog.WarnContext(ctx, "trends_people_skipped", "reason", "graph")
	}
	return trendPeople{snap: snap, ok: err == nil && !snap.BlockedByOverflow}
}

func (v trendPeople) of(people []identity.Profile) []*commonv1.AuthorSnapshot {
	if !v.ok {
		return nil
	}
	var items []graph.ListItem
	for _, p := range people {
		if len(items) < trendPeopleShown && !v.snap.Blocked[p.UserID] && !v.snap.BlockedBy[p.UserID] && !v.snap.Muted[p.UserID] {
			items = append(items, graph.ListItem{User: p})
		}
	}
	out := make([]*commonv1.AuthorSnapshot, 0, len(items))
	for _, row := range graph.ListItemsToProto(items) {
		out = append(out, row.GetUser())
	}
	return out
}
