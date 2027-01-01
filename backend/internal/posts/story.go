package posts

import (
	"context"
	"fmt"
	"net/http"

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

// StorySummary is the lightweight story a post carries (dzeroth.stories.v1.StorySummary): one note at most, its lead.
type StorySummary struct {
	StoryID            string
	Title              string
	Status             storiesv1.StoryStatus
	Type               storiesv1.StoryType
	PublishedNodeCount int32
	PendingNodeCount   int32
	IsMisleading       bool
	// Lead is the published note shown under the post; nil for none.
	Lead *StoryLead
}

// StoryLead is dzeroth.stories.v1.LeadNote.
type StoryLead struct {
	NodeID, Summary, SourceDomain, AnswerPostID string
	Reason                                      storiesv1.StoryReason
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

// StoryAnswers lets a quote be the full story of the post it quotes (CreatePostRequest.full_story_reason). The stories
// module implements it; posts never learns what a story is.
type StoryAnswers interface {
	// PrepareAnswer refuses an answer that could not join the story, before anything is written. The refusal counts only
	// for a new post: a replay of one that was created answers with that post.
	PrepareAnswer(ctx context.Context, a StoryAnswer) (StoryJoin, error)
}

// StoryAnswer is a quote about to be created.
type StoryAnswer struct {
	UserID   string
	Original *Post
	Text     string
	Reason   storiesv1.StoryReason
	// AuthorProtected is the caller's account protecting its posts.
	AuthorProtected bool
	// Header is the request's, for the network the answer comes from (only a keyed hash of it is kept).
	Header http.Header
}

// StoryJoin is a prepared answer.
type StoryJoin interface {
	// Stage makes the join durable in the batch that creates postID. It may run once per attempt of the transaction.
	Stage(b store.Batch, postID string) error
	// Join adds the created post to the story. It never fails the post: what it cannot do now, the outbox does later.
	Join(ctx context.Context, postID string)
}

// SetStoryAnswers wires the stories module (apiserver); without it a full_story_reason is FEATURE_DISABLED.
func (s *service) SetStoryAnswers(a StoryAnswers) { s.answers = a }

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

// StageScamRelink appends the Update that moves posts/{id} into a SCAM_WARNING story when it already belongs to
// another story (stories.Operator.BackfillScam): the scam warning wins, and the story it replaces is kept in
// storyIdBeforeScam so an operator can put it back. The Update carries the implicit Exists precondition.
func (r *FirestoreRepo) StageScamRelink(b store.Batch, postID, storyID, previous string) {
	b.Update(r.ref(postID), []firestore.Update{{Path: "storyId", Value: storyID}, {Path: "storyIdBeforeScam", Value: previous}})
}

// MaxCopiesPerPost bounds how many reposts and how many quotes of one post RepostAndQuoteIDs answers.
const MaxCopiesPerPost = 500

// RepostAndQuoteIDs answers the ids of the reposts (repostOfId) and quotes (quoteOfId) of postID, at most
// MaxCopiesPerPost of each, oldest id first. Two equality queries over automatic single-field indexes.
func (r *FirestoreRepo) RepostAndQuoteIDs(ctx context.Context, postID string) ([]string, error) {
	var out []string
	for _, field := range []string{"repostOfId", "quoteOfId"} {
		docs, err := r.client.Collection(postsCollection).Where(field, "==", postID).
			OrderBy(firestore.DocumentID, firestore.Asc).Limit(MaxCopiesPerPost).Select().Documents(ctx).GetAll()
		if err != nil {
			return nil, fmt.Errorf("posts: copies of a post: %w", err)
		}
		for _, d := range docs {
			out = append(out, d.Ref.ID)
		}
	}
	return out, nil
}

// StageEmbeddedStory appends the Update of posts/{id}.embedded.storyId: a repost or quote made before its original was
// linked to a SCAM_WARNING story shows the warning on its embed too (the embed's story is otherwise frozen at copy time).
func (r *FirestoreRepo) StageEmbeddedStory(b store.Batch, postID, storyID string) {
	b.Update(r.ref(postID), []firestore.Update{{Path: "embedded.storyId", Value: storyID}})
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

// storyToProto is the one place a Post.story is built: only from this response's Summaries batch, never on a REPOST
// row (the row reads EmbeddedPost.story) and never while the kill switch is on. It is set for any story the post
// belongs to, so the client can offer the post's story from its menu; the client draws the pill only for a story with a
// PUBLISHED node or a SCAM_WARNING one.
func storyToProto(p *Post, vs ViewerSet) *storiesv1.StorySummary {
	if p.Kind == KindRepost {
		return nil
	}
	return summaryProto(p.StoryID, vs)
}

// summaryProto is the wire summary of storyID from this response's batch (nil for none, an unknown story or the kill
// switch). An unpublished story (no PUBLISHED node, not SCAM_WARNING) goes without its title: a title is shown only once
// the community has published context under it, so an unreviewed title can never ride on a post.
func summaryProto(storyID string, vs ViewerSet) *storiesv1.StorySummary {
	if storyID == "" || vs.storiesOff {
		return nil
	}
	s, ok := vs.stories[storyID]
	if !ok {
		return nil
	}
	out := &storiesv1.StorySummary{
		StoryId: s.StoryID, Title: s.Title, Status: s.Status, StoryType: s.Type,
		PublishedNodeCount: s.PublishedNodeCount, PendingNodeCount: s.PendingNodeCount, IsMisleading: s.IsMisleading,
	}
	if s.PublishedNodeCount <= 0 && s.Status != storiesv1.StoryStatus_STORY_STATUS_SCAM_WARNING {
		out.Title = ""
	}
	if l := s.Lead; l != nil {
		out.LeadNote = &storiesv1.LeadNote{NodeId: l.NodeID, Summary: l.Summary, SourceDomain: l.SourceDomain, Reason: l.Reason, AnswerPostId: l.AnswerPostID}
	}
	return out
}

// storyIDsOf is the deduplicated story ids the posts carry: their own (never a REPOST row's own) and their embeds'.
func storyIDsOf(ps []*Post) []string {
	var ids []string
	seen := map[string]bool{}
	add := func(id string) {
		if id != "" && !seen[id] {
			seen[id] = true
			ids = append(ids, id)
		}
	}
	for _, p := range ps {
		if p == nil {
			continue
		}
		if p.Kind != KindRepost {
			add(p.StoryID)
		}
		if e := p.Embedded; e != nil && !e.Unavailable {
			add(e.StoryID)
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

// MisleadingStories answers which of the stories of ps (their own and their embeds') an operator marked misleading
// (Explore leaves those posts, and copies of them, out of its non-follower sources). One batch read, nil without stories; the caller decides what a failed read means.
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

// PostIDsWithLinkKeys implements stories.ScamPostFinder: the ids of posts whose linkKeys contain any of keys (at most 30,
// one array-contains-any over the automatic single-field index), in id order after the id after, at most limit.
func (r *FirestoreRepo) PostIDsWithLinkKeys(ctx context.Context, keys []string, after string, limit int) ([]string, error) {
	if len(keys) == 0 {
		return nil, nil
	}
	q := r.client.Collection(postsCollection).Where("linkKeys", "array-contains-any", keys).OrderBy(firestore.DocumentID, firestore.Asc).Limit(limit)
	if after != "" {
		q = q.StartAfter(after)
	}
	docs, err := q.Select().Documents(ctx).GetAll()
	if err != nil {
		return nil, fmt.Errorf("posts: posts with link keys: %w", err)
	}
	out := make([]string, len(docs))
	for i, d := range docs {
		out[i] = d.Ref.ID
	}
	return out, nil
}
