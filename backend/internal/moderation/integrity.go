package moderation

import (
	"context"
	"fmt"
	"math"
	"slices"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	moderationv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/moderation/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/limits"
	"google.golang.org/protobuf/types/known/timestamppb"
)

// ReportIntegrityFlagName is the wire name of FEATURE_REPORT_INTEGRITY.
const ReportIntegrityFlagName = "report_integrity"

const (
	reporterStatsCollection = "reporterStats"
	defaultReliability      = 1.0
	minReliability          = 0.1
	maxReliability          = 2.0
	reliabilityUpheldStep   = 0.1
	reliabilityDismissStep  = 0.15
	maxClusterHashes        = 64
	clusterBurstWindow      = 5 * time.Minute
	// DefaultReportVelocityMax and DefaultReportVelocityWindow cap short bursts per reporter.
	DefaultReportVelocityMax    = 3
	DefaultReportVelocityWindow = 5 * time.Minute
)

// ReporterStats tracks historical accuracy for one reporter UID in reporterStats/{uid}.
type ReporterStats struct {
	ReliabilityWeight float64   `firestore:"reliabilityWeight"`
	UpheldCount       int       `firestore:"upheldCount"`
	DismissedCount    int       `firestore:"dismissedCount"`
	UpdatedAt         time.Time `firestore:"updatedAt"`
}

// ClampReliability clamps w into [minReliability, maxReliability], defaulting <= 0 to 1.0.
func ClampReliability(w float64) float64 {
	if w <= 0 || math.IsNaN(w) || math.IsInf(w, 0) {
		return defaultReliability
	}
	if w < minReliability {
		return minReliability
	}
	if w > maxReliability {
		return maxReliability
	}
	return math.Round(w*100) / 100
}

// EffectiveReporterWeight combines account-age weight with historical reliability.
func EffectiveReporterWeight(age ReporterAge, reliability float64) float64 {
	return math.Round(age.Weight()*ClampReliability(reliability)*100) / 100
}

// VerificationTierMultiplier returns the Phase 3 verification tier multiplier for
// weighting Phase 2 reports and Phase 4 challenges.
func VerificationTierMultiplier(tier string) float64 {
	switch tier {
	case "PHONE_VERIFIED":
		return 1.3
	case "EMAIL_VERIFIED":
		return 1.0
	case "UNVERIFIED":
		return 0.5
	default:
		return 1.0
	}
}

// EffectiveReporterWeightWithTier combines account age, historical reliability,
// and Phase 3 verification tier.
func EffectiveReporterWeightWithTier(age ReporterAge, reliability float64, tier string) float64 {
	return math.Round(age.Weight()*ClampReliability(reliability)*VerificationTierMultiplier(tier)*100) / 100
}

// ApplyOutcome adjusts reliability after a moderator resolves a case.
func (s *ReporterStats) ApplyOutcome(upheld bool, now time.Time) {
	w := ClampReliability(s.ReliabilityWeight)
	if upheld {
		s.UpheldCount++
		w += reliabilityUpheldStep
	} else {
		s.DismissedCount++
		w -= reliabilityDismissStep
	}
	s.ReliabilityWeight = ClampReliability(w)
	s.UpdatedAt = now.UTC()
}

// ClusterSummary is stored on moderationCases/{caseId} to surface coordinated bursts
// without scanning the reports collection.
type ClusterSummary struct {
	DeviceHashes      []string   `firestore:"deviceHashes,omitempty"`
	SubnetHashes      []string   `firestore:"subnetHashes,omitempty"`
	UniqueDevices     int        `firestore:"uniqueDevices,omitempty"`
	UniqueSubnets     int        `firestore:"uniqueSubnets,omitempty"`
	BurstCount5m      int        `firestore:"burstCount5m,omitempty"`
	BurstWindowStart  *time.Time `firestore:"burstWindowStart,omitempty"`
	LastBurstAt       *time.Time `firestore:"lastBurstAt,omitempty"`
	YoungAccountCount int        `firestore:"youngAccountCount,omitempty"`
	LockedDown        bool       `firestore:"lockedDown,omitempty"`
}

// Record folds one new report's hashed signals into the bounded cluster summary.
func (c *ClusterSummary) Record(deviceHash, subnetHash string, age ReporterAge, now time.Time) {
	now = now.UTC()
	if deviceHash != "" && !slices.Contains(c.DeviceHashes, deviceHash) {
		if len(c.DeviceHashes) < maxClusterHashes {
			c.DeviceHashes = append(c.DeviceHashes, deviceHash)
		}
		c.UniqueDevices++
	}
	if subnetHash != "" && !slices.Contains(c.SubnetHashes, subnetHash) {
		if len(c.SubnetHashes) < maxClusterHashes {
			c.SubnetHashes = append(c.SubnetHashes, subnetHash)
		}
		c.UniqueSubnets++
	}
	if age == ReporterUnderDay || age == ReporterUnderWeek {
		c.YoungAccountCount++
	}
	if c.BurstWindowStart == nil || now.Sub(*c.BurstWindowStart) > clusterBurstWindow {
		t := now
		c.BurstWindowStart = &t
		c.BurstCount5m = 1
	} else {
		c.BurstCount5m++
	}
	if c.BurstCount5m >= 3 {
		t := now
		c.LastBurstAt = &t
	}
}

func (c ClusterSummary) toProto() *moderationv1.ReportClusterSummary {
	if c.UniqueDevices == 0 && c.UniqueSubnets == 0 && c.BurstCount5m == 0 && c.YoungAccountCount == 0 && !c.LockedDown {
		return nil
	}
	out := &moderationv1.ReportClusterSummary{
		UniqueDevices:     int32(c.UniqueDevices),     //nolint:gosec // bounded cluster count
		UniqueSubnets:     int32(c.UniqueSubnets),     //nolint:gosec // bounded cluster count
		BurstCount_5M:     int32(c.BurstCount5m),      //nolint:gosec // bounded cluster count
		YoungAccountCount: int32(c.YoungAccountCount), //nolint:gosec // bounded cluster count
		LockedDown:        c.LockedDown,
	}
	if c.LastBurstAt != nil && !c.LastBurstAt.IsZero() {
		out.LastBurstAt = timestamppb.New(c.LastBurstAt.UTC())
	}
	return out
}

// GetReporterStats loads reporterStats/{uid}; missing docs return default reliability 1.0.
func (r *FirestoreRepo) GetReporterStats(ctx context.Context, uid string) (ReporterStats, error) {
	if r == nil || r.client == nil || uid == "" {
		return ReporterStats{ReliabilityWeight: defaultReliability}, nil
	}
	snap, err := r.client.Collection(reporterStatsCollection).Doc(uid).Get(ctx)
	if err != nil {
		if status.Code(err) == codes.NotFound {
			return ReporterStats{ReliabilityWeight: defaultReliability}, nil
		}
		return ReporterStats{}, err
	}
	var st ReporterStats
	if err := snap.DataTo(&st); err != nil {
		return ReporterStats{}, err
	}
	st.ReliabilityWeight = ClampReliability(st.ReliabilityWeight)
	return st, nil
}

// UpdateReporterOutcome updates reporterStats/{uid} after a moderator resolves a report.
func (r *FirestoreRepo) UpdateReporterOutcome(ctx context.Context, uid string, upheld bool, now time.Time) error {
	if r == nil || r.client == nil || uid == "" {
		return nil
	}
	ref := r.client.Collection(reporterStatsCollection).Doc(uid)
	return r.client.RunTransaction(ctx, func(ctx context.Context, tx *firestore.Transaction) error {
		st := ReporterStats{ReliabilityWeight: defaultReliability}
		snap, err := tx.Get(ref)
		if err != nil && status.Code(err) != codes.NotFound {
			return err
		}
		if err == nil {
			if err := snap.DataTo(&st); err != nil {
				return err
			}
		}
		st.ApplyOutcome(upheld, now)
		return tx.Set(ref, st)
	})
}

// ListOpenClusters returns the PENDING moderation cases for opsctl cluster triage, highest priority first, then oldest
// first: the order of ListCases, served by the same composite index (state, priority DESC, firstReportedAt, __name__).
// Ordering by priority alone would need an index of its own. A failed query is an error, never an empty list.
func (r *FirestoreRepo) ListOpenClusters(ctx context.Context, limit int) ([]Case, error) {
	limit = limits.Clamp(limit, DefaultListLimit, MaxListLimit)
	docs, err := r.client.Collection(casesCollection).
		Where("state", "==", string(CaseStatePending)).
		OrderBy("priority", firestore.Desc).
		OrderBy("firstReportedAt", firestore.Asc).
		OrderBy(firestore.DocumentID, firestore.Asc).
		Limit(limit).
		Documents(ctx).GetAll()
	if err != nil {
		return nil, fmt.Errorf("moderation: list open clusters: %w", err)
	}
	out := make([]Case, 0, len(docs))
	for _, s := range docs {
		var d caseDoc
		if err := s.DataTo(&d); err != nil {
			return nil, fmt.Errorf("moderation: decode case %s: %w", s.Ref.ID, err)
		}
		out = append(out, d.toCase(s.Ref.ID))
	}
	return out, nil
}
