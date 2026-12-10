package posts

import (
	"context"
	"fmt"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	storiesv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/stories/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// StoryFlagName is the wire name of FEATURE_FULL_STORY (stories.FlagName is the same string). The read side only needs
// it not globally off: the kill switch strips Post.story from every surface.
const StoryFlagName = "full_story"

// StorySummary is the lightweight story a post carries (dzeroth.stories.v1.StorySummary): no nodes, ever.
type StorySummary struct {
	StoryID            string
	Title              string
	Status             storiesv1.StoryStatus
	Type               storiesv1.StoryType
	PublishedNodeCount int32
	IsMisleading       bool
}

// StorySummaries is the seam to the stories module (stories.NewSummaries; posts imports no other module). One batch read
// of story docs per page; an absent id is a story that does not exist. A nil StorySummaries renders no story.
type StorySummaries interface {
	Summaries(ctx context.Context, storyIDs []string) (map[string]StorySummary, error)
}

// StoryLinker is the staging seam the stories module uses to link a post to a story inside its own transaction (posts
// appends, stories commits). *FirestoreRepo implements it.
type StoryLinker interface {
	// ReadStoryLink reads posts/{id} in tx (a read, so it must come before every write of the transaction) and answers
	// the post's kind and story id ("" for none). ErrNotFound when the post is gone.
	ReadStoryLink(tx *firestore.Transaction, postID string) (kind Kind, storyID string, err error)
	// StageStoryLink appends the Update of posts/{id}.storyId; the Update carries the implicit Exists precondition, so a
	// post deleted in between fails the commit with NotFound.
	StageStoryLink(b store.Batch, postID, storyID string)
}

var _ StoryLinker = (*FirestoreRepo)(nil)

// ReadStoryLink implements StoryLinker.
func (r *FirestoreRepo) ReadStoryLink(tx *firestore.Transaction, postID string) (Kind, string, error) {
	snap, err := tx.Get(r.ref(postID))
	switch {
	case status.Code(err) == codes.NotFound:
		return "", "", ErrNotFound
	case err != nil:
		return "", "", fmt.Errorf("posts: read story link: %w", err)
	}
	var d struct {
		Kind    string `firestore:"kind"`
		StoryID string `firestore:"storyId"`
	}
	if err = snap.DataTo(&d); err != nil {
		return "", "", fmt.Errorf("posts: decode story link: %w", err)
	}
	return Kind(d.Kind), d.StoryID, nil
}

// StageStoryLink implements StoryLinker.
func (r *FirestoreRepo) StageStoryLink(b store.Batch, postID, storyID string) {
	b.Update(r.ref(postID), []firestore.Update{{Path: "storyId", Value: storyID}})
}

// WithStories returns v plus the story summaries hydrated for this response (read-only afterwards). v itself is not
// changed.
func (v ViewerSet) WithStories(summaries map[string]StorySummary) ViewerSet {
	v.stories = summaries
	return v
}

// WithStoriesGloballyOff returns v marked so that ToView carries no Post.story (FEATURE_FULL_STORY is off for everyone:
// the kill switch).
func (v ViewerSet) WithStoriesGloballyOff() ViewerSet {
	v.storiesOff = true
	return v
}

// storyToProto is the one place a Post.story is built: only from this response's Summaries batch, only for a story with
// at least one PUBLISHED node (a post whose context is still in review renders nothing) or a SCAM_WARNING story (the red
// pill shows before any context is published), never on a REPOST row (the pill is on the original) and never while the
// kill switch is on.
func storyToProto(p *Post, vs ViewerSet) *storiesv1.StorySummary {
	if p.StoryID == "" || vs.storiesOff || p.Kind == KindRepost {
		return nil
	}
	s, ok := vs.stories[p.StoryID]
	if !ok || (s.PublishedNodeCount <= 0 && s.Status != storiesv1.StoryStatus_STORY_STATUS_SCAM_WARNING) {
		return nil
	}
	return &storiesv1.StorySummary{
		StoryId: s.StoryID, Title: s.Title, Status: s.Status, StoryType: s.Type,
		PublishedNodeCount: s.PublishedNodeCount, IsMisleading: s.IsMisleading,
	}
}

// storyIDsOf is the deduplicated story ids of the posts that can carry a pill (never a REPOST row).
func storyIDsOf(ps []*Post) []string {
	var ids []string
	seen := map[string]bool{}
	for _, p := range ps {
		if p != nil && p.StoryID != "" && p.Kind != KindRepost && !seen[p.StoryID] {
			seen[p.StoryID] = true
			ids = append(ids, p.StoryID)
		}
	}
	return ids
}

// HydrateStories adds the story summaries of ps to vs: nothing when FEATURE_FULL_STORY is globally off (the marker
// strips the field), no read when no post of the page has a story (the common case: a feed of posts nobody added
// context to costs nothing), else one batch Summaries call for the whole page (deduplicated, bounded by the page: no
// N+1). A nil seam or a failed read renders no pill (fail closed, logged without ids).
func HydrateStories(ctx context.Context, fc FlagChecker, summaries StorySummaries, vs ViewerSet, ps ...*Post) ViewerSet {
	if fc == nil {
		return vs.WithStoriesGloballyOff()
	}
	if g, ok := fc.(GloballyOffChecker); ok && g.GloballyOff(StoryFlagName) {
		return vs.WithStoriesGloballyOff()
	}
	ids := storyIDsOf(ps)
	if len(ids) == 0 || summaries == nil {
		return vs
	}
	got, err := summaries.Summaries(ctx, ids)
	if err != nil { // never fatal: the posts render without a pill
		logger.SetRequestField(ctx, "story_summaries_failed", true)
		return vs
	}
	return vs.WithStories(got)
}

// MisleadingStories answers which of the stories of ps an operator marked misleading (Explore leaves those posts out of
// its non-follower sources). One batch read, nil without stories; the caller decides what a failed read means.
func MisleadingStories(ctx context.Context, summaries StorySummaries, ps ...*Post) (map[string]bool, error) {
	ids := storyIDsOf(ps)
	if len(ids) == 0 || summaries == nil {
		return nil, nil
	}
	got, err := summaries.Summaries(ctx, ids)
	if err != nil {
		return nil, err
	}
	out := map[string]bool{}
	for id, s := range got {
		if s.IsMisleading || s.Status == storiesv1.StoryStatus_STORY_STATUS_SCAM_WARNING {
			out[id] = true
		}
	}
	return out, nil
}
