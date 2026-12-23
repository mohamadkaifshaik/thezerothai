// service_thread.go is the replies slice: the reply path of
// CreatePost (parent resolution), the parent's replyCount release on delete, and GetThread.
//
// Pull model: a reply is an ordinary posts doc with isReply = true. It is never written to, nor
// fanned out to, any timeline: the Home and Posts-tab queries filter isReply == false, and the Replies tab is
// the author query without that filter.
package posts

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"strconv"
	"strings"
	"sync"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	postsv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/posts/v1"
	"github.com/dzeroth/dzeroth/backend/internal/graph"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/cursor"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/idempotency"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ids"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/limits"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/mw"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/snowflake"
)

// Thread page sizes: the first page is small; the cap is the query-limit rule (<= 50).
const (
	ThreadDefaultPageSize     = 10
	ThreadMaxPageSize         = 30
	AuthorThreadMaxParts      = 25
	SubRepliesDefaultPageSize = 15
)

// Request-log fields for GetThread (counts only, never ids).
const (
	fieldThreadReturned = "thread_replies_returned"
	fieldThreadDropped  = "thread_replies_dropped"
	fieldThreadContext  = "thread_context_unavailable"
	outcomeThread       = "thread"
)

// ThreadInput is the GetThread request at the domain layer.
type ThreadInput struct {
	PostID    string
	PageSize  int32
	PageToken string
	Sort      postsv1.ReplySort
	// IncludeHiddenByAuthor defaults to true when TransparentRepliesEnabled is true (so clients render collapsed
	// "Hidden by author" rows without an extra round-trip, and old clients omitting the field safely receive rows
	// without leaking private data). Explicit false omits author-hidden replies.
	IncludeHiddenByAuthor     *bool
	TransparentRepliesEnabled bool
}

// Thread is the GetThread result. Parent/Root are nil when the focal post is a root, or when the context post
// is unavailable (then the matching *Unavailable flag is true and the client renders a tombstone).
type Thread struct {
	Focal             *Post
	Parent            *Post
	Root              *Post
	ParentUnavailable bool
	RootUnavailable   bool
	// AuthorThread holds the ordered 1/N..N/N author-thread parts on page 1 when the conversation has an author thread.
	AuthorThread  []*Post
	Replies       []*Post
	NextPageToken string
	// ReplyPermission is the viewer hint shared by every row of the thread.
	ReplyPermission postsv1.ReplyPermission
	// BlockedAuthors is the caller's outgoing block set from the snapshot the service already loaded, for viewer_poll_vote_blocked on the
	// focal post. Read-only.
	BlockedAuthors map[string]bool
}

// SubRepliesInput is the ListSubReplies request at the domain layer.
type SubRepliesInput struct {
	ConversationID string
	TopReplyID     string
	PageSize       int32
	PageToken      string
}

// SubRepliesPage is the ListSubReplies result.
type SubRepliesPage struct {
	Replies         []*Post
	NextPageToken   string
	ReplyPermission postsv1.ReplyPermission
	BlockedAuthors  map[string]bool
}

// replyParent validates a reply target for CreatePost: the id shape, then the GetPost visibility rules
// (viewable). Every refusal is the one NOT_FOUND "post not found" answer, so the response reveals neither a
// deleted parent nor a block. A REPOST parent resolves to the original (shared resolver): the reply's
// parent, conversationId and replyToHandle come from the original, which gets the replyCount; the REPOST's
// counters stay 0.
func (s *service) replyParent(ctx context.Context, uid, parentID string) (*Post, error) {
	if !ids.ValidPostID(parentID) {
		return nil, apierr.Validation("reply_to_post_id", "reply_to_post_id must be a 19-digit post id")
	}
	return s.resolveTarget(ctx, uid, parentID)
}

// releaseParent decrements a deleted reply's parent counter. It runs after the reply's own delete committed
// (exactly one caller wins the Exists precondition, so it runs once per reply). With a durable repo the release was
// staged in the delete batch and applies at most once: a failure here is logged (no ids) and the post_delete job
// finishes it (counter_release.go). Without one (unit-test fakes) it is the plain best-effort decrement.
func (s *service) releaseParent(ctx context.Context, p *Post) {
	if p.ReplyToID == "" {
		return
	}
	// The parent's author (for the creator stats undo, F2) is not stored on the reply: one cache-first read. A failed or
	// missing read drops only the stat; the counter release still runs.
	author := ""
	if so, ok := s.repo.(interface{ StatsOff() bool }); !ok || !so.StatsOff() { // no read while the stats are off
		if parent, err := s.Get(ctx, p.ReplyToID); err == nil {
			author = parent.AuthorID
		}
	}
	var err error
	if cr, ok := s.repo.(counterReleaser); ok {
		_, err = cr.releaseCounter(ctx, p.ID, releaseReply, p.ReplyToID, author, p.AuthorID)
	} else {
		err = s.repo.AddReplyCount(ctx, p.ReplyToID, -1, author, p.AuthorID)
	}
	if err != nil {
		slog.WarnContext(ctx, "posts_reply_count_release_failed", "error", logger.RedactErr(err, p.AuthorID).Error())
	}
	s.cache.DeletePost(p.ReplyToID) // its replyCount changed; other instances converge within the cache TTL
}

func threadPageSize(requested int32) int {
	return limits.Clamp(requested, ThreadDefaultPageSize, ThreadMaxPageSize)
}

func threadBinding(caller, focal string) string { return "thread|" + caller + "|" + focal }

func threadSortBinding(caller, focal string, sort postsv1.ReplySort) string {
	switch sort {
	case postsv1.ReplySort_REPLY_SORT_TOP:
		return "thread|" + caller + "|" + focal + "|top"
	case postsv1.ReplySort_REPLY_SORT_NEWEST:
		return "thread|" + caller + "|" + focal + "|newest"
	default:
		return threadBinding(caller, focal)
	}
}

func subRepliesBinding(caller, convID, topReplyID string) string {
	return "subreplies|" + caller + "|" + convID + "|" + topReplyID
}

func encodeTopReplyDocID(likeCount int64, id string) string {
	return strconv.FormatInt(likeCount, 10) + ":" + id
}

func decodeTopReplyDocID(raw string) (int64, string, bool) {
	likesStr, id, ok := strings.Cut(raw, ":")
	if !ok || !ids.ValidPostID(id) {
		return 0, "", false
	}
	likes, err := strconv.ParseInt(likesStr, 10, 64)
	if err != nil {
		return 0, "", false
	}
	return likes, id, true
}

// GetThread implements Service.
func (s *service) GetThread(ctx context.Context, callerUID string, in ThreadInput) (_ *Thread, err error) {
	logger.SetRequestField(ctx, fieldOp, "thread")
	defer func() {
		if err != nil && !isPostNotFound(err) {
			noteRejected(ctx, err)
		}
	}()
	if err := validatePostID(in.PostID); err != nil {
		return nil, err
	}
	limit := threadPageSize(in.PageSize)
	structuredSort := in.Sort == postsv1.ReplySort_REPLY_SORT_TOP || in.Sort == postsv1.ReplySort_REPLY_SORT_NEWEST
	binding := threadSortBinding(callerUID, in.PostID, in.Sort)
	var after *Position
	var topAfter *TopReplyPosition
	var topSeen []string // top sort inside the frozen window: the ids handed out so far (thread_top_seen.go)
	if in.PageToken != "" {
		cur, err := cursor.DecodeAt(s.cursorKey, binding, in.PageToken, s.now())
		if err != nil || cursor.IsFirstPage(cur) {
			return nil, apierr.Validation("page_token", "page_token is invalid or expired")
		}
		switch in.Sort {
		case postsv1.ReplySort_REPLY_SORT_TOP:
			if strings.HasPrefix(cur.DocID, topSeenPrefix) {
				seen, ok := decodeTopSeen(cur.DocID)
				if !ok {
					return nil, apierr.Validation("page_token", "page_token is invalid or expired")
				}
				topSeen = seen
				break
			}
			likes, docID, ok := decodeTopReplyDocID(cur.DocID)
			if !ok {
				return nil, apierr.Validation("page_token", "page_token is invalid or expired")
			}
			topAfter = &TopReplyPosition{LikeCount: likes, CreatedAt: cur.CreatedAt, ID: docID}
		case postsv1.ReplySort_REPLY_SORT_NEWEST:
			topAfter = &TopReplyPosition{CreatedAt: cur.CreatedAt, ID: cur.DocID}
		default:
			after = &Position{CreatedAt: cur.CreatedAt, ID: cur.DocID}
		}
	}

	focal, err := s.viewableResolved(ctx, callerUID, in.PostID) // a REPOST id opens the original's thread (D17)
	if errors.Is(err, ErrNotFound) {
		return nil, s.notFound(ctx)
	}
	if err != nil {
		return nil, err
	}
	snap, err := s.graph.Snapshot(ctx, callerUID) // cached by viewable (or the first read for the caller's own post)
	if err != nil {
		return nil, logger.RedactErr(fmt.Errorf("posts: thread: caller graph: %w", err), callerUID)
	}

	out := &Thread{Focal: focal, BlockedAuthors: snap.Blocked}
	root := focal.ConversationID
	if root == "" {
		root = focal.ID
	}
	if focal.ReplyToID != "" {
		if err := s.threadContext(ctx, callerUID, snap, focal, root, out); err != nil {
			return nil, err
		}
	}

	out.ReplyPermission = s.threadReplyPermission(ctx, callerUID, snap, focal, out)

	wantAuthorThread := in.PageToken == "" && (focal.IsAuthorThread || (out.Root != nil && out.Root.IsAuthorThread))
	var (
		docs       []*Post
		authorDocs []*Post
		authorErr  error
	)

	// The head of each list is shared between viewers for a few seconds (thread_cache.go); every rule about who may see a
	// row runs below, on what it returns. Top sort inside the frozen window reads the list again from its start, one page
	// past the replies handed out.
	frozenTop := in.Sort == postsv1.ReplySort_REPLY_SORT_TOP && topAfter == nil
	frozenFull := false
	readReplies := func() error {
		switch {
		case frozenTop:
			need, maxAge := len(topSeen)+limit, threadPollTTL
			ask := need
			if len(topSeen) > 0 {
				// Someone is paging: read ahead, so the pages after this one are already here.
				maxAge, ask = threadPagingTTL, max(need, min(2*need, topSortReadMax))
			}
			head, err := s.threadHead(ctx, threadKey{root, threadTop}, need, ask, maxAge, func(ctx context.Context, n int) ([]*Post, error) {
				return s.repo.TopLevelReplies(ctx, root, true, nil, n)
			})
			if err != nil {
				return err
			}
			frozenFull = len(head.rows) >= need
			docs = takeUnseen(head.first(need), topSeen, limit)
			return nil
		case structuredSort && topAfter == nil:
			head, err := s.threadHead(ctx, threadKey{root, threadNewest}, limit, limit, threadPollTTL, func(ctx context.Context, n int) ([]*Post, error) {
				return s.repo.TopLevelReplies(ctx, root, false, nil, n)
			})
			docs = head.first(limit)
			return err
		case !structuredSort && after == nil:
			// Legacy chronological conversation page. The root is skipped by starting strictly after its position,
			// which a Snowflake id carries (no read, and it works when the root is deleted).
			var start *Position
			if t, err := snowflake.Time(root); err == nil {
				start = &Position{CreatedAt: t, ID: root}
			}
			head, err := s.threadHead(ctx, threadKey{root, threadChronological}, limit, limit, threadPollTTL, func(ctx context.Context, n int) ([]*Post, error) {
				return s.repo.Conversation(ctx, root, start, n)
			})
			docs = head.first(limit)
			return err
		}
		// A later page reads strictly after its cursor and is not shared.
		readAt := s.now()
		var err error
		if structuredSort {
			docs, err = s.repo.TopLevelReplies(ctx, root, in.Sort == postsv1.ReplySort_REPLY_SORT_TOP, topAfter, limit)
		} else {
			docs, err = s.repo.Conversation(ctx, root, after, limit)
		}
		if err == nil {
			s.fill(docs, readAt)
		}
		return err
	}
	var wg sync.WaitGroup
	if wantAuthorThread {
		wg.Add(1)
		go func() {
			defer wg.Done()
			authorErr = mw.RecoverGo(ctx, slog.Default(), "posts/get_thread/author_thread", func() error {
				head, err := s.threadHead(ctx, threadKey{root, threadAuthor}, AuthorThreadMaxParts, AuthorThreadMaxParts, threadPollTTL, func(ctx context.Context, n int) ([]*Post, error) {
					return s.repo.AuthorThread(ctx, root, n)
				})
				authorDocs = head.rows
				return err
			})()
		}()
	}
	replyErr := mw.RecoverGo(ctx, slog.Default(), "posts/get_thread/replies", readReplies)()
	wg.Wait()
	if replyErr != nil {
		return nil, logger.RedactErr(fmt.Errorf("posts: thread: conversation: %w", replyErr), callerUID)
	}
	if authorErr != nil {
		return nil, logger.RedactErr(fmt.Errorf("posts: thread: author thread: %w", authorErr), callerUID)
	}

	skip := map[string]bool{focal.ID: true, root: true, focal.ReplyToID: true}
	var tally audienceTally
	authorCands := make([]*Post, 0, len(authorDocs))
	for _, p := range authorDocs {
		switch {
		case p.Hidden(), communityHiddenFor(p, callerUID), !replyAllowed(snap, callerUID, p.AuthorID):
		default:
			authorCands = append(authorCands, p)
		}
	}
	includeHiddenByAuthor := true
	if in.TransparentRepliesEnabled && in.IncludeHiddenByAuthor != nil {
		includeHiddenByAuthor = *in.IncludeHiddenByAuthor
	}
	replyCands := make([]*Post, 0, len(docs))
	for _, p := range docs {
		if skip[p.ID] {
			continue
		}
		// The free rules first: hidden replies are dropped, then the block and mute sets the timelines use.
		switch {
		case p.Hidden():
			tally.hidden++
		case communityHiddenFor(p, callerUID):
			tally.communityHidden++
		case p.ReplyModerationState == ReplyModStatePendingApproval && p.AuthorID != callerUID:
			tally.hidden++
		case in.TransparentRepliesEnabled && !includeHiddenByAuthor && p.HiddenByAuthor:
			tally.hidden++
		case !replyAllowed(snap, callerUID, p.AuthorID):
			tally.noteBlockMute(snap, p.AuthorID)
		default:
			replyCands = append(replyCands, p)
		}
	}
	// One Directory batch for both author-thread and reply candidates combined.
	combined := make([]*Post, 0, len(authorCands)+len(replyCands))
	combined = append(combined, authorCands...)
	combined = append(combined, replyCands...)
	active, err := ResolveActiveAuthors(ctx, s.directory, callerUID, combined)
	if err != nil {
		return nil, logger.RedactErr(fmt.Errorf("posts: thread: %w", err), callerUID)
	}
	for _, p := range authorCands {
		if active.Verdict(p) != AuthorShow {
			continue
		}
		ok, err := s.rowVisible(ctx, callerUID, p, snap)
		if err != nil {
			return nil, s.audienceErr(err, callerUID)
		}
		if !ok {
			continue
		}
		out.AuthorThread = append(out.AuthorThread, p)
	}
	for _, p := range replyCands {
		if active.Verdict(p) != AuthorShow {
			tally.inactive++
			continue
		}
		// Then the one visibility predicate (a reply by a protected author the caller may not see is dropped, never the
		// stored visibility). The set is read at most once per instance per CACHE_TTL by its loader.
		ok, err := s.rowVisible(ctx, callerUID, p, snap)
		if err != nil {
			return nil, s.audienceErr(err, callerUID)
		}
		if !ok {
			tally.protected++
			continue
		}
		out.Replies = append(out.Replies, p)
	}
	dropped := tally.total()
	if frozenTop {
		token, err := s.nextFrozenTopToken(binding, topSeen, docs, frozenFull)
		if err != nil {
			return nil, logger.RedactErr(fmt.Errorf("posts: thread: %w", err), callerUID)
		}
		out.NextPageToken = token
	} else if len(docs) >= limit { // a full page always gets a next token, even when everything on it was dropped
		last := docs[len(docs)-1]
		docID := last.ID
		if in.Sort == postsv1.ReplySort_REPLY_SORT_TOP {
			docID = encodeTopReplyDocID(last.LikeCount, last.ID)
		}
		out.NextPageToken = cursor.EncodeAt(s.cursorKey, binding,
			cursor.Cursor{CreatedAt: last.CreatedAt, DocID: docID}, s.now())
	}
	logger.SetRequestField(ctx, fieldThreadReturned, len(out.Replies))
	logger.SetRequestField(ctx, fieldThreadDropped, dropped)
	tally.note(ctx)
	logger.SetRequestField(ctx, fieldOutcome, outcomeThread)
	return out, nil
}

// nextFrozenTopToken is the next top-sort token after a page read inside the frozen window. A page that read the whole
// list (fewer rows than asked) is the last one. Inside the window the token carries every id handed out, including rows
// dropped for this caller, so they are not read again as new; once the window is full it falls back to the like-count
// keyset from the last row.
func (s *service) nextFrozenTopToken(binding string, seen []string, docs []*Post, more bool) (string, error) {
	if !more || len(docs) == 0 {
		return "", nil
	}
	last := docs[len(docs)-1]
	handed := make([]string, 0, len(seen)+len(docs))
	handed = append(handed, seen...)
	for _, p := range docs {
		handed = append(handed, p.ID)
	}
	docID := encodeTopReplyDocID(last.LikeCount, last.ID)
	if len(handed) < ThreadTopFrozenReplies {
		packed, err := encodeTopSeen(handed)
		if err != nil {
			return "", err
		}
		docID = packed
	}
	return cursor.EncodeAt(s.cursorKey, binding, cursor.Cursor{CreatedAt: last.CreatedAt, DocID: docID}, s.now()), nil
}

// ListSubReplies implements Service: paginated nested replies under a single top-level external reply (top_reply_id).
func (s *service) ListSubReplies(ctx context.Context, callerUID string, in SubRepliesInput) (_ *SubRepliesPage, err error) {
	logger.SetRequestField(ctx, fieldOp, "sub_replies")
	defer func() {
		if err != nil && !isPostNotFound(err) {
			noteRejected(ctx, err)
		}
	}()
	if !ids.ValidPostID(in.ConversationID) {
		return nil, apierr.Validation("conversation_id", "conversation_id must be a 19-digit post id")
	}
	if !ids.ValidPostID(in.TopReplyID) {
		return nil, apierr.Validation("top_reply_id", "top_reply_id must be a 19-digit post id")
	}
	limit := SubRepliesDefaultPageSize
	if in.PageSize > 0 {
		limit = threadPageSize(in.PageSize)
	}
	binding := subRepliesBinding(callerUID, in.ConversationID, in.TopReplyID)
	var after *Position
	if in.PageToken != "" {
		cur, err := cursor.DecodeAt(s.cursorKey, binding, in.PageToken, s.now())
		if err != nil || cursor.IsFirstPage(cur) {
			return nil, apierr.Validation("page_token", "page_token is invalid or expired")
		}
		after = &Position{CreatedAt: cur.CreatedAt, ID: cur.DocID}
	}
	topReply, err := s.viewableResolved(ctx, callerUID, in.TopReplyID)
	if errors.Is(err, ErrNotFound) {
		return nil, s.notFound(ctx)
	}
	if err != nil {
		return nil, err
	}
	conv := topReply.ConversationID
	if conv == "" {
		conv = topReply.ID
	}
	if conv != in.ConversationID {
		return nil, s.notFound(ctx)
	}
	snap, err := s.graph.Snapshot(ctx, callerUID)
	if err != nil {
		return nil, logger.RedactErr(fmt.Errorf("posts: sub_replies: caller graph: %w", err), callerUID)
	}
	readAt := s.now()
	docs, err := s.repo.SubReplies(ctx, in.ConversationID, in.TopReplyID, after, limit)
	if err != nil {
		return nil, logger.RedactErr(fmt.Errorf("posts: sub_replies: query: %w", err), callerUID)
	}
	s.fill(docs, readAt)
	var tally audienceTally
	cands := make([]*Post, 0, len(docs))
	for _, p := range docs {
		switch {
		case p.Hidden():
			tally.hidden++
		case communityHiddenFor(p, callerUID):
			tally.communityHidden++
		case p.ReplyModerationState == ReplyModStatePendingApproval && p.AuthorID != callerUID:
			tally.hidden++
		case !replyAllowed(snap, callerUID, p.AuthorID):
			tally.noteBlockMute(snap, p.AuthorID)
		default:
			cands = append(cands, p)
		}
	}
	active, err := ResolveActiveAuthors(ctx, s.directory, callerUID, cands)
	if err != nil {
		return nil, logger.RedactErr(fmt.Errorf("posts: sub_replies: %w", err), callerUID)
	}
	out := &SubRepliesPage{BlockedAuthors: snap.Blocked}
	for _, p := range cands {
		if active.Verdict(p) != AuthorShow {
			tally.inactive++
			continue
		}
		ok, err := s.rowVisible(ctx, callerUID, p, snap)
		if err != nil {
			return nil, s.audienceErr(err, callerUID)
		}
		if !ok {
			tally.protected++
			continue
		}
		out.Replies = append(out.Replies, p)
	}
	if len(docs) >= limit {
		last := docs[len(docs)-1]
		out.NextPageToken = cursor.EncodeAt(s.cursorKey, binding,
			cursor.Cursor{CreatedAt: last.CreatedAt, DocID: last.ID}, s.now())
	}
	logger.SetRequestField(ctx, fieldThreadReturned, len(out.Replies))
	logger.SetRequestField(ctx, fieldThreadDropped, tally.total())
	tally.note(ctx)
	logger.SetRequestField(ctx, fieldOutcome, outcomeThread)
	return out, nil
}

// audienceTally counts the thread rows GetThread dropped, by cause (observability): counts only.
type audienceTally struct{ protected, blocked, muted, hidden, communityHidden, inactive int }

func (t audienceTally) total() int {
	return t.protected + t.blocked + t.muted + t.hidden + t.communityHidden + t.inactive
}

// noteBlockMute files a reply replyAllowed refused: a mute (the caller's own list) only when no block applies.
func (t *audienceTally) noteBlockMute(snap graph.Snapshot, author string) {
	if snap.Blocked[author] || snap.BlockedBy[author] {
		t.blocked++
		return
	}
	t.muted++
}

// note writes the audience_dropped_* fields on the GetThread request line (reply rows only; a context post that is
// unavailable is flagged by thread_context_unavailable, never by cause).
func (t audienceTally) note(ctx context.Context) {
	logger.SetRequestField(ctx, "audience_dropped_protected", t.protected)
	logger.SetRequestField(ctx, "audience_dropped_blocked", t.blocked)
	logger.SetRequestField(ctx, "audience_dropped_muted", t.muted)
	logger.SetRequestField(ctx, "audience_dropped_hidden", t.hidden)
	logger.SetRequestField(ctx, "audience_dropped_community_hidden", t.communityHidden)
	logger.SetRequestField(ctx, "audience_dropped_inactive", t.inactive)
}

// contextAllowed is the context-post predicate (parent, root) with the audience applied: contextUsable (the pure
// block, hidden and ACTIVE rules, fail closed on overflow, so Decide below never spends a block read) and then
// Audience.Decide on the direct surface, which refuses a post by a protected author the caller may not see and a
// REPOST of one. A QUOTE of one stays usable and renders stripped (the hint adds PROTECTED). A set
// error is UNAVAILABLE and is returned, never read as usable.
func (s *service) contextAllowed(ctx context.Context, p *Post, authorActive bool, caller string, snap graph.Snapshot) (bool, error) {
	if !contextUsable(p, authorActive, caller, snap) {
		return false, nil
	}
	d, err := s.aud.Decide(ctx, caller, snap, p, SurfaceDirect)
	if err != nil {
		return false, err
	}
	return d.Verdict == Show, nil
}

// threadContext resolves the parent and the conversation root of a reply in one GetAll plus one profile batch.
// A context post that is missing, not public, by a non-ACTIVE author, by an author who blocks the caller (or
// whom the caller blocks) is unavailable: flagged, never an error, and never distinguishable by cause. The batch also
// holds the authors the context posts copy (F-03): a REPOST of a non-ACTIVE author's post is unavailable, and a QUOTE of
// one is shown as its tombstoned copy (TombstonedQuote) once the rules above have judged the original.
func (s *service) threadContext(ctx context.Context, caller string, snap graph.Snapshot, focal *Post, root string, out *Thread) error {
	ids := []string{focal.ReplyToID}
	if root != focal.ReplyToID && root != focal.ID {
		ids = append(ids, root)
	}
	found, err := s.GetMany(ctx, ids)
	if err != nil {
		return logger.RedactErr(fmt.Errorf("posts: thread: load context: %w", err), caller)
	}
	rows := make([]*Post, 0, len(found))
	for _, id := range ids {
		if p, ok := found[id]; ok {
			rows = append(rows, p)
		}
	}
	// One batch for the context authors and the authors they copy; no uid is exempt (the caller's own context post is asked
	// for too, as before).
	active, err := ResolveActiveAuthors(ctx, s.directory, "", rows)
	if err != nil {
		return logger.RedactErr(fmt.Errorf("posts: thread: load context authors: %w", err), caller)
	}
	usable := func(id string) (*Post, error) {
		p, ok := found[id]
		if !ok {
			return nil, nil
		}
		verdict := active.Verdict(p)
		authorActive := active.Active(p.AuthorID) && verdict != AuthorDrop // a REPOST of an inactive author is unavailable too
		ok, err := s.contextAllowed(ctx, p, authorActive, caller, snap)
		if err != nil || !ok {
			return nil, err
		}
		if verdict == AuthorTombstone {
			p = TombstonedQuote(p)
		}
		return p, nil
	}
	var err2 error
	if out.Parent, err2 = usable(focal.ReplyToID); err2 != nil {
		return s.audienceErr(err2, caller)
	}
	if communityHiddenFor(out.Parent, caller) { // A reply a moderator hid is an unavailable parent
		out.Parent = nil
	}
	out.ParentUnavailable = out.Parent == nil
	if root == focal.ReplyToID {
		out.Root, out.RootUnavailable = out.Parent, out.ParentUnavailable
	} else {
		if out.Root, err2 = usable(root); err2 != nil {
			return s.audienceErr(err2, caller)
		}
		out.RootUnavailable = out.Root == nil
	}
	if out.ParentUnavailable || out.RootUnavailable {
		logger.SetRequestField(ctx, fieldThreadContext, true)
	}
	return nil
}

// contextUsable is the one "context post is usable" predicate (security review M-1), shared by
// GetThread's parent/root rows and by reply enforcement, so both give the same answer and neither can become a
// block oracle. It reads nothing. p is usable when it is not hidden by a moderator (never the stored visibility), its
// author has an ACTIVE profile (authorActive: GetProfiles omits SUSPENDED, DELETING and missing authors), and,
// unless the caller is its author, no block either way (snap.BlockedBy / snap.Blocked), the caller's blockedBy
// set has not overflowed (fail closed rather than spend an author-graph read per row) and, for a QUOTE or
// REPOST, the embedded author does not block the caller. The caller's own posts are exempt, same
// as a direct post, and then snap is not consulted.
func contextUsable(p *Post, authorActive bool, caller string, snap graph.Snapshot) bool {
	if p == nil || p.Hidden() || !authorActive {
		return false
	}
	if p.AuthorID == caller {
		return true
	}
	if snap.BlockedBy[p.AuthorID] || snap.Blocked[p.AuthorID] || snap.BlockedByOverflow {
		return false
	}
	if emb := p.EmbeddedAuthor(); emb != "" && emb != caller && snap.BlockedBy[emb] {
		return false
	}
	return true
}

// enforceReplyPolicy refuses a reply the conversation's reply policy does not allow. It runs in
// Create right after replyParent, so a parent the caller cannot see has already answered NOT_FOUND. It is NOT
// flag-gated: switching FEATURE_REPLY_AUDIENCE off must never reopen a restricted conversation. An EVERYONE /
// absent policy returns at once; the root is never loaded.
//
// parent is the resolved parent (a REPOST already resolved to its original) and carries the conversation's
// effective policy. The root R is the parent itself for a direct reply, else posts.Get(conversationId), cache
// first. R must be usable (contextUsable): any unusable R is the single NOT_FOUND, so REPLY_NOT_ALLOWED can never
// mean "R's author blocked me" (review M-1). Only then: R's author always may reply; MENTIONED_ONLY needs the
// caller in R.Mentions; FOLLOWING needs R's author to follow the caller (one graph.Reader.Snapshot, cached 60 s).
//
// When the parent is R, MENTIONED_ONLY needs nothing more and FOLLOWING reads R's author graph. A deeper reply also
// loads R, R's author profile (unless it is the parent's author) and the caller's graph (only when the caller wrote the
// parent, since viewable skipped it), plus R's author graph for FOLLOWING. A refusal reads the same and writes nothing.
func (s *service) enforceReplyPolicy(ctx context.Context, uid string, parent *Post) error {
	policy := parent.ReplyPolicy
	if !policy.Restricted() {
		return nil
	}
	rootID := parent.ConversationID
	if rootID == "" {
		rootID = parent.ID
	}
	root := parent
	if rootID != parent.ID {
		p, err := s.Get(ctx, rootID)
		if errors.Is(err, ErrNotFound) {
			return s.notFound(ctx)
		}
		if err != nil {
			return logger.RedactErr(fmt.Errorf("posts: reply policy: load root: %w", err), uid)
		}
		root = p
	}
	var snap graph.Snapshot
	active := true // the caller is ACTIVE (interceptor); the parent's author was proven ACTIVE by viewable
	if root.AuthorID != uid {
		if root != parent && root.AuthorID != parent.AuthorID {
			profiles, err := s.directory.GetProfiles(ctx, []string{root.AuthorID})
			if err != nil {
				return logger.RedactErr(fmt.Errorf("posts: reply policy: load root author: %w", err), uid, root.AuthorID)
			}
			_, active = profiles[root.AuthorID]
		}
		var err error
		if snap, err = s.graph.Snapshot(ctx, uid); err != nil {
			return logger.RedactErr(fmt.Errorf("posts: reply policy: caller graph: %w", err), uid)
		}
	}
	ok, err := s.contextAllowed(ctx, root, active, uid, snap)
	if err != nil {
		return s.audienceErr(err, uid)
	}
	if !ok {
		return s.notFound(ctx)
	}
	if root.AuthorID == uid {
		return nil
	}
	switch policy {
	case ReplyPolicyMentionedOnly:
		for _, m := range root.Mentions {
			if m.UserID == uid {
				return nil
			}
		}
	case ReplyPolicyFollowing:
		rs, err := s.graph.Snapshot(ctx, root.AuthorID)
		if err != nil {
			return logger.RedactErr(fmt.Errorf("posts: reply policy: root author graph: %w", err), uid, root.AuthorID)
		}
		if rs.Following[uid] {
			return nil
		}
	}
	return replyNotAllowed(policy)
}

// replyNotAllowed is the REPLY_NOT_ALLOWED refusal (PERMISSION_DENIED) with metadata["policy"] set to
// the lower-snake-case policy name ("following", "mentioned_only").
func replyNotAllowed(policy ReplyPolicy) error {
	return apierr.New(connect.CodePermissionDenied, commonv1.ErrorReason_ERROR_REASON_REPLY_NOT_ALLOWED,
		"you can't reply to this conversation").WithMeta("policy", strings.ToLower(string(policy)))
}

// rootReplyPermission is the viewer hint for a conversation whose root R is loaded ("Viewer hint"):
// the decision CreatePost would make, but UNKNOWN whenever R is not usable for the viewer (contextUsable), so a
// hint never tells a blocked viewer anything. EVERYONE and R's author are ALLOWED without a read; MENTIONED_ONLY
// reads R.Mentions; FOLLOWING is one cached graph snapshot of R's author (an error is UNKNOWN).
// R's author is ACTIVE for every caller (R came from viewable or from threadContext).
func (s *service) rootReplyPermission(ctx context.Context, viewer string, root *Post, snap graph.Snapshot) postsv1.ReplyPermission {
	switch {
	case !root.ReplyPolicy.Restricted(), root.AuthorID == viewer:
		return postsv1.ReplyPermission_REPLY_PERMISSION_ALLOWED
	}
	// An unusable root, or an unknown protected set, is UNKNOWN: a hint never tells a viewer anything (M-1).
	if ok, err := s.contextAllowed(ctx, root, true, viewer, snap); err != nil || !ok {
		return postsv1.ReplyPermission_REPLY_PERMISSION_UNKNOWN
	}
	if root.ReplyPolicy == ReplyPolicyMentionedOnly {
		for _, m := range root.Mentions {
			if m.UserID == viewer {
				return postsv1.ReplyPermission_REPLY_PERMISSION_ALLOWED
			}
		}
		return postsv1.ReplyPermission_REPLY_PERMISSION_NOT_ALLOWED
	}
	rs, err := s.graph.Snapshot(ctx, root.AuthorID)
	if err != nil {
		return postsv1.ReplyPermission_REPLY_PERMISSION_UNKNOWN
	}
	if rs.Following[viewer] {
		return postsv1.ReplyPermission_REPLY_PERMISSION_ALLOWED
	}
	return postsv1.ReplyPermission_REPLY_PERMISSION_NOT_ALLOWED
}

// ReplyPermission implements ReplyHinter for GetPost: p is a post the viewer may see (viewable passed). Rows the
// timelines decide for free (replyPermissionFor) keep that answer; only a restricted root that is not the viewer's
// own goes through rootReplyPermission, with the viewer's graph snapshot GetPost has just cached and, for
// FOLLOWING, R's author graph. A reply in a restricted conversation stays UNKNOWN: deriving its
// hint from R's usability would recreate the M-1 oracle.
func (s *service) ReplyPermission(ctx context.Context, viewer string, p *Post) postsv1.ReplyPermission {
	pure := replyPermissionFor(p, viewer)
	if p.Kind == KindRepost || p.IsReply || !p.ReplyPolicy.Restricted() || p.AuthorID == viewer {
		return pure
	}
	snap, err := s.graph.Snapshot(ctx, viewer)
	if err != nil {
		return postsv1.ReplyPermission_REPLY_PERMISSION_UNKNOWN
	}
	return s.rootReplyPermission(ctx, viewer, p, snap)
}

// threadReplyPermission is GetThread's single hint: the policy is per conversation, so every row shares it. R is
// the focal post for a root focal, else the context root threadContext just loaded; when that root is unavailable
// the hint is UNKNOWN. An unrestricted conversation is ALLOWED without a read; FOLLOWING reads R's author graph.
func (s *service) threadReplyPermission(ctx context.Context, caller string, snap graph.Snapshot, focal *Post, out *Thread) postsv1.ReplyPermission {
	if !focal.ReplyPolicy.Restricted() {
		// EVERYONE (a reply carries the inherited policy): the answer never depends on the root, so a blocked or
		// deleted root cannot be told apart by it.
		return postsv1.ReplyPermission_REPLY_PERMISSION_ALLOWED
	}
	root := focal
	if focal.ReplyToID != "" {
		if out.RootUnavailable || out.Root == nil {
			return postsv1.ReplyPermission_REPLY_PERMISSION_UNKNOWN
		}
		root = out.Root
	}
	return s.rootReplyPermission(ctx, caller, root, snap)
}

// replyAllowed is the per-reply filter: the caller's own replies are always kept; replies by authors the
// caller blocks or mutes, or who block the caller, are dropped (the same set the timelines use).
func replyAllowed(snap graph.Snapshot, caller, author string) bool {
	if author == caller {
		return true
	}
	return !snap.Blocked[author] && !snap.Muted[author] && !snap.BlockedBy[author]
}

// The page token uses cursor.TTL (24 h): a thread is read in one sitting, and a stale token only restarts the
// page (VALIDATION, the client reloads the thread).

// applyReply turns a root-post draft into a reply to parent: kind, isReply, the parent link, the
// "Replying to @handle" label and the parent's conversation (a reply to a root starts the conversation at that
// root; deeper replies share it). The parent's replyCount increment rides in the CreatePost transaction.
func applyReply(p *CreateParams, parent *Post) {
	conv := parent.ConversationID
	if conv == "" {
		conv = parent.ID
	}
	rootAuthor := parent.RootAuthorID
	if rootAuthor == "" && parent.ID == conv {
		rootAuthor = parent.AuthorID
	}
	p.ParentID = parent.ID
	p.ParentReplyCount = parent.ReplyCount // the hot decision of the replyCount write (the parent is already read)
	p.Draft.Kind, p.Draft.IsReply = KindReply, true
	p.Draft.ReplyToID, p.Draft.ReplyToHandle = parent.ID, parent.Author.Handle
	p.Draft.ReplyToAuthorID = parent.AuthorID // transient, for PostEvents.Created only (never persisted)
	p.Draft.ConversationID = conv
	p.Draft.RootAuthorID = rootAuthor
	p.Draft.ReplyPolicy = parent.ReplyPolicy // inherited; never a user id
	// The conversation's community is inherited like the policy (the parent is already read). Only the key is copied here; the
	// members-only gate on the reply path comes later. A hidden root keeps it (a hide never changes conversationCommunityId).
	p.Draft.ConversationCommunityID = parent.ConversationCommunityID
	p.Draft.PrivateCommunityID = parent.PrivateCommunityID

	parentInAuthorThread := parent.ID == conv || parent.IsAuthorThread
	if parentInAuthorThread && rootAuthor != "" && p.AuthorID == rootAuthor {
		p.Draft.IsAuthorThread = true
		p.Draft.ThreadIndex = parent.ThreadIndex + 1
		p.Draft.TopReplyID = ""
		p.PromoteRootThread = true
	} else {
		p.Draft.IsAuthorThread = false
		p.Draft.ThreadIndex = 0
		if parentInAuthorThread {
			p.Draft.TopReplyID = ""
		} else if parent.TopReplyID != "" {
			p.Draft.TopReplyID = parent.TopReplyID
		} else {
			p.Draft.TopReplyID = parent.ID
		}
	}
}

// EmbedViewerState implements EmbedHinter (issue #152): whether the viewer blocks or mutes the author of the REPOST or
// QUOTE p embeds. It reads the viewer's own lists only (never BlockedBy: an author who blocks the viewer is not
// reported, GetPost answers NOT_FOUND for that). A post without a live embed needs no lookup; otherwise it uses the viewer's graph
// snapshot, which GetPost and GetThread have just cached. On a graph error it is UNSPECIFIED and the
// client falls back to its local relationship cache. With a protected-set loader wired it is PROTECTED (checked first) when the viewer may not see the original's author, and fails closed to PROTECTED when the follow state or the set is unknown.
func (s *service) EmbedViewerState(ctx context.Context, viewer string, p *Post) postsv1.EmbedViewerState {
	a := p.EmbeddedAuthor()
	if a == "" || a == viewer || (p.AuthorID == viewer && !s.aud.Enabled()) {
		return postsv1.EmbedViewerState_EMBED_VIEWER_STATE_UNSPECIFIED
	}
	snap, err := s.graph.Snapshot(ctx, viewer)
	if err != nil {
		if s.aud.Enabled() { // an unknown follow state must not show a possibly protected copy
			return postsv1.EmbedViewerState_EMBED_VIEWER_STATE_PROTECTED
		}
		return postsv1.EmbedViewerState_EMBED_VIEWER_STATE_UNSPECIFIED
	}
	return s.aud.EmbedState(ctx, viewer, snap, p)
}

// PollBlockedAuthors implements PollBlockHinter: the viewer's blocked set when p carries a live poll by another author,
// else nil. The snapshot is the one GetPost has just cached for a non-author viewer (<= 60 s old); there is no read for the
// viewer's own post or a post without an open poll. A graph error is nil (the field stays false; VotePoll is the authority).
func (s *service) PollBlockedAuthors(ctx context.Context, viewer string, p *Post) map[string]bool {
	if p.Poll == nil || viewer == "" || p.AuthorID == viewer || p.Poll.Closed(s.now()) {
		return nil
	}
	snap, err := s.graph.Snapshot(ctx, viewer)
	if err != nil {
		return nil
	}
	return snap.Blocked
}

// ProtectedAuthor implements VisibilityHinter: whether p's author is in the protected set (the computed wire
// visibility). The viewer's own posts need no graph
// read; for another author the viewer's snapshot is the one GetPost or GetThread just cached (never
// a new read for an anonymous viewer), and a followed author is then answered from the loader's cached copy
// (L-4). An unknown follow state is treated as not following: the set is asked through Current.
func (s *service) ProtectedAuthor(ctx context.Context, viewer string, p *Post) bool {
	protected, _ := s.ProtectedStatus(ctx, viewer, p)
	return protected
}

// ProtectedStatus implements VisibilityHinter: ProtectedAuthor plus known, false when the protected set could not be
// read (Audience.ProtectedStatus). Same lookups as ProtectedAuthor.
func (s *service) ProtectedStatus(ctx context.Context, viewer string, p *Post) (protected, known bool) {
	following := false
	if viewer != "" && p.AuthorID != viewer && s.aud.Enabled() {
		if snap, err := s.graph.Snapshot(ctx, viewer); err == nil {
			following = snap.Following[p.AuthorID]
		}
	}
	return s.aud.ProtectedStatus(ctx, viewer, p.AuthorID, following)
}

// embedStateFor is the pure decision: blocked wins over muted.
func embedStateFor(snap graph.Snapshot, embeddedAuthor string) postsv1.EmbedViewerState {
	switch {
	case snap.Blocked[embeddedAuthor]:
		return postsv1.EmbedViewerState_EMBED_VIEWER_STATE_BLOCKED
	case snap.Muted[embeddedAuthor]:
		return postsv1.EmbedViewerState_EMBED_VIEWER_STATE_MUTED
	}
	return postsv1.EmbedViewerState_EMBED_VIEWER_STATE_UNSPECIFIED
}

// communityHiddenFor is the reply drop of: p is a reply a community moderator hid (communityHidden on a REPLY;
// a root carries the flag too but keeps its thread, and a hide never touches Hidden() or Visible()) and the viewer is not its author. It reads nothing: the
// flag arrived with the document. It sits in GetThread's conversation loop and threadContext's parent check only, never in contextUsable, so
// reply enforcement is unchanged and replying to a hidden reply stays allowed. It does not read the communities flag: the kill switch must
// not undo a moderation decision (R5).
func communityHiddenFor(p *Post, viewer string) bool {
	return p != nil && p.IsReply && p.CommunityHidden && p.AuthorID != viewer
}

// rowVisible is the audience rule of one reply or author-thread row of GetThread and ListSubReplies: the private-community
// rule (a caller who left a private community still opens their own reply, but no one else's in it), then CanSee on the
// row's author. The focal post already passed Decide.
func (s *service) rowVisible(ctx context.Context, caller string, p *Post, snap graph.Snapshot) (bool, error) {
	if ok, err := s.aud.privateMember(ctx, caller, p); err != nil || !ok {
		return false, err
	}
	return s.aud.visibleAuthor(ctx, caller, p.AuthorID, snap)
}

type replyHiddenWriter interface {
	SetReplyHidden(ctx context.Context, postID string, hidden bool) error
}

// SetReplyHidden implements ReplyHider: explicitly hides or unhides a reply in a conversation authored by callerUID.
// Never reads or exposes the caller's block/mute graph; updates posts/{replyPostID}.hiddenByAuthor directly.
func (s *service) SetReplyHidden(ctx context.Context, callerUID, idempotencyKey, replyPostID string, hidden bool) (bool, error) {
	if !idempotency.KeyFormatValid(idempotencyKey) {
		return false, apierr.Validation("idempotency_key", "idempotency_key must be 16-64 characters of [A-Za-z0-9_-]")
	}
	if err := validatePostID(replyPostID); err != nil {
		return false, apierr.Validation("reply_post_id", "reply_post_id must be a 19-digit post id")
	}
	reply, err := s.Get(ctx, replyPostID)
	if errors.Is(err, ErrNotFound) || reply == nil || reply.Hidden() || !reply.IsReply || reply.ConversationID == "" {
		return false, s.notFound(ctx)
	}
	if err != nil {
		return false, logger.RedactErr(fmt.Errorf("posts: set_reply_hidden: get reply: %w", err), callerUID)
	}
	rootAuthorID := reply.RootAuthorID
	if rootAuthorID == "" {
		root, err := s.Get(ctx, reply.ConversationID)
		if errors.Is(err, ErrNotFound) || root == nil {
			return false, s.notFound(ctx)
		}
		if err != nil {
			return false, logger.RedactErr(fmt.Errorf("posts: set_reply_hidden: get root: %w", err), callerUID)
		}
		rootAuthorID = root.AuthorID
	}
	if rootAuthorID != callerUID {
		return false, apierr.New(connect.CodePermissionDenied, commonv1.ErrorReason_ERROR_REASON_FORBIDDEN,
			"only the conversation author can hide replies").WithMeta("reason", "not_author")
	}
	if reply.HiddenByAuthor == hidden {
		return hidden, nil
	}
	w, ok := s.repo.(replyHiddenWriter)
	if !ok {
		return false, fmt.Errorf("posts: set_reply_hidden: repository does not support SetReplyHidden")
	}
	if err := w.SetReplyHidden(ctx, replyPostID, hidden); err != nil {
		return false, logger.RedactErr(fmt.Errorf("posts: set_reply_hidden: write: %w", err), callerUID)
	}
	s.cache.DeletePost(replyPostID)
	s.threads.forget(reply.ConversationID)
	return hidden, nil
}
