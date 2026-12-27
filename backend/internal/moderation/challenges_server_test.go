package moderation

import (
	"context"
	"errors"
	"slices"
	"testing"
	"time"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	moderationv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/moderation/v1"
	postsv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/posts/v1"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
)

const challengedPost = "1234567890123456789"

// audiencePosts shows every post to the uids in it and to nobody else.
type audiencePosts []string

func (a audiencePosts) GetForViewer(_ context.Context, uid, id string) (*posts.Post, error) {
	if !slices.Contains(a, uid) {
		return nil, apierr.New(connect.CodeNotFound, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "post not found")
	}
	return &posts.Post{ID: id, AuthorID: "author", ContentLabel: posts.ContentLabelRumor}, nil
}

// pendingStore holds one pending challenge and asks the filter about each of its reviewers.
type pendingStore struct {
	noteStore
	reviewers, sampled []string
	votes              int
	replay             bool
}

func (s *pendingStore) CreateChallenge(ctx context.Context, c Challenge, may ReviewerFilter) (Challenge, bool, error) {
	for _, r := range s.reviewers {
		ok, err := may(ctx, r)
		if err != nil {
			return Challenge{}, false, err
		}
		if ok {
			s.sampled = append(s.sampled, r)
		}
	}
	return c, s.replay, nil
}

func (s *pendingStore) GetChallenge(_ context.Context, id string) (Challenge, error) {
	return Challenge{ID: id, PostID: challengedPost}, nil
}

func (s *pendingStore) ListPendingChallenges(context.Context, string, int) ([]Challenge, error) {
	return []Challenge{{ID: "1", PostID: challengedPost, AuthorResponse: "private words"}}, nil
}

func (s *pendingStore) VoteChallenge(context.Context, string, string, ChallengeVoteValue, time.Time) (Challenge, error) {
	s.votes++
	return Challenge{}, nil
}

func asReader(uid string) context.Context {
	return authn.WithClaims(context.Background(), authn.Claims{UID: uid, SignInProvider: authn.SignInProviderGoogle})
}

func createReq(key string) *connect.Request[moderationv1.CreateChallengeRequest] {
	return connect.NewRequest(&moderationv1.CreateChallengeRequest{
		IdempotencyKey: key, PostId: challengedPost, ProposedLabel: postsv1.ContentLabel_CONTENT_LABEL_FACT,
		EvidenceLinks: []string{"https://example.com/a"},
	})
}

// A post its reviewer may not see (a private community, a protected account, a block) never reaches them: not when the
// reviewers are picked, not in their list, and not through a vote.
func TestChallenge_ReviewersMustSeeThePost(t *testing.T) {
	store := &pendingStore{reviewers: []string{"member", "outsider"}}
	s := NewChallengeServer(store, audiencePosts{"challenger", "member"}, allFlags{})
	if _, err := s.CreateChallenge(asReader("challenger"), createReq("key-0123456789abcdef")); err != nil {
		t.Fatal(err)
	}
	if !slices.Equal(store.sampled, []string{"member"}) {
		t.Errorf("sampled = %v, want only the member", store.sampled)
	}
	vote := func(uid string) error {
		_, err := s.VoteChallenge(asReader(uid), connect.NewRequest(&moderationv1.VoteChallengeRequest{
			IdempotencyKey: "key-0123456789abcdef", ChallengeId: challengedPost, Vote: moderationv1.ChallengeVoteValue_CHALLENGE_VOTE_VALUE_UPHOLD,
		}))
		return err
	}
	for uid, want := range map[string]int{"member": 1, "outsider": 0} {
		got, err := s.ListPendingChallenges(asReader(uid), connect.NewRequest(&moderationv1.ListPendingChallengesRequest{}))
		if err != nil || len(got.Msg.GetChallenges()) != want {
			t.Errorf("%s lists %v, %v; want %d", uid, got, err, want)
		}
		var ae *apierr.Error
		if err := vote(uid); (err == nil) != (want == 1) || (err != nil && (!errors.As(err, &ae) || ae.Code != connect.CodeNotFound)) {
			t.Errorf("%s votes: %v", uid, err)
		}
	}
	if store.votes != 1 {
		t.Errorf("votes stored = %d, want 1", store.votes)
	}
}

// The day's allowance counts challenges opened, not retries answered with the first one.
func TestCreateChallenge_ReplayIsNotCounted(t *testing.T) {
	store := &pendingStore{replay: true}
	s := NewChallengeServer(store, audiencePosts{"challenger"}, allFlags{})
	for range challengesPerDayLimit + 1 {
		if _, err := s.CreateChallenge(asReader("challenger"), createReq("key-0123456789abcdef")); err != nil {
			t.Fatalf("a replay was refused: %v", err)
		}
	}
	store.replay = false
	for range challengesPerDayLimit {
		if _, err := s.CreateChallenge(asReader("challenger"), createReq("key-0123456789abcdef")); err != nil {
			t.Fatal(err)
		}
	}
	if _, err := s.CreateChallenge(asReader("challenger"), createReq("key-0123456789abcdef")); err == nil {
		t.Fatal("the daily limit no longer holds")
	}
}
