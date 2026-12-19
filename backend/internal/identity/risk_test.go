package identity

import (
	"testing"
	"time"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
)

func TestComputeRiskScore_HeuristicsAndThresholds(t *testing.T) {
	// Normal established email-verified user: score 0, not flagged.
	normal := ComputeRiskScore(RiskInputs{
		AccountAge: 60 * 24 * time.Hour,
		Tier:       VerificationTierEmailVerified,
	})
	if normal.Score != 0 || normal.FlaggedForReview {
		t.Fatalf("normal user = %+v, want score 0 and not flagged", normal)
	}

	// Clustered new fake accounts: flagged for operator review, never auto-banned.
	sybil := ComputeRiskScore(RiskInputs{
		AccountAge:         2 * time.Hour,
		Tier:               VerificationTierUnverified,
		DeviceClusterCount: 4,
		SubnetClusterCount: 6,
		ContentRepeatCount: 3,
		HighVelocity:       true,
	})
	if sybil.Score < RiskFlagThreshold || !sybil.FlaggedForReview {
		t.Fatalf("sybil cluster = %+v, want score >= %d and FlaggedForReview=true", sybil, RiskFlagThreshold)
	}
	if len(sybil.Flags) < 4 {
		t.Fatalf("expected multiple heuristic flags, got %v", sybil.Flags)
	}

	// Phone-verified multiplier > email > unverified.
	if !(VerificationTierPhoneVerified.WeightMultiplier() > VerificationTierEmailVerified.WeightMultiplier() &&
		VerificationTierEmailVerified.WeightMultiplier() > VerificationTierUnverified.WeightMultiplier()) {
		t.Fatal("tier weight multipliers not strictly ordered")
	}

	pb := toProtoProfile(Profile{UserID: "u1", VerificationTier: VerificationTierPhoneVerified})
	if pb.GetVerificationTier() != commonv1.VerificationTier_VERIFICATION_TIER_PHONE_VERIFIED {
		t.Fatalf("proto VerificationTier = %v, want PHONE_VERIFIED", pb.GetVerificationTier())
	}
}
