package moderation

import (
	"context"
	"errors"
	"fmt"
	"time"
	"unicode/utf8"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	moderationv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/moderation/v1"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/moderation/v1/moderationv1connect"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/idempotency"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ratelimit"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/snowflake"
)

// ChallengeStore is the persistence seam for ChallengeServer (*FirestoreRepo implements it).
type ChallengeStore interface {
	CreateChallenge(ctx context.Context, c Challenge, may ReviewerFilter) (out Challenge, replay bool, err error)
	GetChallenge(ctx context.Context, id string) (Challenge, error)
	RespondToChallenge(ctx context.Context, challengeID, authorUID, key string, accept bool, note string, now time.Time) (Challenge, error)
	VoteChallenge(ctx context.Context, challengeID, voterUID string, vote ChallengeVoteValue, now time.Time) (Challenge, error)
	GetPostModLog(ctx context.Context, postID string, limit int, token string) (ModLogPage, error)
	ListPendingChallenges(ctx context.Context, reviewerUID string, limit int) ([]Challenge, error)
}

var _ ChallengeStore = (*FirestoreRepo)(nil)

// maxChallengeNoteRunes bounds RespondToChallenge's response_note, which is shown publicly as the author's response.
const maxChallengeNoteRunes = 500

// ChallengeServer adapts ChallengeStore to moderationv1connect.ChallengeServiceHandler.
type ChallengeServer struct {
	moderationv1connect.UnimplementedChallengeServiceHandler
	store    ChallengeStore
	posts    PostViewer
	flags    FlagChecker
	dailyCap *ratelimit.DailyCap
	ids      *snowflake.Node
	now      func() time.Time
}

var _ moderationv1connect.ChallengeServiceHandler = (*ChallengeServer)(nil)

// NewChallengeServer constructs the flag-gated ChallengeService handler.
func NewChallengeServer(store ChallengeStore, posts PostViewer, fc FlagChecker) *ChallengeServer {
	node, _ := snowflake.NewNode()
	return &ChallengeServer{
		store:    store,
		posts:    posts,
		flags:    fc,
		dailyCap: ratelimit.NewDailyCap(challengesPerDayLimit),
		ids:      node,
		now:      time.Now,
	}
}

func (s *ChallengeServer) guard(ctx context.Context) (string, error) {
	uid, ok := authn.UIDFromContext(ctx)
	if !ok || uid == "" {
		return "", apierr.New(connect.CodeUnauthenticated, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "unauthenticated")
	}
	var enabled func(string, string) bool
	if s.flags != nil {
		enabled = s.flags.Enabled
	}
	if err := flags.Guard(ctx, enabled, uid, ContentChallengesFlagName); err != nil {
		return "", err
	}
	return uid, nil
}

// canSee reports whether uid may see the post by the GetPost rules: only then may they review a challenge on it, so a
// private community's or a protected account's post, or one whose author blocked them, never reaches them this way.
func (s *ChallengeServer) canSee(ctx context.Context, uid, postID string) (bool, error) {
	_, err := s.posts.GetForViewer(ctx, uid, postID)
	var ae *apierr.Error
	if errors.As(err, &ae) && ae.Code == connect.CodeNotFound {
		return false, nil
	}
	return err == nil, err
}

func (s *ChallengeServer) CreateChallenge(ctx context.Context, req *connect.Request[moderationv1.CreateChallengeRequest]) (*connect.Response[moderationv1.CreateChallengeResponse], error) {
	uid, err := s.guard(ctx)
	if err != nil {
		return nil, err
	}
	m := req.Msg
	if !idempotency.KeyFormatValid(m.GetIdempotencyKey()) {
		return nil, apierr.Validation("idempotency_key", "idempotency_key must be 16-64 characters of [A-Za-z0-9_-]")
	}
	if !postIDPattern.MatchString(m.GetPostId()) {
		return nil, apierr.Validation("post_id", "post_id must be a 19-digit post id")
	}
	proposed, ok := contentLabelFromProto(m.GetProposedLabel())
	if !ok {
		return nil, apierr.Validation("proposed_label", "choose a valid proposed_label")
	}
	links, err := ValidateEvidenceLinks(m.GetEvidenceLinks())
	if err != nil {
		return nil, err
	}
	if s.dailyCap != nil {
		if !s.dailyCap.Allow(uid) {
			return nil, apierr.New(connect.CodeResourceExhausted, commonv1.ErrorReason_ERROR_REASON_RATE_LIMITED,
				"daily challenge limit reached").WithMeta("limit", "challenges_daily")
		}
	}
	// Only a challenge this call opened uses up the day's allowance: not a refused one, nor a retry's replay.
	opened := false
	defer func() {
		if s.dailyCap != nil && !opened {
			s.dailyCap.Refund(uid, 1)
		}
	}()
	p, err := s.posts.GetForViewer(ctx, uid, m.GetPostId())
	if err != nil {
		return nil, err
	}
	if p.AuthorID == uid {
		return nil, apierr.Validation("post_id", "you cannot challenge your own post")
	}
	if p.ContentLabel == proposed {
		return nil, apierr.Validation("proposed_label", "proposed_label matches the current label")
	}
	now := s.now().UTC()
	created, replay, err := s.store.CreateChallenge(ctx, Challenge{
		ID:             s.ids.Generate(),
		PostID:         p.ID,
		PostAuthorID:   p.AuthorID,
		ChallengerID:   uid,
		IdempotencyKey: m.GetIdempotencyKey(),
		CurrentLabel:   p.ContentLabel,
		ProposedLabel:  proposed,
		EvidenceLinks:  links,
		Status:         ChallengeStatusOpen,
		Stage:          ChallengeStageAuthorResponse,
		CreatedAt:      now,
		UpdatedAt:      now,
	}, func(ctx context.Context, reviewer string) (bool, error) { return s.canSee(ctx, reviewer, p.ID) })
	if err != nil {
		return nil, err
	}
	opened = !replay
	return connect.NewResponse(&moderationv1.CreateChallengeResponse{Challenge: created.toProto()}), nil
}

func (s *ChallengeServer) RespondToChallenge(ctx context.Context, req *connect.Request[moderationv1.RespondToChallengeRequest]) (*connect.Response[moderationv1.RespondToChallengeResponse], error) {
	uid, err := s.guard(ctx)
	if err != nil {
		return nil, err
	}
	m := req.Msg
	if !idempotency.KeyFormatValid(m.GetIdempotencyKey()) {
		return nil, apierr.Validation("idempotency_key", "idempotency_key must be 16-64 characters of [A-Za-z0-9_-]")
	}
	if !postIDPattern.MatchString(m.GetChallengeId()) {
		return nil, apierr.Validation("challenge_id", "challenge_id must be a 19-digit id")
	}
	// The note is shown publicly as the author's response: bounded like other user text (audit L13).
	if n := utf8.RuneCountInString(m.GetResponseNote()); n > maxChallengeNoteRunes || !utf8.ValidString(m.GetResponseNote()) {
		return nil, apierr.Validation("response_note", fmt.Sprintf("response_note must be valid text of at most %d characters", maxChallengeNoteRunes))
	}
	updated, err := s.store.RespondToChallenge(ctx, m.GetChallengeId(), uid, m.GetIdempotencyKey(), m.GetAcceptProposedLabel(), m.GetResponseNote(), s.now())
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&moderationv1.RespondToChallengeResponse{Challenge: updated.toProto()}), nil
}

func (s *ChallengeServer) VoteChallenge(ctx context.Context, req *connect.Request[moderationv1.VoteChallengeRequest]) (*connect.Response[moderationv1.VoteChallengeResponse], error) {
	uid, err := s.guard(ctx)
	if err != nil {
		return nil, err
	}
	m := req.Msg
	if !idempotency.KeyFormatValid(m.GetIdempotencyKey()) {
		return nil, apierr.Validation("idempotency_key", "idempotency_key must be 16-64 characters of [A-Za-z0-9_-]")
	}
	if !postIDPattern.MatchString(m.GetChallengeId()) {
		return nil, apierr.Validation("challenge_id", "challenge_id must be a 19-digit id")
	}
	var vote ChallengeVoteValue
	switch m.GetVote() {
	case moderationv1.ChallengeVoteValue_CHALLENGE_VOTE_VALUE_UPHOLD:
		vote = ChallengeVoteUphold
	case moderationv1.ChallengeVoteValue_CHALLENGE_VOTE_VALUE_REJECT:
		vote = ChallengeVoteReject
	default:
		return nil, apierr.Validation("vote", "vote must be UPHOLD or REJECT")
	}
	c, err := s.store.GetChallenge(ctx, m.GetChallengeId())
	if err != nil {
		return nil, err
	}
	// Checked again at the vote: the account may have been blocked, or have left the community, since it was sampled.
	if ok, err := s.canSee(ctx, uid, c.PostID); err != nil {
		return nil, err
	} else if !ok {
		return nil, errChallengeNotFound()
	}
	updated, err := s.store.VoteChallenge(ctx, m.GetChallengeId(), uid, vote, s.now())
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&moderationv1.VoteChallengeResponse{Challenge: updated.toProto()}), nil
}

func (s *ChallengeServer) GetPostModLog(ctx context.Context, req *connect.Request[moderationv1.GetPostModLogRequest]) (*connect.Response[moderationv1.GetPostModLogResponse], error) {
	uid, err := s.guard(ctx)
	if err != nil {
		return nil, err
	}
	m := req.Msg
	if !postIDPattern.MatchString(m.GetPostId()) {
		return nil, apierr.Validation("post_id", "post_id must be a 19-digit post id")
	}
	if _, err := s.posts.GetForViewer(ctx, uid, m.GetPostId()); err != nil {
		return nil, err
	}
	page, err := s.store.GetPostModLog(ctx, m.GetPostId(), int(m.GetPageSize()), m.GetPageToken())
	if errors.Is(err, ErrBadPageToken) {
		return nil, apierr.Validation("page_token", "page_token is not valid")
	}
	if err != nil {
		return nil, err
	}
	resp := &moderationv1.GetPostModLogResponse{NextPageToken: page.Next}
	for _, e := range page.Entries {
		resp.Entries = append(resp.Entries, e.toProto())
	}
	if page.Active != nil {
		resp.ActiveChallenge = page.Active.toProto()
	}
	return connect.NewResponse(resp), nil
}

func (s *ChallengeServer) ListPendingChallenges(ctx context.Context, req *connect.Request[moderationv1.ListPendingChallengesRequest]) (*connect.Response[moderationv1.ListPendingChallengesResponse], error) {
	uid, err := s.guard(ctx)
	if err != nil {
		return nil, err
	}
	list, err := s.store.ListPendingChallenges(ctx, uid, int(req.Msg.GetPageSize()))
	if err != nil {
		return nil, err
	}
	resp := &moderationv1.ListPendingChallengesResponse{}
	for _, c := range list {
		if ok, err := s.canSee(ctx, uid, c.PostID); err != nil {
			return nil, err
		} else if !ok {
			continue
		}
		resp.Challenges = append(resp.Challenges, c.toProto())
	}
	return connect.NewResponse(resp), nil
}
