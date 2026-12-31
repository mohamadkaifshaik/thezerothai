package identity

import (
	"context"
	"slices"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// AccountRiskFlag is the wire name of FEATURE_ACCOUNT_RISK.
const AccountRiskFlag = "account_risk"

// VerificationTier is the account's verification level (Phase 3).
type VerificationTier string

const (
	VerificationTierUnspecified   VerificationTier = ""
	VerificationTierUnverified    VerificationTier = "UNVERIFIED"
	VerificationTierEmailVerified VerificationTier = "EMAIL_VERIFIED"
	VerificationTierPhoneVerified VerificationTier = "PHONE_VERIFIED"
)

// WeightMultiplier returns the trust weight multiplier for Phase 2 reports and Phase 4 challenges.
func (t VerificationTier) WeightMultiplier() float64 {
	switch t {
	case VerificationTierPhoneVerified:
		return 1.3
	case VerificationTierEmailVerified:
		return 1.0
	case VerificationTierUnverified:
		return 0.5
	default:
		return 1.0
	}
}

func verificationTierToProto(t VerificationTier) commonv1.VerificationTier {
	switch t {
	case VerificationTierUnverified:
		return commonv1.VerificationTier_VERIFICATION_TIER_UNVERIFIED
	case VerificationTierEmailVerified:
		return commonv1.VerificationTier_VERIFICATION_TIER_EMAIL_VERIFIED
	case VerificationTierPhoneVerified:
		return commonv1.VerificationTier_VERIFICATION_TIER_PHONE_VERIFIED
	default:
		return commonv1.VerificationTier_VERIFICATION_TIER_UNSPECIFIED
	}
}

const (
	riskSignalsCollection = "riskSignals"
	riskSignalTTL         = 7 * 24 * time.Hour
	maxSignalAccounts     = 10
	// RiskFlagThreshold is the heuristic score (>= 70) at which an account is flagged for operator review.
	// Accounts are NEVER auto-banned.
	RiskFlagThreshold = 70
)

// RiskInputs are existing lightweight signals for heuristic sybil/bot scoring (no ML).
type RiskInputs struct {
	AccountAge         time.Duration
	Tier               VerificationTier
	DeviceClusterCount int
	SubnetClusterCount int
	ContentRepeatCount int
	HighVelocity       bool
}

// RiskAssessment is the deterministic output of ComputeRiskScore.
type RiskAssessment struct {
	Score            int
	Flags            []string
	FlaggedForReview bool
}

// ComputeRiskScore evaluates heuristic sybil signals into a 0..100 score.
// High scores flag accounts for operator review only — never auto-bans.
func ComputeRiskScore(in RiskInputs) RiskAssessment {
	score := 0
	var flags []string
	switch {
	case in.AccountAge > 0 && in.AccountAge < 24*time.Hour:
		score += 25
		flags = append(flags, "new_account_24h")
	case in.AccountAge > 0 && in.AccountAge < 7*24*time.Hour:
		score += 10
		flags = append(flags, "new_account_7d")
	}
	if in.DeviceClusterCount >= 3 {
		score += 30
		flags = append(flags, "shared_device_cluster")
	}
	if in.SubnetClusterCount >= 5 {
		score += 20
		flags = append(flags, "shared_subnet_cluster")
	}
	if in.ContentRepeatCount >= 3 {
		score += 25
		flags = append(flags, "duplicate_content_burst")
	}
	if in.HighVelocity {
		score += 15
		flags = append(flags, "high_velocity")
	}
	switch in.Tier {
	case VerificationTierPhoneVerified:
		score -= 15
	case VerificationTierEmailVerified:
		score -= 5
	}
	if score < 0 {
		score = 0
	}
	if score > 100 {
		score = 100
	}
	return RiskAssessment{
		Score:            score,
		Flags:            flags,
		FlaggedForReview: score >= RiskFlagThreshold,
	}
}

type riskSignalDoc struct {
	Kind      string    `firestore:"kind"`
	Count     int       `firestore:"count"`
	Accounts  []string  `firestore:"accounts,omitempty"` // logger.HashUID of up to maxSignalAccounts of the counted accounts
	UpdatedAt time.Time `firestore:"updatedAt"`
	ExpireAt  time.Time `firestore:"expireAt"`
}

// RecordRiskSignal increments a TTL-backed riskSignals/{hash} counter and returns the new distinct-UID count.
// The accounts it tells apart are stored as keyed hashes only: the collection is outside the account erasure and export.
// Past maxSignalAccounts the count is of signals, not accounts. Safe no-op (returns 0, nil) if hash is empty.
func (r *FirestoreRepo) RecordRiskSignal(ctx context.Context, kind, hash, uid string, now time.Time) (int, error) {
	if r == nil || r.client == nil || hash == "" {
		return 0, nil
	}
	now = now.UTC()
	ref := r.client.Collection(riskSignalsCollection).Doc(hash)
	var count int
	err := r.client.RunTransaction(ctx, func(ctx context.Context, tx *firestore.Transaction) error {
		d := riskSignalDoc{Kind: kind}
		snap, err := tx.Get(ref)
		if err != nil && status.Code(err) != codes.NotFound {
			return err
		}
		if err == nil {
			if err := snap.DataTo(&d); err != nil {
				return err
			}
		}
		if account := logger.HashUID(uid); uid != "" && !slices.Contains(d.Accounts, account) {
			if len(d.Accounts) < maxSignalAccounts {
				d.Accounts = append(d.Accounts, account)
			}
			d.Count++
		} else if uid == "" {
			d.Count++
		}
		d.UpdatedAt = now
		d.ExpireAt = now.Add(riskSignalTTL)
		count = d.Count
		return tx.Set(ref, d)
	})
	return count, err
}
