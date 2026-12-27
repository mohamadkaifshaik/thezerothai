package moderation

import (
	"strings"
	"testing"
	"time"

	moderationv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/moderation/v1"
	postsv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/posts/v1"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
)

func TestChallengeLifecycle_AuthorAndPeerConsensus(t *testing.T) {
	now := time.Date(2026, 12, 19, 12, 0, 0, 0, time.UTC)

	// Path 1: Author accepts -> immediately UPHELD & CLOSED.
	c1 := Challenge{Status: ChallengeStatusOpen, Stage: ChallengeStageAuthorResponse}
	c1.ApplyAuthorResponse(true, "Good catch", now)
	if c1.Status != ChallengeStatusUpheld || c1.Stage != ChallengeStageClosed {
		t.Fatalf("author accept = (%s, %s), want (UPHELD, CLOSED)", c1.Status, c1.Stage)
	}

	// Path 2: Author disputes -> PEER_VALIDATION -> 2/3 consensus UPHELD.
	c2 := Challenge{Status: ChallengeStatusOpen, Stage: ChallengeStageAuthorResponse}
	c2.ApplyAuthorResponse(false, "I stand by it", now)
	if c2.Stage != ChallengeStagePeerValidation {
		t.Fatalf("after dispute stage = %s, want PEER_VALIDATION", c2.Stage)
	}
	if c2.ApplyPeerVote(ChallengeVoteUphold, now) {
		t.Fatal("should not resolve on 1 vote")
	}
	if c2.ApplyPeerVote(ChallengeVoteReject, now) {
		t.Fatal("should not resolve on 2 votes")
	}
	if !c2.ApplyPeerVote(ChallengeVoteUphold, now) {
		t.Fatal("expected resolution at 3 votes with 2/3 uphold consensus")
	}
	if c2.Status != ChallengeStatusUpheld || c2.Stage != ChallengeStageClosed {
		t.Fatalf("peer consensus = (%s, %s), want (UPHELD, CLOSED)", c2.Status, c2.Stage)
	}
}

func TestValidateEvidenceLinks(t *testing.T) {
	if _, err := ValidateEvidenceLinks(nil); err == nil {
		t.Fatal("expected error for empty links")
	}
	if _, err := ValidateEvidenceLinks([]string{"ftp://example.com"}); err == nil {
		t.Fatal("expected error for non-http scheme")
	}
	for _, l := range []string{"http://localhost/a", "http://127.0.0.1/a", "https://192.168.1.4/a", "http://[::1]/a", "https://intranet/a", "https://db.internal/a"} {
		if _, err := ValidateEvidenceLinks([]string{l}); err == nil {
			t.Errorf("%s was accepted", l)
		}
	}
	links, err := ValidateEvidenceLinks([]string{"https://reuters.com/a", "https://reuters.com/a"})
	if err != nil || len(links) != 1 {
		t.Fatalf("deduped links = (%v, %v), want 1 link", links, err)
	}
}

// A settled challenge says which label the post has now, who decided, and the votes only when readers did.
func TestModLogEntry_Resolved(t *testing.T) {
	at := time.Date(2026, 12, 21, 9, 0, 0, 0, time.UTC)
	c := Challenge{CurrentLabel: posts.ContentLabelRumor, ProposedLabel: posts.ContentLabelFact, UpholdVotes: 1, RejectVotes: 3}
	c.Status = ChallengeStatusRejected
	kept := c.logResolved(ModLogByReaders, at).toProto()
	if kept.GetLabelChanged() || kept.GetLabel() != postsv1.ContentLabel_CONTENT_LABEL_RUMOR || kept.GetUpholdVotes() != 1 || kept.GetRejectVotes() != 3 ||
		kept.GetDecidedBy() != moderationv1.ModLogDecider_MOD_LOG_DECIDER_READERS {
		t.Fatalf("kept = %v", kept)
	}
	c.Status = ChallengeStatusUpheld
	changed := c.logResolved(ModLogByModerator, at).toProto()
	if !changed.GetLabelChanged() || changed.GetLabel() != postsv1.ContentLabel_CONTENT_LABEL_FACT || changed.GetUpholdVotes() != 0 || changed.GetRejectVotes() != 0 {
		t.Fatalf("changed = %v", changed)
	}
	c.AuthorResponse, c.OperatorNote = "", "private"
	if got := c.logReplied(at).toProto(); got.GetKind() != moderationv1.ModLogKind_MOD_LOG_KIND_AUTHOR_REPLIED || got.GetText() != "" {
		t.Fatalf("a wordless reply = %v", got)
	}
	if strings.Contains(c.toProto().String(), "private") {
		t.Fatal("the operator's note is on the wire")
	}
}
