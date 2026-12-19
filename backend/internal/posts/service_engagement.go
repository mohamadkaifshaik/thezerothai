// service_engagement.go is posts' side of engagement: the quote path of CreatePost, the release of
// a deleted REPOST/QUOTE's counters, and the Engagement seam the engagement module consumes.
package posts

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/graph"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ids"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

var _ Engagement = (*service)(nil)

// SetRepostLinks binds engagement's RepostLinks after both modules are built (they depend on each other:
// engagement needs posts.Engagement, DeletePost needs RepostLinks). Call once, synchronously, before
// ListenAndServe. Dependants of Service reach it by type assertion, like identity's SetDirectory.
func (s *service) SetRepostLinks(l RepostLinks) { s.links = l }

// Viewable implements Engagement.
func (s *service) Viewable(ctx context.Context, callerUID, postID string) (*Post, error) {
	return s.viewable(ctx, callerUID, postID)
}

// ViewableMany implements Engagement: the batch is warmed first (one GetMany for the posts not cached, one Directory
// batch for their authors and embedded authors), then each id goes through the one viewable predicate, which now finds
// everything in the instance caches. A refusal of one id never fails the batch; any other error does.
func (s *service) ViewableMany(ctx context.Context, callerUID string, postIDs []string) (map[string]*Post, error) {
	out := make(map[string]*Post, len(postIDs))
	if len(postIDs) == 0 {
		return out, nil
	}
	if len(postIDs) > MaxGetMany {
		return nil, fmt.Errorf("posts: viewable many: %d ids, at most %d", len(postIDs), MaxGetMany)
	}
	got, err := s.GetMany(ctx, postIDs)
	if err != nil {
		return nil, logger.RedactErr(fmt.Errorf("posts: viewable many: load posts: %w", err), callerUID)
	}
	rows := make([]*Post, 0, len(got))
	for _, p := range got {
		rows = append(rows, p)
	}
	if _, err := ResolveActiveAuthors(ctx, s.directory, "", rows); err != nil {
		return nil, logger.RedactErr(fmt.Errorf("posts: viewable many: load authors: %w", err), callerUID)
	}
	var snap *graph.Snapshot
	for _, id := range postIDs {
		if _, ok := got[id]; !ok {
			continue // missing: absent, no second read
		}
		p, err := s.viewable(ctx, callerUID, id)
		if errors.Is(err, ErrNotFound) {
			continue
		}
		if err != nil {
			return nil, err
		}
		if p.Kind == KindRepost {
			continue
		}
		// GetPost shows a post whose author (or QUOTE's embedded author) the caller blocked; a card does not, nor may the
		// caller send it (a block either way, design D2). The snapshot is the one viewable just read (cached), loaded at
		// most once per batch.
		if ea := p.EmbeddedAuthor(); p.AuthorID != callerUID || (ea != "" && ea != callerUID) {
			if snap == nil {
				got, err := s.graph.Snapshot(ctx, callerUID)
				if err != nil {
					return nil, logger.RedactErr(fmt.Errorf("posts: viewable many: load caller graph: %w", err), callerUID)
				}
				snap = &got
			}
			if callerBlocked(*snap, callerUID, p) {
				continue
			}
		}
		out[id] = p
	}
	return out, nil
}

// CountsChanged implements Engagement.
func (s *service) CountsChanged(postID string, likeDelta, repostDelta int64) {
	s.cache.AdjustCounts(postID, likeDelta, repostDelta, 0)
}

// SharesChanged implements Engagement.
func (s *service) SharesChanged(postID string, delta int64) {
	s.cache.AdjustShares(postID, delta)
}

// PollVoted implements Engagement.
func (s *service) PollVoted(postID string, choice int) *Post {
	return s.cache.AdjustPoll(postID, choice)
}

// PollVoteChanged implements Engagement.
func (s *service) PollVoteChanged(postID string, from, to int) *Post {
	return s.cache.AdjustPollChange(postID, from, to)
}

// RepostCreated implements Engagement.
func (s *service) RepostCreated(p *Post) {
	s.cache.SetPost(p)
	s.cache.PrependOwn(p)
	s.directory.Forget(p.AuthorID) // users.postsCount changed by a blind increment
}

// RepostRemoved implements Engagement.
func (s *service) RepostRemoved(authorID, repostID string) {
	s.cache.RemoveOwn(authorID, repostID)
	s.directory.Forget(authorID)
}

// viewableResolved is the one REPOST resolver (for quotes, D17 for replies and GetThread): it returns
// the post by the viewable rules and, when that post is a REPOST, its original by the same rules. The REPOST's own
// counters are never touched. A REPOST without an original id is treated as gone. Errors are those of viewable
// (ErrNotFound for every refusal).
func (s *service) viewableResolved(ctx context.Context, uid, id string) (*Post, error) {
	p, err := s.viewable(ctx, uid, id)
	if err != nil || p.Kind != KindRepost {
		return p, err
	}
	if p.RepostOfID == "" {
		return nil, ErrNotFound
	}
	return s.viewable(ctx, uid, p.RepostOfID)
}

// resolveTarget is viewableResolved for CreatePost: the one NOT_FOUND "post not found" answer for every refusal.
func (s *service) resolveTarget(ctx context.Context, uid, id string) (*Post, error) {
	p, err := s.viewableResolved(ctx, uid, id)
	if errors.Is(err, ErrNotFound) {
		return nil, s.notFound(ctx)
	}
	return p, err
}

// quoteTarget resolves and validates a quote target for CreatePost: the id shape, then the GetPost visibility
// rules. A REPOST target resolves to the original (D4) and is checked with the same rules. Every refusal is the
// one NOT_FOUND "post not found" answer. The embedded-author
// check reuses the same caller snapshot; the caller's own copy is exempt.
func (s *service) quoteTarget(ctx context.Context, uid, id string) (*Post, error) {
	if !ids.ValidPostID(id) {
		return nil, apierr.Validation("quote_of_post_id", "quote_of_post_id must be a 19-digit post id")
	}
	q, err := s.resolveTarget(ctx, uid, id)
	if err != nil {
		return nil, err
	}
	// An approved caller may not quote a protected author's post (PROTECTED_ACCOUNT, nothing written).
	if err := s.aud.RefuseShare(ctx, uid, q); err != nil {
		return nil, err
	}
	return q, nil
}

// applyQuote turns a root-post draft into a QUOTE of q: kind, the quote link, the frozen snapshot of q and the
// top-level embedded author id. q's quoteCount increment rides in the CreatePost transaction.
func applyQuote(p *CreateParams, q *Post) {
	p.QuoteID = q.ID
	p.QuotedQuoteCount = q.QuoteCount // the hot decision of the quoteCount write (q is already read)
	p.Draft.Kind = KindQuote
	p.Draft.QuoteOfID = q.ID
	p.Draft.EmbeddedAuthorID = q.Author.UserID
	p.Draft.Embedded = snapshotOf(q)
}

// snapshotOf is the one-level frozen copy of q a quote or repost embeds.
func snapshotOf(q *Post) *Embedded {
	media := make([]MediaRef, len(q.Media))
	copy(media, q.Media)
	if len(media) == 0 {
		media = nil
	}
	return &Embedded{PostID: q.ID, Author: q.Author, Text: q.Text, Media: media, CreatedAt: q.CreatedAt,
		PaidPartnership: q.PaidPartnership, MadeWithAI: q.MadeWithAI, ContentLabel: q.ContentLabel, ReplyPolicy: q.ReplyPolicy, Poll: q.Poll.frozen(), Article: cloneArticle(q.Article),
		StoryID: q.StoryID}
}

// NewRepostPost builds the REPOST post doc engagement writes for uid reposting original (D5): a root post
// (isReply=false) of kind REPOST with its own id and createdAt, an embedded snapshot and no text. The caller
// draws the id inside its transaction attempt.
func NewRepostPost(id string, createdAt time.Time, author AuthorSnapshot, version int64, original *Post) *Post {
	return &Post{
		ID: id, AuthorID: author.UserID, Author: author, Kind: KindRepost,
		ConversationID: id, RepostOfID: original.ID, Embedded: snapshotOf(original), EmbeddedAuthorID: original.Author.UserID,
		Hashtags: []string{}, Visibility: VisibilityPublic, SnapshotVersion: version, CreatedAt: createdAt,
	}
}

// releaseEngagement runs after a successful DeletePost: it releases the counters the deleted post held on the
// post it copied. A REPOST releases repostCount and userLikes through RepostLinks (the reposts doc was deleted in
// the same batch); a QUOTE releases the quoted post's quoteCount, like a reply releases replyCount. Best effort:
// a failure leaves a count one too high, which is cosmetic, and is logged (no ids).
func (s *service) releaseEngagement(ctx context.Context, p *Post) {
	switch {
	case p.Kind == KindRepost && p.RepostOfID != "":
		s.cache.AdjustCounts(p.RepostOfID, 0, -1, 0)
		if s.links == nil {
			return
		}
		if err := s.links.Released(ctx, p.RepostOfID, p.AuthorID); err != nil {
			slog.WarnContext(ctx, "posts_repost_release_failed", "error", logger.RedactErr(err, p.AuthorID).Error())
		}
	case p.Kind == KindQuote && p.QuoteOfID != "":
		// Durable like releaseParent: staged in the delete batch, finished by the post_delete job after a failure here.
		var err error
		if cr, ok := s.repo.(counterReleaser); ok {
			_, err = cr.releaseCounter(ctx, p.ID, releaseQuote, p.QuoteOfID, p.EmbeddedAuthorID, p.AuthorID)
		} else {
			err = s.repo.AddQuoteCount(ctx, p.QuoteOfID, -1, p.EmbeddedAuthorID, p.AuthorID)
		}
		if err != nil {
			slog.WarnContext(ctx, "posts_quote_count_release_failed", "error", logger.RedactErr(err, p.AuthorID).Error())
		}
		s.cache.AdjustCounts(p.QuoteOfID, 0, 0, -1)
	}
}

// RefuseShare implements Engagement.
func (s *service) RefuseShare(ctx context.Context, callerUID string, p *Post) error {
	return s.aud.RefuseShare(ctx, callerUID, p)
}

// callerBlocked reports whether the caller blocked the post's author or, for a QUOTE, its embedded author (never the
// caller's own post or copy): the half of "a block either way" the GetPost rules leave to the lists.
func callerBlocked(snap graph.Snapshot, callerUID string, p *Post) bool {
	if p.AuthorID != callerUID && snap.Blocked[p.AuthorID] {
		return true
	}
	ea := p.EmbeddedAuthor()
	return ea != "" && ea != callerUID && snap.Blocked[ea]
}
