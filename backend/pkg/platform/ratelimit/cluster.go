package ratelimit

import "time"

// ClusterLimiter enforces secondary in-memory token buckets keyed on device
// cluster hash and risk tier (Phase 3, FEATURE_ACCOUNT_RISK) so coordinated
// fake accounts sharing a device/subnet are throttled while normal low-risk
// users keep standard limits.
type ClusterLimiter struct {
	device   *Limiter
	highRisk *Limiter
}

// NewClusterLimiter creates a ClusterLimiter with per-device and high-risk
// cluster budgets (requests per minute).
func NewClusterLimiter(devicePerMin, highRiskPerMin int, idleTTL time.Duration) *ClusterLimiter {
	return &ClusterLimiter{
		device:   NewLimiter(devicePerMin, idleTTL),
		highRisk: NewLimiter(highRiskPerMin, idleTTL),
	}
}

// Allow checks the device-hash bucket (if deviceHash != "") and, when
// riskScore >= highRiskThreshold (e.g. 70), the stricter high-risk bucket keyed
// on riskKey (typically uid or deviceHash). Normal low-risk users with no
// shared device pressure pass without extra throttling.
func (c *ClusterLimiter) Allow(deviceHash, riskKey string, riskScore, highRiskThreshold int) (bool, time.Duration, string) {
	if c == nil {
		return true, 0, ""
	}
	if deviceHash != "" && c.device != nil {
		if ok, wait := c.device.Allow("device:" + deviceHash); !ok {
			return false, wait, "device_cluster"
		}
	}
	if riskScore >= highRiskThreshold && highRiskThreshold > 0 && riskKey != "" && c.highRisk != nil {
		if ok, wait := c.highRisk.Allow("risk:" + riskKey); !ok {
			return false, wait, "high_risk_cluster"
		}
	}
	return true, 0, ""
}
