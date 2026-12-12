package rankings

import "time"

// RegionChangeGrace is the window after a region change (made with no cooldown running) in which one more change is free:
// a mistyped city can be fixed without waiting out the 30-day cooldown.
const RegionChangeGrace = 24 * time.Hour

// ApplyRegionChange decides the profile that SetRankingRegion stores, given the stored one (nil when none; a withdrawal
// tombstone has OptedIn false) and the requested region in next (codes, names, AreaID set by the caller). It is pure so
// the Firestore transaction and the in-memory test repo share one set of rules:
//
//   - Same city as stored: the cooldown and grace carry over. RegionSince carries over while opted in; a rejoin from a
//     tombstone starts counting today.
//   - Another city, inside the grace window of an opted-in profile: allowed once; the grace is used up and a fresh 30-day
//     cooldown starts.
//   - Another city while a cooldown runs (opted in or withdrawn): ErrGeoCooldownActive. Withdrawing never resets it.
//   - Otherwise (first opt-in, or the cooldown is over): allowed; a 30-day cooldown and a 24-hour grace start.
//
// Any change of city sets RegionSince to today's IST day: points earned before it never count in the new region.
func ApplyRegionChange(cur *RankingProfile, next RankingProfile, now time.Time) (RankingProfile, error) {
	now = now.UTC()
	today := ISTDay(now)
	next.OptedIn = true
	next.UpdatedAt = now

	if cur != nil && cur.DistrictCode != "" && cur.DistrictCode == next.DistrictCode {
		next.GeoCooldownUntil = cur.GeoCooldownUntil
		next.GraceUntil = cur.GraceUntil
		if cur.OptedIn && cur.RegionSince != "" {
			next.RegionSince = cur.RegionSince
		} else {
			next.RegionSince = today
		}
		if !cur.OptedIn {
			next.GraceUntil = time.Time{}
		}
		return next, nil
	}

	switch {
	case cur != nil && cur.OptedIn && now.Before(cur.GraceUntil):
		next.GeoCooldownUntil = now.Add(GeoChangeCooldown)
		next.GraceUntil = time.Time{}
	case cur != nil && cur.DistrictCode != "" && now.Before(cur.GeoCooldownUntil):
		return RankingProfile{}, ErrGeoCooldownActive
	default:
		next.GeoCooldownUntil = now.Add(GeoChangeCooldown)
		next.GraceUntil = now.Add(RegionChangeGrace)
	}
	next.RegionSince = today
	return next, nil
}

// WithdrawalTombstone is what ClearRankingRegion leaves in place of a profile: only what the cooldown needs (the city
// and the cooldown end), with no names, state or picked area. It keeps a leave-and-rejoin from skipping the cooldown.
// No tombstone is kept when no cooldown is running (nothing to enforce).
func WithdrawalTombstone(cur *RankingProfile, now time.Time) (RankingProfile, bool) {
	if cur == nil || cur.DistrictCode == "" || !now.Before(cur.GeoCooldownUntil) {
		return RankingProfile{}, false
	}
	return RankingProfile{
		UID:              cur.UID,
		OptedIn:          false,
		DistrictCode:     cur.DistrictCode,
		GeoCooldownUntil: cur.GeoCooldownUntil,
		UpdatedAt:        now.UTC(),
	}, true
}

// CountsInRegion reports whether points scored on IST day `day` count toward the profile's current region.
func (p RankingProfile) CountsInRegion(day string) bool {
	return p.RegionSince == "" || day >= p.RegionSince
}

// RegionDays filters an IST day list down to the days that count toward the profile's current region.
func (p RankingProfile) RegionDays(days []string) []string {
	if p.RegionSince == "" {
		return days
	}
	out := make([]string, 0, len(days))
	for _, d := range days {
		if d >= p.RegionSince {
			out = append(out, d)
		}
	}
	return out
}
