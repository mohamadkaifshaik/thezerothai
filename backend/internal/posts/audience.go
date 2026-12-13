package posts

import (
	"context"
	"fmt"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	postsv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/posts/v1"
	"github.com/dzeroth/dzeroth/backend/internal/graph"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// Audience is THE visibility predicate for posts. Every read path that shows a post to a viewer
// (GetPost, Engagement.Viewable, GetThread, lists, feeds, W4 search) calls Decide or CanSee; nothing decides from
// the stored posts.visibility (always PUBLIC, D2) or from users.isPrivate. The expression itself is written once, on
// identity.ProtectedSet.CanSee (AQ2).
//
// Undo is never gated: UnlikePost, UndoRepost and RemoveBookmark resolve through engagement's resolveForCounts and
// must stay outside Audience (plan Part B rule 4).
//
// The set comes from identity.ProtectedAuthors.Current, a detached instance-cached loader,
// consulted only for an author who is neither the viewer nor followed.
type Audience struct {
	authors   identity.ProtectedAuthors // nil: no loader wired, nobody is protected (the earlier state)
	blockedBy func(ctx context.Context, snap graph.Snapshot, viewer, other string) (bool, error)
	// members answers the private-community rule (Post.PrivateCommunityID). Nil (not wired yet) fails closed: a private
	// community's post is shown to its author only.
	members CommunityMembers
}

// CommunityMembers is the private-community seam of Audience, implemented by the communities module (communities.PostGate):
// whether uid is JOINED in cid, from the 60 s member cache. Declared here so posts never imports communities.
type CommunityMembers interface {
	IsMember(ctx context.Context, uid, cid string) (bool, error)
}

// SetCommunityMembers wires the private-community rule. Set once at startup, before ListenAndServe (communities is built
// after posts, timeline and search), on every Audience that decides rows.
func (a *Audience) SetCommunityMembers(m CommunityMembers) {
	if a != nil {
		a.members = m
	}
}

// fieldAudience is the request-line field of a refusal by Audience: an enum, never an id.
const fieldAudience = "audience"

// privateMember reports whether viewer may read p under the private-community rule: always for a post outside a private
// community and for its author; otherwise only a JOINED member (60 s cache). Unwired fails closed. A lookup error is
// UNAVAILABLE, never "member".
func (a *Audience) privateMember(ctx context.Context, viewer string, p *Post) (bool, error) {
	if p.HeldByCommunity() { // waiting for (or declined by) post approval: its author only
		return viewer != "" && p.AuthorID == viewer, nil
	}
	if p.PrivateCommunityID == "" || p.AuthorID == viewer {
		return true, nil
	}
	if a.members == nil || viewer == "" {
		return false, nil
	}
	ok, err := a.members.IsMember(ctx, viewer, p.PrivateCommunityID)
	if err != nil {
		logger.SetRequestField(ctx, fieldAudience, "community_unavailable")
		return false, apierr.New(connect.CodeUnavailable, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "temporarily busy, please retry").
			WithCause(fmt.Errorf("posts: community member: %w", err))
	}
	return ok, nil
}

// CanReadPrivate is the private-community rule alone, for a path that decides visibility without Decide (a notification
// recipient, a web preview with no viewer): true for a post outside a private community or for its author.
func (a *Audience) CanReadPrivate(ctx context.Context, viewer string, p *Post) (bool, error) {
	return a.privateMember(ctx, viewer, p)
}

// Surface is where a post is shown; it decides what a refusal means.
type Surface int

const (
	// SurfaceDirect is a post asked for by id (GetPost, Viewable, GetThread's focal post): a refusal is NotFound, and a
	// post by an author the viewer blocked or muted is still shown.
	SurfaceDirect Surface = iota
	// SurfaceList is a row in a feed or list: a refusal is Drop, and rows by authors the viewer blocked or muted drop too.
	SurfaceList
	// SurfaceOwnProfile is a row on the caller's OWN profile : like SurfaceDirect, except the
	// caller's own REPOST of a post whose author they may no longer see is shown with Embed = PROTECTED so it can be
	// undone, instead of being refused. Owner-only: no other surface ever passes it.
	SurfaceOwnProfile
	// SurfaceOwnList is a row in the caller's own Likes or Bookmarks list: like SurfaceList (block and mute drop), except a
	// post whose author the caller may no longer see is Withheld instead of Dropped, so the row
	// can be unliked or unbookmarked. Owner-only: W4 search and W5 lists never see it.
	SurfaceOwnList
)

// Verdict is the outcome class of Decide.
type Verdict int

const (
	// Show: render the row, with Decision.Embed as its embed_viewer_state.
	Show Verdict = iota
	// Drop: leave the row out of a list or feed.
	Drop
	// NotFound: answer the one "post not found" error.
	NotFound
	// Withheld: SurfaceOwnList only. Keep the row as a stripped placeholder (ApplyWithheld) because the caller may no
	// longer see its protected author.
	Withheld
)

// Decision is Decide's answer. Embed is UNSPECIFIED unless the post copies another post whose author the viewer
// blocks, mutes or may not see (PROTECTED: the view converter then strips the copy, ApplyEmbedState).
type Decision struct {
	Verdict Verdict
	Embed   postsv1.EmbedViewerState
}

func newAudience(a identity.ProtectedAuthors, blockedBy func(context.Context, graph.Snapshot, string, string) (bool, error)) *Audience {
	return &Audience{authors: a, blockedBy: blockedBy}
}

// Enabled reports whether a protected-set loader is wired.
func (a *Audience) Enabled() bool { return a != nil && a.authors != nil }

// CanSee is the pure D3 predicate: viewer == author || !set.Has(author) || snap.Following[author]. No I/O.
func (a *Audience) CanSee(viewer, author string, snap graph.Snapshot, set identity.ProtectedSet) bool {
	if set == nil {
		return true
	}
	return set.CanSee(viewer, author, snap.Following[author])
}

// set returns the protected set, or nil when no loader is wired. An error means the set is unknown: callers answer
// UNAVAILABLE and never read it as "everyone public" (D3 fail closed).
func (a *Audience) set(ctx context.Context) (identity.ProtectedSet, error) {
	if !a.Enabled() {
		return nil, nil
	}
	return a.authors.Current(ctx)
}

// visibleAuthor reports whether the viewer may see posts by author, asking the loader only when it matters.
func (a *Audience) visibleAuthor(ctx context.Context, viewer, author string, snap graph.Snapshot) (bool, error) {
	if !a.Enabled() || author == viewer || snap.Following[author] {
		return true, nil
	}
	set, err := a.set(ctx)
	if err != nil {
		return false, setUnavailable(ctx, err)
	}
	return a.CanSee(viewer, author, snap, set), nil
}

// Decide is the whole-post decision: moderation, block and mute by surface, CanSee on the
// post's author and CanSee on the author of the post it copies. A REPOST of an unseen author's post is NotFound or
// Drop; a QUOTE of one is shown with Embed = PROTECTED. A set error is UNAVAILABLE. Status of the author (suspended,
// deleting) is the caller's directory check, not this function's.
func (a *Audience) Decide(ctx context.Context, viewer string, snap graph.Snapshot, p *Post, surface Surface) (Decision, error) {
	refuse := Decision{Verdict: NotFound}
	if surface == SurfaceList || surface == SurfaceOwnList {
		refuse.Verdict = Drop
	}
	listLike := surface == SurfaceList || surface == SurfaceOwnList
	if !p.Visible() {
		return refuse, nil
	}
	// A private community's post: members and its author only. The caller's own Likes and Bookmarks keep the row as a
	// withheld placeholder, so a member who left can still unlike or unbookmark it.
	member, err := a.privateMember(ctx, viewer, p)
	if err != nil {
		return Decision{}, err
	}
	if !member {
		if p.HeldByCommunity() {
			logger.SetRequestField(ctx, fieldAudience, "community_pending")
		} else {
			logger.SetRequestField(ctx, fieldAudience, "private_community")
		}
		if surface == SurfaceOwnList {
			return Decision{Verdict: Withheld}, nil
		}
		return refuse, nil
	}
	if p.AuthorID != viewer {
		blocked, err := a.blockedBy(ctx, snap, viewer, p.AuthorID)
		if err != nil {
			return Decision{}, err
		}
		if blocked || (listLike && (snap.Blocked[p.AuthorID] || snap.Muted[p.AuthorID])) {
			return refuse, nil
		}
	}
	ok, err := a.visibleAuthor(ctx, viewer, p.AuthorID, snap)
	if err != nil {
		return Decision{}, err
	}
	if !ok {
		logger.SetRequestField(ctx, "audience", "protected")
		if surface == SurfaceOwnList {
			return Decision{Verdict: Withheld}, nil
		}
		return refuse, nil
	}

	ea := p.EmbeddedAuthor()
	if ea == "" || ea == viewer || ea == p.AuthorID {
		return Decision{Verdict: Show}, nil
	}
	// The block checks keep the exemption for the viewer's own copy; the protected check does not.
	if p.AuthorID != viewer {
		blocked, err := a.blockedBy(ctx, snap, viewer, ea)
		if err != nil {
			return Decision{}, err
		}
		if blocked {
			return refuse, nil
		}
	}
	ok, err = a.visibleAuthor(ctx, viewer, ea, snap)
	if err != nil {
		return Decision{}, err
	}
	if !ok {
		if p.Kind == KindRepost {
			logger.SetRequestField(ctx, "audience", "protected")
			switch {
			case surface == SurfaceOwnProfile && p.AuthorID == viewer:
				// The caller's own REPOST on their own profile: kept, stripped like a PROTECTED embed, so Undo repost
				// has a row to act on (L-2). Block and mute come first and keep today's outcome (dropped). An
				// overflowed blockedBy set cannot prove the author does not block the caller, so it fails closed
				// (embedAllowed is skipped on the own profile); it is checked before blockedBy so no Audience pays a
				// read to drop the row anyway. Only timeline.filterEmbeds passes SurfaceOwnProfile. Another viewer,
				// Home and GetPost keep the D4 refusal.
				if snap.BlockedByOverflow || snap.Blocked[ea] || snap.Muted[ea] {
					return refuse, nil
				}
				blocked, err := a.blockedBy(ctx, snap, viewer, ea)
				if err != nil {
					return Decision{}, err
				}
				if blocked {
					return refuse, nil
				}
				return Decision{Verdict: Show, Embed: postsv1.EmbedViewerState_EMBED_VIEWER_STATE_PROTECTED}, nil
			}
			return refuse, nil
		}
		return Decision{Verdict: Show, Embed: postsv1.EmbedViewerState_EMBED_VIEWER_STATE_PROTECTED}, nil
	}
	if p.AuthorID == viewer {
		return Decision{Verdict: Show}, nil
	}
	return Decision{Verdict: Show, Embed: embedStateFor(snap, ea)}, nil
}

// EmbedState is the embed_viewer_state of p for viewer (the hinter behind GetPost and GetThread): PROTECTED when the
// viewer may not see the copied post's author (checked first: it strips content), else BLOCKED or MUTED from the
// viewer's own lists. A set error fails closed to PROTECTED, so an unknown set never shows a copy.
func (a *Audience) EmbedState(ctx context.Context, viewer string, snap graph.Snapshot, p *Post) postsv1.EmbedViewerState {
	ea := p.EmbeddedAuthor()
	if ea == "" || ea == viewer {
		return postsv1.EmbedViewerState_EMBED_VIEWER_STATE_UNSPECIFIED
	}
	if ea != p.AuthorID {
		if ok, err := a.visibleAuthor(ctx, viewer, ea, snap); err != nil || !ok {
			return postsv1.EmbedViewerState_EMBED_VIEWER_STATE_PROTECTED
		}
	}
	if p.AuthorID == viewer {
		return postsv1.EmbedViewerState_EMBED_VIEWER_STATE_UNSPECIFIED
	}
	return embedStateFor(snap, ea)
}

// ProtectedAuthor reports whether author is in the set, for the computed wire visibility. Best effort: with no
// loader or an unknown set it reports false, because the value is informational for a viewer Decide already admitted.
// following is the viewer's follow state toward author from the snapshot the path already holds. For the viewer's own
// and a followed author (the rows Decide never asks the set about) it answers from the loader's cached copy when one is
// fresh (identity.ProtectedAuthorsCached: no refresh, no log), so a Home page makes no Current call; with no fresh copy
// it asks Current like any other row, so the wire value never changes. A set outage logs one ERROR per request
// (the loader's fallback), WARN after that (L-4).
func (a *Audience) ProtectedAuthor(ctx context.Context, viewer, author string, following bool) bool {
	protected, _ := a.ProtectedStatus(ctx, viewer, author, following)
	return protected
}

// ProtectedStatus is ProtectedAuthor with the outage made visible: known is false when the set could not be read (no
// fresh copy and Current failed), and protected is then false. It makes the same loader calls as ProtectedAuthor, so
// a row asks once and feeds both the wire visibility (protected, best effort) and the view count rule
// (ApplyPublicViews, which needs known: an unknown state never shows another viewer a count). With no loader wired
// nobody is protected, which is known.
func (a *Audience) ProtectedStatus(ctx context.Context, viewer, author string, following bool) (protected, known bool) {
	if !a.Enabled() {
		return false, true
	}
	if author == viewer || following {
		if c, ok := a.authors.(identity.ProtectedAuthorsCached); ok {
			if set, fresh := c.Cached(); fresh {
				return set.Has(author), true
			}
		}
	}
	set, err := a.set(ctx)
	if err != nil {
		return false, false
	}
	return set != nil && set.Has(author), true
}

// RefuseShare is the D5 write rule for RepostPost and CreatePost(quote_of_post_id): p is the post the caller may
// already see (Viewable passed). A private community's post is never shared, by anyone, its author included (a copy would
// carry it out of the community): FAILED_PRECONDITION COMMUNITY_STATE reason=private_community. A protected author's post
// can be shared only by that author; an approved caller gets FAILED_PRECONDITION PROTECTED_ACCOUNT and nothing is
// written. A set error is UNAVAILABLE.
func (a *Audience) RefuseShare(ctx context.Context, caller string, p *Post) error {
	if p.HeldByCommunity() { // never shared, by anyone: approval decides whether it reaches the community at all
		logger.SetRequestField(ctx, fieldAudience, "community_pending")
		return ErrCommunityPendingShare()
	}
	if p.PrivateCommunityID != "" {
		logger.SetRequestField(ctx, fieldAudience, "private_community")
		return ErrPrivateCommunityShare()
	}
	if !a.Enabled() || p.AuthorID == caller {
		return nil
	}
	set, err := a.set(ctx)
	if err != nil {
		return setUnavailable(ctx, err)
	}
	if set != nil && set.Has(p.AuthorID) {
		logger.SetRequestField(ctx, "audience", "protected")
		return apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_PROTECTED_ACCOUNT,
			"this account's posts are protected")
	}
	return nil
}

// ErrPrivateCommunityShare is the refusal to repost, quote or share a private community's post: FAILED_PRECONDITION +
// COMMUNITY_STATE, metadata["reason"] = "private_community" (communities.proto).
func ErrPrivateCommunityShare() *apierr.Error {
	return apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_COMMUNITY_STATE, "posts in a private community cannot be shared").
		WithMeta("reason", "private_community")
}

// ErrCommunityPendingShare is the refusal to repost, quote, share or reply to a post that waits for (or was declined by) its community's
// post approval: FAILED_PRECONDITION + COMMUNITY_STATE, metadata["reason"] = "post_pending".
func ErrCommunityPendingShare() *apierr.Error {
	return apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_COMMUNITY_STATE, "this post is waiting for approval").
		WithMeta("reason", "post_pending")
}

func setUnavailable(ctx context.Context, err error) error {
	logger.SetRequestField(ctx, "audience", "set_unavailable")
	return apierr.New(connect.CodeUnavailable, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "temporarily busy, please retry").
		WithCause(fmt.Errorf("posts: protected set: %w", err))
}

// ApplyEmbedState is the one place the embed state meets the wire view. It sets embed_viewer_state and, for
// PROTECTED, empties the copy: text, media (urls, thumbs, alt text, sizes), the labels and the
// timestamp (EmbeddedPost carries no hashtags or mentions), keeping only post_id and the author snapshot. Every surface that calls it inherits the strip.
func ApplyEmbedState(v *postsv1.PostView, st postsv1.EmbedViewerState) {
	v.EmbedViewerState = st
	if st == postsv1.EmbedViewerState_EMBED_VIEWER_STATE_PROTECTED && v.GetPost().GetKind() == postsv1.PostKind_POST_KIND_REPOST {
		// The only PROTECTED REPOST that reaches a view is the caller's own on their own profile (L-2; every other
		// surface drops it). The reply hint is computed from the protected original's policy, so it must not leave the
		// server (one bit of P's post): UNKNOWN. The caller did repost it, so Undo repost acts on it even when the capped
		// userLikes list no longer holds the id.
		v.ViewerReplyPermission = postsv1.ReplyPermission_REPLY_PERMISSION_UNKNOWN
		v.RepostedByViewer = true
	}
	if st != postsv1.EmbedViewerState_EMBED_VIEWER_STATE_PROTECTED || v.GetPost().GetEmbedded() == nil {
		return
	}
	e := v.Post.Embedded
	v.Post.Embedded = &postsv1.EmbeddedPost{PostId: e.PostId, Unavailable: e.Unavailable, Author: e.Author}
}

// ApplyWithheld turns v into the owner's placeholder row : the post keeps only its id, kind
// and author snapshot, and every other field of the view is cleared (text, media, labels, hashtags, mentions, counts,
// reply fields, visibility, embed, timestamp, embed state, reply permission, poll choice). The viewer's liked, reposted and
// bookmarked flags are left to the caller, which knows which list the row is in. The only place this strip happens.
func ApplyWithheld(v *postsv1.PostView) {
	if v.GetPost() == nil {
		return
	}
	v.Post = &postsv1.Post{PostId: v.Post.PostId, Kind: v.Post.Kind, Author: v.Post.Author}
	v.EmbedViewerState = postsv1.EmbedViewerState_EMBED_VIEWER_STATE_UNSPECIFIED
	v.ViewerPollChoice = 0 // the placeholder carries no poll, so no choice either
	v.ViewerPollVoteBlocked = false
	v.ViewerReplyPermission = postsv1.ReplyPermission_REPLY_PERMISSION_UNSPECIFIED
	v.Withheld = true
}

// ApplyWireVisibility sets the computed Post.visibility: FOLLOWERS while the author is protected (D2). Stored docs
// stay PUBLIC.
func ApplyWireVisibility(v *postsv1.PostView, protectedAuthor bool) {
	if protectedAuthor && v.GetPost() != nil {
		v.Post.Visibility = postsv1.Visibility_VISIBILITY_FOLLOWERS
	}
}

// Audience returns the service's Audience, for the owner-only lists of other modules that decide rows through the
// same predicate (engagement ListBookmarks and ListLikedPosts).
func (s *service) Audience() *Audience { return s.aud }

// AudienceOf returns the Audience of a posts Service built by New, or nil for any other implementation (a test fake).
func AudienceOf(svc Service) *Audience {
	if h, ok := svc.(interface{ Audience() *Audience }); ok {
		return h.Audience()
	}
	return nil
}

// NewSnapshotAudience builds an Audience for a read path that already holds the viewer's graph snapshot and must not
// spend a read on a block check (the timelines). The block test is the snapshot's blockedBy set alone: a caller
// whose blockedBy set overflowed is handled by the caller's own fail-closed rule (timeline.embedAllowed), not here. A
// nil loader means nobody is protected. The protected rule itself is still CanSee, written once on identity.ProtectedSet.
func NewSnapshotAudience(a identity.ProtectedAuthors) *Audience {
	return newAudience(a, func(_ context.Context, snap graph.Snapshot, _, other string) (bool, error) {
		return snap.BlockedBy[other], nil
	})
}

// VisibleAuthor reports whether viewer may see posts by author (CanSee), asking the loader only when the author is
// neither the viewer nor followed. The loader is detached and instance-cached. A set error is UNAVAILABLE:
// never read it as "visible".
func (a *Audience) VisibleAuthor(ctx context.Context, viewer, author string, snap graph.Snapshot) (bool, error) {
	return a.visibleAuthor(ctx, viewer, author, snap)
}
