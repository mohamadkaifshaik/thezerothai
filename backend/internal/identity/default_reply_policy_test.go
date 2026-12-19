package identity

import (
	"testing"

	identityv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/identity/v1"
)

func TestDefaultReplyPolicy_LimitsRepliesDerivation(t *testing.T) {
	if DefaultReplyPolicyEveryone.Restricted() {
		t.Fatal("EVERYONE should not be restricted")
	}
	if !DefaultReplyPolicyFollowing.Restricted() {
		t.Fatal("FOLLOWING should be restricted")
	}
	if !DefaultReplyPolicyMentionedOnly.Restricted() {
		t.Fatal("MENTIONED_ONLY should be restricted")
	}

	pbEveryone := toProtoProfile(Profile{UserID: "u1", DefaultReplyPolicy: DefaultReplyPolicyEveryone})
	if pbEveryone.GetLimitsReplies() {
		t.Fatal("expected LimitsReplies=false for EVERYONE")
	}
	pbFollowing := toProtoProfile(Profile{UserID: "u1", DefaultReplyPolicy: DefaultReplyPolicyFollowing})
	if !pbFollowing.GetLimitsReplies() || pbFollowing.GetDefaultReplyPolicy() != identityv1.DefaultReplyPolicy_DEFAULT_REPLY_POLICY_FOLLOWING {
		t.Fatalf("got LimitsReplies=%v DefaultReplyPolicy=%v, want true / FOLLOWING",
			pbFollowing.GetLimitsReplies(), pbFollowing.GetDefaultReplyPolicy())
	}
}

func TestDefaultReplyPolicy_FromProto(t *testing.T) {
	if _, ok := defaultReplyPolicyFromProto(identityv1.DefaultReplyPolicy_DEFAULT_REPLY_POLICY_UNSPECIFIED); ok {
		t.Fatal("UNSPECIFIED should be rejected")
	}
	if got, ok := defaultReplyPolicyFromProto(identityv1.DefaultReplyPolicy_DEFAULT_REPLY_POLICY_EVERYONE); !ok || got != DefaultReplyPolicyEveryone {
		t.Fatalf("got (%q, %v), want (%q, true)", got, ok, DefaultReplyPolicyEveryone)
	}
	if got, ok := defaultReplyPolicyFromProto(identityv1.DefaultReplyPolicy_DEFAULT_REPLY_POLICY_MENTIONED_ONLY); !ok || got != DefaultReplyPolicyMentionedOnly {
		t.Fatalf("got (%q, %v), want (%q, true)", got, ok, DefaultReplyPolicyMentionedOnly)
	}
}
