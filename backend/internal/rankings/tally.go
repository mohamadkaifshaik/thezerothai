// tally.go: what a creator's day is made of, so that only its best posts count and the people behind it can be counted.
package rankings

import (
	"cmp"
	"maps"
	"slices"
)

const (
	// maxTallyItems bounds the day's document. A new post takes the place of the one with the fewest points.
	maxTallyItems = 200
	// maxTallyPeople is how many of a day's people are kept: MinPeopleForRank, and room for some to undo what they did.
	maxTallyPeople = 3 * MinPeopleForRank
)

// Tally is the detail behind a DailyScore's Breakdown. It names people who read, watched or saved something, so it never
// leaves the server.
type Tally struct {
	// Items are the points of each post, video and article.
	Items map[string]ScoreBreakdown `firestore:"items,omitempty"`
	// People are those who responded, with how many of their awards still count.
	People map[string]int64 `firestore:"people,omitempty"`
	// Partial is set on a day that already had points when the tally came: Before holds those of its posts, videos and
	// articles, and who gave them is not known.
	Partial bool            `firestore:"partial,omitempty"`
	Before  *ScoreBreakdown `firestore:"before,omitempty"`
}

// award adds p to the day.
func (d *DailyScore) award(p RecordEventParams) {
	d.startTally()
	if p.Kind == EventPlanCheckIn {
		d.Breakdown.Add(p.Delta)
	} else {
		item, ok := d.Tally.Items[p.ContentID]
		if !ok && len(d.Tally.Items) >= maxTallyItems {
			ranked := d.rankedItems()
			delete(d.Tally.Items, ranked[len(ranked)-1])
		}
		item.Add(p.Delta)
		d.Tally.Items[p.ContentID] = item
		d.recount()
	}
	if _, ok := d.Tally.People[p.ActorUID]; ok || len(d.Tally.People) < maxTallyPeople {
		d.Tally.People[p.ActorUID]++
	}
}

// revoke takes le back from the day.
func (d *DailyScore) revoke(le LedgerEntry) {
	d.startTally()
	if le.Kind == EventPlanCheckIn {
		d.Breakdown.Sub(le.Delta)
	} else {
		if item, ok := d.Tally.Items[le.ContentID]; ok {
			item.Sub(le.Delta)
			d.Tally.Items[le.ContentID] = item
			if item.TotalPoints == 0 {
				delete(d.Tally.Items, le.ContentID)
			}
		} else if d.Tally.Before != nil {
			d.Tally.Before.Sub(le.Delta)
		}
		d.recount()
	}
	if n, ok := d.Tally.People[le.ActorUID]; ok {
		if n <= 1 {
			delete(d.Tally.People, le.ActorUID)
		} else {
			d.Tally.People[le.ActorUID] = n - 1
		}
	}
}

// startTally readies the tally, taking over the points of a day that was begun without one. A day that has items has a tally,
// also when none of its kept people (maxTallyPeople) are left: its points go with their items, not to Before.
func (d *DailyScore) startTally() {
	if d.hasUnknownPeople() && !d.Tally.Partial && len(d.Tally.Items) == 0 {
		before := d.Breakdown
		before.PlansPoints, before.PlansCount = 0, 0
		before.TotalPoints = before.VideosPoints + before.ArticlesPoints + before.PostsPoints
		d.Tally.Partial, d.Tally.Before = true, &before
	}
	if d.Tally.Items == nil {
		d.Tally.Items = map[string]ScoreBreakdown{}
	}
	if d.Tally.People == nil {
		d.Tally.People = map[string]int64{}
	}
}

// hasUnknownPeople is true for a day some of whose points were scored before the people were kept.
func (d *DailyScore) hasUnknownPeople() bool {
	return d.Tally.Partial || (d.Breakdown.TotalPoints > 0 && len(d.Tally.People) == 0)
}

// rankedItems are the day's posts, videos and articles, the most points first.
func (d *DailyScore) rankedItems() []string {
	return slices.SortedFunc(maps.Keys(d.Tally.Items), func(a, b string) int {
		return cmp.Or(cmp.Compare(d.Tally.Items[b].TotalPoints, d.Tally.Items[a].TotalPoints), cmp.Compare(a, b))
	})
}

// recount works out the Breakdown: the plans, the best MaxItemsPerDay of the rest, and what was there before the tally.
func (d *DailyScore) recount() {
	b := ScoreBreakdown{PlansPoints: d.Breakdown.PlansPoints, PlansCount: d.Breakdown.PlansCount, TotalPoints: d.Breakdown.PlansPoints}
	if d.Tally.Before != nil {
		b.Add(*d.Tally.Before)
	}
	ranked := d.rankedItems()
	for _, id := range ranked[:min(len(ranked), MaxItemsPerDay)] {
		b.Add(d.Tally.Items[id])
	}
	d.Breakdown = b
}
