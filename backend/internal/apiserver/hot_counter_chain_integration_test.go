//go:build integration

package apiserver

import (
	"context"
	"net/http"
	"testing"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/hotcount"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// Every route that folds the hot counters does so: the hourly tick (the only one dev has), the five-minute one, and the
// standalone route.
func TestHotCounterFoldChain(t *testing.T) {
	e := newPollChain(t, viewsMode(flags.On, 2))
	ctx := context.Background()
	hot := hotcount.New(e.fs, identity.FollowersFamily, 1)
	for _, route := range []string{"trends-refresh", "publish-scheduled", "hot-counter-fold"} {
		u := e.user(t)
		ref := e.fs.Doc("users/" + u.uid)
		if _, err := ref.Update(ctx, []firestore.Update{{Path: "followersCount", Value: 5000}}); err != nil {
			t.Fatal(err)
		}
		b := store.NewFirestoreBatch(e.fs)
		hot.Stage(b, u.uid, 3)
		if err := b.Commit(ctx); err != nil {
			t.Fatal(err)
		}
		if got := postRoute(t, e.url+"/internal/cron/"+route, http.MethodPost); got != http.StatusNoContent {
			t.Fatalf("%s = %d, want 204", route, got)
		}
		snap, err := ref.Get(ctx)
		if err != nil {
			t.Fatal(err)
		}
		if n, _ := snap.DataAt("followersCount"); n != int64(5003) {
			t.Errorf("%s: followersCount = %v, want 5003", route, n)
		}
	}
}
