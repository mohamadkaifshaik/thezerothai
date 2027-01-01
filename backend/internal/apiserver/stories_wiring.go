package apiserver

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"net/http"
	"time"

	"cloud.google.com/go/firestore"
	"connectrpc.com/connect"

	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/stories/v1/storiesv1connect"
	"github.com/dzeroth/dzeroth/backend/internal/graph"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/internal/stories"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/config"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/outbox"
)

// Full Story (the stories module). posts imports no other module, so the posts side reaches stories through three
// seams wired here: StorySummaries (Post.story on every producer and Explore's misleading filter), ScamLinks (the
// create-time scam-link check) and the story link the stories transaction stages on posts/{id} (storyPostLinks).

// storyPostLinks adapts the posts repo and cache to stories.PostLinker: the repo reads and stages posts/{id}.storyId in
// the stories transaction ("posts appends, stories commits"), and the instance cache forgets a post once its link
// committed, so the next read on this instance carries the story.
type storyPostLinks struct {
	*posts.FirestoreRepo
	cache *posts.Cache
}

func (l storyPostLinks) ForgetPosts(ids ...string) {
	for _, id := range ids {
		l.cache.DeletePost(id)
	}
}

// storyAccounts adapts identity.Directory to stories.Accounts (account age and the verified badge).
type storyAccounts struct{ dir identity.Directory }

func (a storyAccounts) Standing(ctx context.Context, uid string) (time.Time, bool, error) {
	m, err := a.dir.GetProfiles(ctx, []string{uid})
	if err != nil {
		return time.Time{}, false, err
	}
	p, ok := m[uid]
	if !ok {
		return time.Time{}, false, nil // not an active account: neither old enough nor verified
	}
	// Only an identity-verified badge lifts the account-age gate: a paid (subscription) checkmark says nothing about who
	// runs the account, so a brand-new paid account waits like any other.
	return p.CreatedAt, p.Verified, nil
}

// storyFollows adapts the graph snapshot (cached 60 s) to stories.Follows.
type storyFollows struct{ graph graph.Reader }

func (f storyFollows) FollowsAny(ctx context.Context, follower string, targets []string) (bool, error) {
	snap, err := f.graph.Snapshot(ctx, follower)
	if err != nil {
		return false, err
	}
	for _, t := range targets {
		if snap.Following[t] {
			return true, nil
		}
	}
	return false, nil
}

type storiesDeps struct {
	fsClient   *firestore.Client
	postsRepo  *posts.FirestoreRepo
	postsCache *posts.Cache
	postsSvc   posts.Service
	directory  identity.Directory
	graph      graph.Reader
	blocks     graph.BlockLookup
	flags      posts.FlagChecker
	ids        stories.IDs
	outcomes   *stories.Outcomes
	outbox     *outbox.Outbox
	log        *slog.Logger
}

// storiesModule is what the rest of the wiring needs from Full Story.
type storiesModule struct {
	summaries posts.StorySummaries
	lifecycle *stories.Lifecycle
	// scams is the scam-link index (the create-time check and the article update check).
	scams posts.ScamLinks
}

// registerStories mounts the StoryService (every RPC behind FEATURE_FULL_STORY, FEATURE_DISABLED feature=full_story)
// and hands the posts seams to the post producers. The vote-dedup hashing key is derived from the cursor HMAC secret
// under its own label (no new secret); the source domain-age rule uses public RDAP (no key, cached, fails open).
func registerStories(routes *routeTable, cfg config.Config, d storiesDeps, producers ...interface {
	SetStorySummaries(posts.StorySummaries)
}) (storiesModule, error) {
	server := stories.NewServer(d.fsClient, storyPostLinks{FirestoreRepo: d.postsRepo, cache: d.postsCache}, d.postsSvc,
		storyAccounts{dir: d.directory}, d.flags, d.ids,
		stories.WithFollows(storyFollows{graph: d.graph}),
		stories.WithVoteHasher(stories.NewVoteHasher(cfg.CursorHMACKey, cfg.TrustedProxyHops)),
		stories.WithDomainAges(stories.NewRDAP(&http.Client{Timeout: 3 * time.Second}, "")),
		// Source links are followed through their redirects (3 at most, 3 s) by a resolver that dials public addresses only.
		stories.WithRedirects(stories.NewRedirectResolver()),
		// A scam-listed link is never evidence; adding context takes the same verified identity as posting.
		stories.WithScamLinks(stories.NewScamLinks(d.fsClient)),
		stories.WithVerifiedEmail(cfg.AuthEmulator),
		// Authors who chose to be named on their published notes.
		stories.WithPeople(storyPeople{dir: d.directory, graph: d.graph, blocks: d.blocks}),
		// What follows a note that ratings published or dismissed (story_outcomes_wiring.go).
		stories.WithOutcomes(d.outcomes),
		stories.WithAnswers(d.outbox),
	)
	// A quote published as the full story of the post it quotes, and the sweep of one whose join was cut short.
	answers, ok := d.postsSvc.(interface{ SetStoryAnswers(posts.StoryAnswers) })
	if !ok {
		return storiesModule{}, errors.New("posts service does not implement the Full Story answers seam")
	}
	answers.SetStoryAnswers(server)
	if err := d.outbox.Handle(stories.AnswerOutboxKind, storyAnswerOutboxHandler(server.JoinAnswer, d.log)); err != nil {
		return storiesModule{}, fmt.Errorf("outbox: %w", err)
	}
	routes.connect(func(o ...connect.HandlerOption) (string, http.Handler) {
		return storiesv1connect.NewStoryServiceHandler(server, o...)
	})
	summaries := stories.NewSummaries(d.fsClient)
	for _, p := range producers {
		p.SetStorySummaries(summaries)
	}
	// The create-time and scheduled-publish scam-link check. Refuse to start without it rather than silently skip it.
	scam, ok := d.postsSvc.(interface {
		SetScamLinks(posts.ScamLinks)
		SetShortLinks(posts.ShortLinks)
		SetFullStoryOff(func() bool)
	})
	if !ok {
		return storiesModule{}, errors.New("posts service does not implement the Full Story scam-link seams")
	}
	scams := stories.NewScamLinks(d.fsClient)
	scam.SetScamLinks(scams)
	// A shortened link in a new post is followed (SSRF-safe, bounded) and matched as the page it hides.
	scam.SetShortLinks(stories.NewShortLinks(stories.NewRedirectResolver()))
	// The scheduled publish paths run without a request: they read the global flag state (a checker that cannot tell
	// counts as off).
	g, isGlobal := d.flags.(posts.GloballyOffChecker)
	scam.SetFullStoryOff(func() bool { return !isGlobal || g.GloballyOff(posts.StoryFlagName) })
	return storiesModule{summaries: summaries, lifecycle: stories.NewLifecycle(d.fsClient), scams: scams}, nil
}
