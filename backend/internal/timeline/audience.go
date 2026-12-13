package timeline

import (
	"context"

	postsv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/posts/v1"
	"github.com/dzeroth/dzeroth/backend/internal/graph"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// Log fields for protected accounts. A boolean and a count: never ids.
const (
	fieldAuthorProtected = "author_protected"
	fieldAudienceDropped = "audience_dropped"
)

// Option configures NewServer.
type Option func(*Server)

// WithProtectedAuthors wires the one protected-set loader (built once in apiserver) into the timeline's
// posts.Audience. Without it nobody is protected, which is the earlier behaviour.
func WithProtectedAuthors(p identity.ProtectedAuthors) Option {
	return func(s *Server) { s.aud = posts.NewSnapshotAudience(p) }
}

// Audience is the server's posts.Audience, for the startup wiring of the private-community rule (apiserver).
func (s *Server) Audience() *posts.Audience { return s.aud }

// audienceFilter applies posts.Audience.Decide to the rows of one response: a REPOST whose original is
// by a protected author the viewer may not see is dropped, a QUOTE of one is kept with embed_viewer_state PROTECTED
// (posts.ApplyEmbedState strips the copy). Decisions run after the author-recent entry or the page query, per viewer,
// so a cache filled before the viewer was checked never leaks. The caller's graph snapshot is already
// held and the set is a detached instance cache, so it reads nothing.
type audienceFilter struct {
	aud     *posts.Audience
	ctx     context.Context
	viewer  string
	snap    graph.Snapshot
	err     error         // the first set error: the response is UNAVAILABLE, never a partial page
	surface posts.Surface // SurfaceDirect, or SurfaceOwnProfile on the caller's own profile (W3-36 L-2)
	dropped int
	embed   map[string]postsv1.EmbedViewerState
}

func (s *Server) newAudienceFilter(ctx context.Context, viewer string, snap graph.Snapshot) *audienceFilter {
	return &audienceFilter{aud: s.aud, ctx: ctx, viewer: viewer, snap: snap}
}

// keep is a Merge keep function: false for a hidden post or one Decide drops.
func (f *audienceFilter) keep(p *posts.Post) bool {
	if f.err != nil || !p.Visible() {
		return false
	}
	// SurfaceDirect (SurfaceOwnProfile on the caller's own profile, which keeps their own REPOST of a protected post as a
	// PROTECTED row so it can be undone): a caller who blocks or mutes the profile's owner still sees the posts; the Home
	// authors and the embedded authors were already filtered by allowedAuthor and embedAllowed.
	d, err := f.aud.Decide(f.ctx, f.viewer, f.snap, p, f.surface)
	if err != nil {
		f.err = err
		return false
	}
	if d.Verdict != posts.Show {
		f.dropped++
		return false
	}
	if d.Embed != postsv1.EmbedViewerState_EMBED_VIEWER_STATE_UNSPECIFIED {
		if f.embed == nil {
			f.embed = map[string]postsv1.EmbedViewerState{}
		}
		f.embed[p.ID] = d.Embed
	}
	return true
}

// finish logs the drop count and returns the first set error, if any.
func (f *audienceFilter) finish() error {
	logger.SetRequestField(f.ctx, fieldAudienceDropped, f.dropped)
	return f.err
}

// offFeed is the Home and list rule for a private community's posts: they are never fanned out to followers, members
// included (members read them in the community, and in a pinned COMMUNITY tab, which is the community feed). The author's
// own profile and the community feed decide them through Audience instead. A post held by its community's post approval is never
// fanned out either (only its author may see it, on their own profile).
func offFeed(p *posts.Post) bool { return p.PrivateCommunityID == "" && !p.HeldByCommunity() }
