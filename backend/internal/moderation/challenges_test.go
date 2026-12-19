package moderation

import (
	"testing"
	"time"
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
	links, err := ValidateEvidenceLinks([]string{"https://reuters.com/a", "https://reuters.com/a"})
	if err != nil || len(links) != 1 {
		t.Fatalf("deduped links = (%v, %v), want 1 link", links, err)
	}
}
