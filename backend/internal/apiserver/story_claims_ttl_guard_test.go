package apiserver

// The storyVoteClaims TTL bounds how long Full Story keeps the keyed device and network hashes of a vote, and the code
// stamps expireAt on every claim. This guard keeps the Terraform `ttl_fields` entry and the code's collection and field
// names in step, so a rename on either side fails here rather than keeping claims for ever. (It reads the module's
// default; applying it comes later.)

import (
	"os"
	"path/filepath"
	"regexp"
	"testing"
)

func TestStoryVoteClaimsTTLFieldIsInTerraform(t *testing.T) {
	raw, err := os.ReadFile(filepath.Join("..", "..", "..", "infra", "terraform", "modules", "firestore", "variables.tf"))
	if err != nil {
		t.Fatal(err)
	}
	m := regexp.MustCompile(`(?s)story_vote_claims_expire_at\s*=\s*\{\s*collection\s*=\s*"([^"]+)"\s*field\s*=\s*"([^"]+)"\s*\}`).FindSubmatch(raw)
	if m == nil {
		t.Fatal("variables.tf has no story_vote_claims_expire_at entry in ttl_fields")
	}
	if string(m[1]) != "storyVoteClaims" || string(m[2]) != "expireAt" {
		t.Errorf("ttl entry = %s.%s, want storyVoteClaims.expireAt", m[1], m[2])
	}
	repo, err := os.ReadFile(filepath.Join("..", "stories", "repo.go"))
	if err != nil {
		t.Fatal(err)
	}
	rules, err := os.ReadFile(filepath.Join("..", "stories", "rules.go"))
	if err != nil {
		t.Fatal(err)
	}
	if !regexp.MustCompile(`"storyVoteClaims"`).Match(repo) || !regexp.MustCompile(`ExpireAt\s+time\.Time\s+`+"`"+`firestore:"expireAt"`).Match(rules) {
		t.Error("stories no longer writes storyVoteClaims.expireAt")
	}
}
