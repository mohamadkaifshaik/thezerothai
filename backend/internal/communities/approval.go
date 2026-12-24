package communities

import (
	"context"
	"errors"
	"fmt"
	"strconv"
	"time"

	"cloud.google.com/go/firestore"
	"connectrpc.com/connect"
	"google.golang.org/protobuf/types/known/timestamppb"

	communitiesv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/communities/v1"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/cursor"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/idempotency"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ids"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// Post approval (Phase 6d). The owner sets communities/{cid}.postApproval (UpdateCommunity): off, new_members (joined less than
// NewMemberWindow ago) or all. PostGate.CheckMember then answers hold for a plain member's new root post or quote, and posts creates it
// waiting (posts.pendingCommunityId, no feed key): only its author sees it. The owner and moderators list the queue
// (ListPendingCommunityPosts: the posts query `pendingCommunityId == cid ORDER BY __name__`, automatic indexes) and approve or decline
// each post (DecideCommunityPost), logged APPROVE_POST or DECLINE_POST, and the author is told.

const (
	rpcDecideCommunityPost = "DecideCommunityPost"

	// PendingPageDefault and PendingPageMax bound one page of ListPendingCommunityPosts.
	PendingPageDefault = 20
	PendingPageMax     = 50

	pendingBindingLabel = "community_pending"

	// ActionApprovePost and ActionDeclinePost are the log entries of DecideCommunityPost (postId set, no target).
	ActionApprovePost = "APPROVE_POST"
	ActionDeclinePost = "DECLINE_POST"
)

// PendingRow mirrors posts.PendingRow (an alias of the same unnamed struct): one waiting post.
type PendingRow = struct {
	ID, AuthorID, Text string
	MediaCount         int
	CreatedAt          time.Time
	Quote              bool
}

// PendingPosts is the posts-side seam of post approval, the identical methods of posts.CommunityModerator (communities never imports
// posts). FirestoreRepo reaches it through its PostModerator when that implements it.
type PendingPosts interface {
	ListPending(ctx context.Context, cid, after string, limit int) (rows []PendingRow, last string, n int, err error)
	DecidePending(ctx context.Context, tx *firestore.Transaction, postID, cid string, approve bool) (found bool, authorID string, err error)
}

// PendingItem is one row of ListPendingCommunityPosts: the post and its author's live profile (nil when gone or not ACTIVE).
type PendingItem struct {
	Row    PendingRow
	Author *identity.Profile
}

// PendingPostsPage is one page of ListPendingCommunityPosts.
type PendingPostsPage struct {
	Items         []PendingItem
	NextPageToken string
}

// DecideInput is a DecideCommunityPost request after the transport layer.
type DecideInput struct {
	Key, CommunityID, PostID string
	Approve                  bool
	Reason                   string
}

// DecideParams is one DecideCommunityPost write.
type DecideParams struct {
	UID, ID, PostID, IdemKey, RequestHash string
	Approve                               bool
	Reason                                string
	ModlogMax                             int
}

// DecideResult is what ApprovalRepo.DecidePost answers. AuthorID is the post's author when Outcome is Written.
type DecideResult struct {
	Outcome   Outcome
	Community Community
	AuthorID  string
}

// ApprovalRepo is the storage of post approval; FirestoreRepo implements it.
type ApprovalRepo interface {
	ListPendingRows(ctx context.Context, cid, after string, limit int) (rows []PendingRow, last string, n int, err error)
	DecidePost(ctx context.Context, p DecideParams) (DecideResult, error)
}

var _ ApprovalRepo = (*FirestoreRepo)(nil)

// PostDecisionEvent is one committed DecideCommunityPost: Actor approved (or declined) Author's post PostID in CommunityID at At.
type PostDecisionEvent struct {
	CommunityID, PostID, ActorUID, AuthorUID string
	Approved                                 bool
	At                                       time.Time
}

// PostDecisionEvents is the optional half of Events that hears about a decided post, so its author is told. Same rules as Events: after
// the commit, only for a write, best effort.
type PostDecisionEvents interface {
	PostDecided(ctx context.Context, e PostDecisionEvent)
}

func (r *FirestoreRepo) pendingPosts() (PendingPosts, error) {
	if p, ok := r.moderator.(PendingPosts); ok {
		return p, nil
	}
	return nil, errors.New("communities: repo has no pending-posts seam")
}

// ListPendingRows implements ApprovalRepo: the posts query alone, no community read (the service has already authorized the caller).
func (r *FirestoreRepo) ListPendingRows(ctx context.Context, cid, after string, limit int) ([]PendingRow, string, int, error) {
	if err := r.needClient(); err != nil {
		return nil, "", 0, err
	}
	pp, err := r.pendingPosts()
	if err != nil {
		return nil, "", 0, err
	}
	rows, last, n, err := pp.ListPending(ctx, cid, after, limit)
	if err != nil {
		return nil, "", 0, logger.RedactErr(fmt.Errorf("communities: list pending: %w", err), cid)
	}
	return rows, last, n, nil
}

// DecidePost implements ApprovalRepo. One transaction. Reads, fresh and in this order: idempotency (a replay re-reads the community and
// returns), the community (ErrNotFound, then ErrNotModerator for anyone but the owner and moderators, then ErrArchived), the actor's
// memberships, and last the post through PendingPosts.DecidePending, which stages the post's update when it waits in this community. A post
// that does not (any more) writes the idempotency document only. Otherwise one Update of the community (the APPROVE_POST or DECLINE_POST
// entry, modlogSeq, updatedAt), the actor's memberships when the community is not yet in their modlogged, and the idempotency document.
func (r *FirestoreRepo) DecidePost(ctx context.Context, p DecideParams) (DecideResult, error) {
	if err := r.ready(); err != nil {
		return DecideResult{}, err
	}
	pp, err := r.pendingPosts()
	if err != nil {
		return DecideResult{}, err
	}
	var res DecideResult
	attempts, err := r.run(ctx, func(ctx context.Context, tx *firestore.Transaction) error {
		res = DecideResult{}
		if _, found, err := r.lookup(ctx, tx, p.IdemKey, p.RequestHash); found || err != nil {
			if err != nil {
				return err
			}
			c, err := r.GetInTx(ctx, tx, p.ID)
			if err != nil {
				return err
			}
			res = DecideResult{Outcome: Replayed, Community: c}
			return nil
		}
		c, err := r.openForModeration(ctx, tx, p.ID)
		if err != nil {
			return err
		}
		if c.RoleOf(p.UID) == RoleNone {
			return ErrNotModerator
		}
		if c.Status == StatusArchived {
			return ErrArchived
		}
		ms, exists, err := r.membershipsInTx(ctx, tx, p.UID)
		if err != nil {
			return err
		}
		found, author, err := pp.DecidePending(ctx, tx, p.PostID, p.ID, p.Approve)
		if err != nil {
			return err
		}
		b := store.NewFirestoreTxBatch(tx)
		outcome, next := Unchanged, c
		if found {
			action := ActionDeclinePost
			if p.Approve {
				action = ActionApprovePost
			}
			now := r.now().UTC()
			log, seq := appendLog(c, LogEntry{At: now, Actor: p.UID, Action: action, PostID: p.PostID, Reason: p.Reason}, p.ModlogMax)
			b.Update(r.ref(p.ID), logUpdates(&next, now, log, seq))
			r.stageModlogged(b, p.UID, p.ID, ms, exists, now)
			outcome = Written
		}
		r.putIdem(b, p.UID, p.IdemKey, rpcDecideCommunityPost, p.RequestHash, p.ID)
		if err := b.Err(); err != nil {
			return err
		}
		res = DecideResult{Outcome: outcome, Community: next}
		if found {
			res.AuthorID = author
		}
		return nil
	})
	noteAttempts(ctx, attempts)
	return res, err
}

func decideHash(cid, postID string, approve bool, reason string) string {
	return idempotency.HashRequest("community_id=" + cid + "|post_id=" + postID + "|approve=" + strconv.FormatBool(approve) + reasonHash(reason))
}

func pendingBinding(uid, cid string) string { return pendingBindingLabel + "|" + uid + "|" + cid }

func (s *service) approvalRepo() (ApprovalRepo, error) {
	if a, ok := s.mod.(ApprovalRepo); ok {
		return a, nil
	}
	return nil, errors.New("approval repository is not wired")
}

// ListPendingCommunityPosts implements Moderation. Order, cheapest first: the community id and the sealed page token (before any read),
// the community (cache first, 60 s; missing and SUSPENDED are the one NOT_FOUND), the caller's role (owner and moderators only, from the
// same entry), then one query of at most size rows and one batched profile read of their authors (cache first). A row the platform took
// down is dropped by the posts seam, so a page may be short; the token follows the query's last row.
func (s *service) ListPendingCommunityPosts(ctx context.Context, uid string, in HiddenInput) (PendingPostsPage, error) {
	const op = "pending"
	begin(ctx, op)
	logger.SetRequestField(ctx, fieldModAction, op)
	cid := in.CommunityID
	if err := ValidateCommunityID(cid); err != nil {
		return PendingPostsPage{}, mapErr(ctx, op, uid, cid, err)
	}
	size := int(in.PageSize)
	switch {
	case size <= 0:
		size = PendingPageDefault
	case size > PendingPageMax:
		size = PendingPageMax
	}
	binding := pendingBinding(uid, cid)
	after := ""
	if in.PageToken != "" {
		cur, err := cursor.Decode(s.d.CursorKey, binding, in.PageToken)
		if err != nil || !ids.ValidPostID(cur.DocID) {
			return PendingPostsPage{}, mapErr(ctx, op, uid, cid, errPageToken())
		}
		after = cur.DocID
	}
	c, err := s.loadCommunity(ctx, cid)
	if err != nil {
		return PendingPostsPage{}, mapErr(ctx, op, uid, cid, err)
	}
	if c.Status == StatusSuspended {
		return PendingPostsPage{}, mapErr(ctx, op, uid, cid, ErrNotFound)
	}
	if c.RoleOf(uid) == RoleNone {
		return PendingPostsPage{}, mapErr(ctx, op, uid, cid, ErrNotModerator)
	}
	repo, err := s.approvalRepo()
	if err != nil {
		return PendingPostsPage{}, mapErr(ctx, op, uid, cid, err)
	}
	rows, last, n, err := repo.ListPendingRows(ctx, cid, after, size)
	if err != nil {
		return PendingPostsPage{}, mapErr(ctx, op, uid, cid, err)
	}
	page := PendingPostsPage{Items: make([]PendingItem, len(rows))}
	authors := make([]string, 0, len(rows))
	for i, r := range rows {
		page.Items[i].Row = r
		authors = append(authors, r.AuthorID)
	}
	if len(authors) > 0 && s.d.Directory != nil {
		profiles, err := s.d.Directory.GetProfiles(ctx, authors)
		if err != nil {
			return PendingPostsPage{}, mapErr(ctx, op, uid, cid, err)
		}
		for i := range page.Items {
			if p, ok := profiles[page.Items[i].Row.AuthorID]; ok && p.Status == identity.AccountStatusActive {
				page.Items[i].Author = &p
			}
		}
	}
	if n >= size && last != "" {
		page.NextPageToken = cursor.Encode(s.d.CursorKey, binding, cursor.Cursor{DocID: last})
	}
	return page, nil
}

// DecideCommunityPost implements Moderation. The 0-read checks come first (key, ids), then one repository transaction that decides the
// role, the status and the post on fresh reads. A write refreshes the community cache entry, drops this instance's feed entry when the
// post was approved (OnPostRestored: the feed lists it at once here, elsewhere within the shared entry's bound) and tells the author.
func (s *service) DecideCommunityPost(ctx context.Context, uid string, in DecideInput) error {
	op := "decline_post"
	if in.Approve {
		op = "approve_post"
	}
	begin(ctx, op)
	logger.SetRequestField(ctx, fieldModAction, op)
	if err := validateKey(in.Key); err != nil {
		return mapErr(ctx, op, uid, in.CommunityID, err)
	}
	if err := ValidateCommunityID(in.CommunityID); err != nil {
		return mapErr(ctx, op, uid, in.CommunityID, err)
	}
	noteCommunity(ctx, in.CommunityID)
	if !ids.ValidPostID(in.PostID) {
		return mapErr(ctx, op, uid, in.CommunityID, apierr.Validation("post_id", "post_id must be a 19-digit post id"))
	}
	logger.SetRequestField(ctx, fieldPostHash, logger.HashPost(in.PostID))
	reason, err := validateReason(in.Reason, !in.Approve)
	if err != nil {
		return mapErr(ctx, op, uid, in.CommunityID, err)
	}
	repo, err := s.approvalRepo()
	if err != nil {
		return mapErr(ctx, op, uid, in.CommunityID, err)
	}
	res, err := repo.DecidePost(ctx, DecideParams{
		UID: uid, ID: in.CommunityID, PostID: in.PostID, Approve: in.Approve, Reason: reason, IdemKey: idempotency.Key(uid, rpcDecideCommunityPost, in.Key),
		RequestHash: decideHash(in.CommunityID, in.PostID, in.Approve, reason), ModlogMax: s.d.Limits.ModlogMax,
	})
	if err != nil {
		return mapErr(ctx, op, uid, in.CommunityID, err)
	}
	noteOutcome(ctx, res.Outcome)
	if res.Outcome != Written {
		return nil
	}
	s.cache.put(res.Community)
	if in.Approve && s.d.OnPostRestored != nil {
		s.d.OnPostRestored(in.CommunityID)
	}
	if ev, ok := s.d.Events.(PostDecisionEvents); ok && res.AuthorID != "" {
		ev.PostDecided(ctx, PostDecisionEvent{
			CommunityID: in.CommunityID, PostID: in.PostID, ActorUID: uid, AuthorUID: res.AuthorID, Approved: in.Approve,
			At: res.Community.UpdatedAt,
		})
	}
	return nil
}

// ListPendingCommunityPosts is gated by FEATURE_COMMUNITIES; owner and moderators only (reason=not_moderator after the community read).
func (s *Server) ListPendingCommunityPosts(ctx context.Context, req *connect.Request[communitiesv1.ListPendingCommunityPostsRequest]) (*connect.Response[communitiesv1.ListPendingCommunityPostsResponse], error) {
	ctx, cancel, uid, err := s.entry(ctx, "ListPendingCommunityPosts")
	if err != nil {
		return nil, err
	}
	defer cancel()
	m := req.Msg
	page, err := s.svc.ListPendingCommunityPosts(ctx, uid, HiddenInput{CommunityID: m.GetCommunityId(), PageSize: m.GetPageSize(), PageToken: m.GetPageToken()})
	if err != nil {
		return nil, err
	}
	out := &communitiesv1.ListPendingCommunityPostsResponse{Posts: make([]*communitiesv1.PendingCommunityPost, len(page.Items)), NextPageToken: page.NextPageToken}
	for i, it := range page.Items {
		out.Posts[i] = &communitiesv1.PendingCommunityPost{
			PostId: it.Row.ID, Author: logPerson(it.Author), Text: it.Row.Text, MediaCount: int32(min(it.Row.MediaCount, 1<<20)), // #nosec G115 -- clamped to 2^20 here; a post holds at most a few media
			CreatedAt: timestamppb.New(it.Row.CreatedAt), IsQuote: it.Row.Quote,
		}
	}
	return connect.NewResponse(out), nil
}

// DecideCommunityPost is gated by FEATURE_COMMUNITIES: approve or decline a waiting post, owner and moderators only.
func (s *Server) DecideCommunityPost(ctx context.Context, req *connect.Request[communitiesv1.DecideCommunityPostRequest]) (*connect.Response[communitiesv1.DecideCommunityPostResponse], error) {
	ctx, cancel, uid, err := s.entry(ctx, rpcDecideCommunityPost)
	if err != nil {
		return nil, err
	}
	defer cancel()
	m := req.Msg
	if err := s.svc.DecideCommunityPost(ctx, uid, DecideInput{Key: m.GetIdempotencyKey(), CommunityID: m.GetCommunityId(), PostID: m.GetPostId(), Approve: m.GetApprove(), Reason: m.GetReason()}); err != nil {
		return nil, err
	}
	return connect.NewResponse(&communitiesv1.DecideCommunityPostResponse{}), nil
}
