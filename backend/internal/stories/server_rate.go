package stories

import (
	"context"
	"errors"

	"connectrpc.com/connect"
	"golang.org/x/sync/errgroup"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	sv "github.com/dzeroth/dzeroth/backend/gen/dzeroth/stories/v1"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ids"
)

// The size of a page of notes to rate. Each note costs the read of its post (cached), so a page stays small; rateScan is
// how many notes in review one page looks through to fill itself.
const (
	defaultNotesToRate = 20
	maxNotesToRate     = 30
	rateScan           = 60
	ratePostReads      = 8
)

// ListNotesToRate implements StoryService.ListNotesToRate. The page token is the id of the last note looked at, which the
// caller may not see named otherwise: an id says nothing, and the next page is filtered the same way.
func (s *Server) ListNotesToRate(ctx context.Context, req *connect.Request[sv.ListNotesToRateRequest]) (*connect.Response[sv.ListNotesToRateResponse], error) {
	uid, err := s.guard(ctx)
	if err != nil {
		return nil, err
	}
	size := int(req.Msg.GetPageSize())
	if size <= 0 {
		size = defaultNotesToRate
	}
	size = min(size, maxNotesToRate)
	before := req.Msg.GetPageToken()
	if before != "" && !ids.ValidPostID(before) {
		return nil, apierr.Validation("page_token", "page_token is not valid")
	}
	out := &sv.ListNotesToRateResponse{}
	if !s.canRate(ctx, uid) {
		return connect.NewResponse(out), nil
	}
	nodes, err := s.repo.pending(ctx, before, rateScan)
	if err != nil {
		return nil, err
	}
	nodeIDs, storyIDs := make([]string, len(nodes)), make([]string, len(nodes))
	for i, n := range nodes {
		nodeIDs[i], storyIDs[i] = n.ID, n.StoryID
	}
	mine, err := s.repo.votes(ctx, uid, nodeIDs)
	if err != nil {
		return nil, err
	}
	stories, err := s.repo.summaries(ctx, storyIDs)
	if err != nil {
		return nil, err
	}
	open := make([]*nodeDoc, 0, len(nodes))
	for _, n := range nodes {
		// A scam warning takes no ratings: its notes are never published.
		if st := stories[n.StoryID]; n.AuthorID == uid || mine[n.ID] != nil || st == nil || st.Status == storyScam {
			continue
		}
		open = append(open, n)
	}
	// The posts a page at a time: one the caller may not see (gone, a block, a private account) drops its note.
	next := 0
	for next < len(open) && len(out.Notes) < size {
		chunk := open[next:min(next+size-len(out.Notes), len(open))]
		next += len(chunk)
		found, err := s.postsOf(ctx, uid, chunk)
		if err != nil {
			return nil, err
		}
		for i, n := range chunk {
			if p := found[i]; p != nil {
				out.Notes = append(out.Notes, &sv.NoteToRate{
					Node: nodeToWire(n, nil, uid), StoryId: n.StoryID, PostId: n.PostID,
					PostAuthor: &commonv1.AuthorSnapshot{
						UserId: p.Author.UserID, Handle: p.Author.Handle, DisplayName: p.Author.DisplayName,
						AvatarUrl: p.Author.AvatarURL, Verified: p.Author.Verified,
					},
					PostText: p.Text, PostMediaCount: clampInt32(int64(len(p.Media))),
				})
			}
		}
	}
	switch {
	case next < len(open):
		out.NextPageToken = open[next-1].ID
	case len(nodes) == rateScan:
		out.NextPageToken = nodes[len(nodes)-1].ID
	}
	return connect.NewResponse(out), nil
}

// postsOf is the post of each of ns as uid sees it, nil where they may not, or may not see the post that is the note.
func (s *Server) postsOf(ctx context.Context, uid string, ns []*nodeDoc) ([]*posts.Post, error) {
	out := make([]*posts.Post, len(ns))
	g, ctx := errgroup.WithContext(ctx)
	g.SetLimit(ratePostReads)
	for i, n := range ns {
		g.Go(func() error {
			p, err := s.visible(ctx, uid, n.PostID)
			if err != nil || p == nil {
				return err
			}
			if n.isAnswer() {
				if answer, err := s.visible(ctx, uid, n.AnswerPostID); err != nil || answer == nil {
					return err
				}
			}
			out[i] = p
			return nil
		})
	}
	return out, g.Wait()
}

// visible is a post as uid sees it, nil where they may not.
func (s *Server) visible(ctx context.Context, uid, postID string) (*posts.Post, error) {
	p, err := s.audience.GetForViewer(ctx, uid, postID)
	if err != nil && (errors.Is(err, posts.ErrNotFound) || apierr.ToConnect(err).Code() == connect.CodeNotFound) {
		return nil, nil
	}
	return p, err
}
