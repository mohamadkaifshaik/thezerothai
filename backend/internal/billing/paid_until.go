package billing

import "time"

// PaidUntil is when the paid access proven by a verified snapshot ends: the
// latest AccessUntil among grants that make EffectiveTier Plus or Premium at
// the snapshot's verification time. It is false when the snapshot proves no
// paid access. Only this instant leaves billing (as users/{uid}.plusUntil);
// grants and identifiers stay private.
func PaidUntil(b Binding, s Snapshot) (time.Time, bool) {
	tier, err := EffectiveTier(b, s, s.VerifiedAt)
	if err != nil || (tier != TierPlus && tier != TierPremium) {
		return time.Time{}, false
	}
	var until time.Time
	for _, grant := range s.Grants {
		switch grant.Entitlement {
		case PlusEntitlement, PremiumEntitlement, ProEntitlement:
			if s.VerifiedAt.Before(grant.AccessUntil) && grant.AccessUntil.After(until) {
				until = grant.AccessUntil
			}
		}
	}
	return until, !until.IsZero()
}
