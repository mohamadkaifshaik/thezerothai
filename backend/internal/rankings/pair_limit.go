// pair_limit.go: how much one person can give one creator. It keeps a few friends from carrying anyone.
package rankings

import (
	"maps"
	"slices"
	"time"
)

const (
	// pairLimitDays is the window of MaxPointsPerActorPerCreatorPerWeek: any 7 IST days, not a calendar week.
	pairLimitDays = 7
	// pairLimitTTL keeps the limits' document until its last day has left the window.
	pairLimitTTL = (pairLimitDays + 1) * 24 * time.Hour
)

// PairDay is what one person gave one creator on one IST day. Undone awards stay in it, so like/unlike loops use up the room.
type PairDay struct {
	// Points counts every award, Content only those for posts, videos and articles.
	Points  int64 `firestore:"points"`
	Content int64 `firestore:"content,omitempty"`
	// Items are the posts, videos and articles the person gave points to.
	Items []string `firestore:"items,omitempty"`
}

// pairAllows says whether p fits what its person already gave, by day. The day's limits leave plan check-ins out: one is worth
// more than a day's points.
func pairAllows(days map[string]PairDay, p RecordEventParams) bool {
	since := pairWindowStart(p.Day)
	week := p.Delta.TotalPoints
	for day, d := range days {
		if day >= since {
			week += d.Points
		}
	}
	if week > MaxPointsPerActorPerCreatorPerWeek {
		return false
	}
	if p.Kind == EventPlanCheckIn {
		return true
	}
	today := days[p.Day]
	return today.Content+p.Delta.TotalPoints <= MaxPointsPerActorPerCreatorPerDay &&
		(len(today.Items) < MaxItemsPerDay || slices.Contains(today.Items, p.ContentID))
}

// pairAfter is days with p added and the days that left the window dropped.
func pairAfter(days map[string]PairDay, p RecordEventParams) map[string]PairDay {
	since := pairWindowStart(p.Day)
	out := maps.Clone(days)
	if out == nil {
		out = map[string]PairDay{}
	}
	maps.DeleteFunc(out, func(day string, _ PairDay) bool { return day < since })
	d := out[p.Day]
	d.Points += p.Delta.TotalPoints
	if p.Kind != EventPlanCheckIn {
		d.Content += p.Delta.TotalPoints
		if !slices.Contains(d.Items, p.ContentID) {
			d.Items = append(slices.Clone(d.Items), p.ContentID)
		}
	}
	out[p.Day] = d
	return out
}

// pairWindowStart is the first day of the window that ends on day.
func pairWindowStart(day string) string {
	t, err := time.ParseInLocation("20060102", day, istLocation)
	if err != nil {
		return ""
	}
	return t.AddDate(0, 0, 1-pairLimitDays).Format("20060102")
}
