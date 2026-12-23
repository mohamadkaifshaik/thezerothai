package beacons

import (
	"context"
	"testing"
	"time"
)

// The day filters of Plans and Explore: a window on start_at, and nearby one activity as well.

func TestListBeacons_Window(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	t.Run("before reaches the query", func(t *testing.T) {
		t.Parallel()
		e := newEnv()
		e.flags.on[FlagName] = true
		before := e.now.Add(24 * time.Hour)
		if _, err := e.svc.ListBeacons(ctx, testViewer, ListInput{Public: true, Before: before}); err != nil {
			t.Fatal(err)
		}
		if q := e.repo.queries[0]; !q.Before.Equal(before) || !q.From.Equal(e.now.Add(-StartedGrace)) {
			t.Errorf("query = %+v", q)
		}
	})
	t.Run("a window that ends before it starts is VALIDATION", func(t *testing.T) {
		t.Parallel()
		e := newEnv()
		e.flags.on[FlagName] = true
		_, err := e.svc.ListBeacons(ctx, testViewer, ListInput{Public: true, From: e.now.Add(48 * time.Hour), Before: e.now.Add(24 * time.Hour)})
		assertValidation(t, err, "before")
	})
}

func TestListNearby_Window(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	t.Run("both ends reach the list and the count", func(t *testing.T) {
		t.Parallel()
		e, _ := newAreaEnv(t)
		e.repo.nearby, e.repo.countN = e.nearbyRows(30), 30
		in := NearbyInput{AreaID: areaAlpha, From: e.now.Add(24 * time.Hour), Before: e.now.Add(72 * time.Hour)}
		page, err := e.svc.ListNearby(ctx, testViewer, in)
		if err != nil {
			t.Fatal(err)
		}
		for _, q := range append(append([]NearbyQuery(nil), e.repo.nqueries...), e.repo.cqueries...) {
			if !q.From.Equal(in.From) || !q.Before.Equal(in.Before) {
				t.Errorf("query = %+v", q)
			}
		}
		if len(e.repo.cqueries) != 1 || page.Count == nil || page.Count.Plans != 30 {
			t.Errorf("count = %+v after %d aggregations", page.Count, len(e.repo.cqueries))
		}
	})
	t.Run("from never reaches back past the started plans", func(t *testing.T) {
		t.Parallel()
		e, _ := newAreaEnv(t)
		if _, err := e.svc.ListNearby(ctx, testViewer, NearbyInput{AreaID: areaAlpha, From: e.now.Add(-48 * time.Hour)}); err != nil {
			t.Fatal(err)
		}
		if q := e.repo.nqueries[0]; !q.From.Equal(e.now.Add(-StartedGrace)) {
			t.Errorf("from = %v", q.From)
		}
	})
	t.Run("a window that is over is VALIDATION, before any read", func(t *testing.T) {
		t.Parallel()
		e, _ := newAreaEnv(t)
		_, err := e.svc.ListNearby(ctx, testViewer, NearbyInput{AreaID: areaAlpha, Before: e.now.Add(-24 * time.Hour)})
		assertValidation(t, err, "before")
		if len(e.repo.nqueries) != 0 {
			t.Errorf("%d reads", len(e.repo.nqueries))
		}
	})
	t.Run("a page token is good for its own filters only", func(t *testing.T) {
		t.Parallel()
		e, _ := newAreaEnv(t)
		e.repo.nearby = e.nearbyRows(30)
		in := NearbyInput{AreaID: areaAlpha, From: e.now.Add(time.Hour), Before: e.now.Add(72 * time.Hour)}
		page, err := e.svc.ListNearby(ctx, testViewer, in)
		if err != nil || page.NextPageToken == "" {
			t.Fatalf("page %+v err %v", page, err)
		}
		in.PageToken = page.NextPageToken
		if _, err := e.svc.ListNearby(ctx, testViewer, in); err != nil {
			t.Errorf("the same filters: %v", err)
		}
		for name, other := range map[string]func(*NearbyInput){
			"another day":      func(n *NearbyInput) { n.Before = n.Before.Add(24 * time.Hour) },
			"no window":        func(n *NearbyInput) { n.From, n.Before = time.Time{}, time.Time{} },
			"another activity": func(n *NearbyInput) { n.Activity = ActivityMeal },
		} {
			changed := in
			other(&changed)
			_, err := e.svc.ListNearby(ctx, testViewer, changed)
			if err == nil {
				t.Errorf("%s: want VALIDATION page_token", name)
				continue
			}
			assertValidation(t, err, "page_token")
		}
	})
}

// The fake answers every read from the start of e.repo.nearby (it has no cursor), so pages are scripted here.
type pagedNearby struct {
	*fakeRepo
	pages [][]Beacon
}

func (p *pagedNearby) ListNearby(ctx context.Context, q NearbyQuery) ([]Beacon, error) {
	if _, err := p.fakeRepo.ListNearby(ctx, q); err != nil {
		return nil, err
	}
	n := len(p.nqueries) - 1
	if n >= len(p.pages) {
		return nil, nil
	}
	return p.pages[n], nil
}

func TestListNearby_Activity(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	// rows of coffee with a meal at each index in meals.
	rows := func(e *env, n, offset int, meals ...int) []Beacon {
		out := e.nearbyRows(n + offset)[offset:]
		for i := range out {
			out[i].Activity = ActivityCoffee
		}
		for _, i := range meals {
			out[i].Activity = ActivityMeal
		}
		return out
	}
	open := func(t *testing.T, pages func(*env) [][]Beacon) (*env, *pagedNearby) {
		t.Helper()
		e, _ := newAreaEnv(t)
		repo := &pagedNearby{fakeRepo: e.repo, pages: pages(e)}
		e.deps.Repo = repo
		e.svc = New(e.deps)
		return e, repo
	}
	t.Run("one activity, counted when the reads reach the end", func(t *testing.T) {
		t.Parallel()
		e, repo := open(t, func(e *env) [][]Beacon { return [][]Beacon{rows(e, 12, 0, 1, 3, 4, 7, 9, 11)} })
		page, err := e.svc.ListNearby(ctx, testViewer, NearbyInput{AreaID: areaAlpha, Activity: ActivityMeal})
		if err != nil {
			t.Fatal(err)
		}
		if len(page.Items) != 6 || page.NextPageToken != "" || page.Count == nil || page.Count.Plans != 6 {
			t.Errorf("%d items, token %q, count %+v", len(page.Items), page.NextPageToken, page.Count)
		}
		for _, it := range page.Items {
			if it.View.Beacon.Activity != ActivityMeal {
				t.Errorf("listed %s", it.View.Beacon.Activity)
			}
		}
		if len(repo.nqueries) != 1 || len(repo.cqueries) != 0 {
			t.Errorf("%d reads, %d counts", len(repo.nqueries), len(repo.cqueries))
		}
	})
	t.Run("reads on until the page is full", func(t *testing.T) {
		t.Parallel()
		e, repo := open(t, func(e *env) [][]Beacon {
			return [][]Beacon{rows(e, maxListDocs, 0, 5), rows(e, maxListDocs, maxListDocs, 0, 1, 2, 3, 4, 5, 6)}
		})
		page, err := e.svc.ListNearby(ctx, testViewer, NearbyInput{AreaID: areaAlpha, Activity: ActivityMeal, Limit: 4})
		if err != nil {
			t.Fatal(err)
		}
		if len(page.Items) != 4 || page.NextPageToken == "" || page.Count != nil {
			t.Errorf("%d items, token %q, count %+v", len(page.Items), page.NextPageToken, page.Count)
		}
		last := repo.pages[0][maxListDocs-1]
		if q := repo.nqueries[1]; q.AfterID != last.ID || !q.AfterStartAt.Equal(last.StartAt) {
			t.Errorf("second read after %s, want %s", q.AfterID, last.ID)
		}
	})
	t.Run("a rare one stops after four reads and goes on from there", func(t *testing.T) {
		t.Parallel()
		e, repo := open(t, func(e *env) [][]Beacon {
			var pages [][]Beacon
			for i := range 6 {
				pages = append(pages, rows(e, maxListDocs, i*maxListDocs))
			}
			pages[2][8].Activity = ActivityMeal
			return pages
		})
		in := NearbyInput{AreaID: areaAlpha, Activity: ActivityMeal}
		page, err := e.svc.ListNearby(ctx, testViewer, in)
		if err != nil {
			t.Fatal(err)
		}
		if len(repo.nqueries) != nearbyActivityReads || len(page.Items) != 1 || page.NextPageToken == "" || page.Count != nil {
			t.Errorf("%d reads, %d items, token %q, count %+v", len(repo.nqueries), len(page.Items), page.NextPageToken, page.Count)
		}
		in.PageToken = page.NextPageToken
		if _, err := e.svc.ListNearby(ctx, testViewer, in); err != nil {
			t.Fatal(err)
		}
		last := repo.pages[nearbyActivityReads-1][maxListDocs-1]
		if q := repo.nqueries[nearbyActivityReads]; q.AfterID != last.ID {
			t.Errorf("resumed after %s, want %s", q.AfterID, last.ID)
		}
	})
	t.Run("a value the server does not know is VALIDATION", func(t *testing.T) {
		t.Parallel()
		e, _ := newAreaEnv(t)
		_, err := e.svc.ListNearby(ctx, testViewer, NearbyInput{AreaID: areaAlpha, Activity: Activity("bowling")})
		assertValidation(t, err, "activity")
	})
}
