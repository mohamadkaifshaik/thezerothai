package identity

import "testing"

// A drifted (negative) stored counter never reaches a client (Graph audit M2).
func TestToProtoProfile_ClampsNegativeCounters(t *testing.T) {
	got := toProtoProfile(Profile{UserID: "u", FollowersCount: -2, FollowingCount: -1})
	if got.GetFollowersCount() != 0 || got.GetFollowingCount() != 0 {
		t.Fatalf("counts = (%d, %d), want (0, 0)", got.GetFollowersCount(), got.GetFollowingCount())
	}
	got = toProtoProfile(Profile{UserID: "u", FollowersCount: 7, FollowingCount: 3})
	if got.GetFollowersCount() != 7 || got.GetFollowingCount() != 3 {
		t.Fatalf("counts = (%d, %d), want (7, 3)", got.GetFollowersCount(), got.GetFollowingCount())
	}
}
