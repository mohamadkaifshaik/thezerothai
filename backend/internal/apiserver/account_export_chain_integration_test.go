//go:build integration

package apiserver

// The chained account export (audit P1-4) on the emulators: an account with 50,000 posts is exported by the production
// jobs handler over the real Firestore repo, the real posts exporter, the Auth emulator and the real exports bucket
// (Storage emulator). The posts and the export live in a private Firestore project: the emulator scans a collection for
// every query, so 50,000 posts in the shared project would slow every later test of the package. The ExportPagesPerDelivery seam makes every delivery stop after a few pages, so the export runs as a
// chain of deliveries, each saving its progress and publishing the next, and a last one assembling the parts. The
// result must hold every post exactly once, newest first, and no part object may be left in the bucket. (That the
// chained bytes equal a single delivery's is proved by the identity and posts tests on smaller data.)

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"math/rand"
	"os"
	"testing"
	"time"

	"cloud.google.com/go/firestore"
	"cloud.google.com/go/storage"
	"google.golang.org/api/iterator"

	apilifecycle "github.com/dzeroth/dzeroth/backend/internal/apiserver/lifecycle"
	"github.com/dzeroth/dzeroth/backend/internal/graph"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/objstore"
)

const chainExportPosts = 50_000

func TestAccountExport_Integration_ChainedFiftyThousandPosts(t *testing.T) {
	e := newLifecycleEnv(t)
	ctx := context.Background()
	u := e.newUser(t)

	// The private project gets the account's profile; sign-in data stays in the Auth emulator's project.
	fs, err := firestore.NewClient(ctx, fmt.Sprintf("demo-chainexport-%d", rand.Int63()))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = fs.Close() })
	userSnap, err := e.fs.Doc("users/" + u.uid).Get(ctx)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := fs.Doc("users/"+u.uid).Set(ctx, userSnap.Data()); err != nil {
		t.Fatal(err)
	}

	// 50,000 posts, three to a createdAt so ties straddle the 500-post page boundaries (the id tie-breaker resumes them).
	base := time.Now().UTC().Truncate(time.Second)
	for i := 0; i < chainExportPosts; i += 5000 {
		bw := fs.BulkWriter(ctx)
		for j := i; j < i+5000; j++ {
			id := fmt.Sprintf("chain-%s-%06d", u.uid[:8], j)
			if _, err := bw.Set(fs.Collection("posts").Doc(id), map[string]any{
				"authorId": u.uid, "text": fmt.Sprintf("post %d", j), "createdAt": base.Add(-time.Duration(j/3) * time.Second),
				"hashtags": []string{}, "mentions": []any{},
			}); err != nil {
				t.Fatal(err)
			}
		}
		bw.End()
	}

	graphRepo := graph.NewFirestoreRepo(fs)
	idRepo := identity.NewFirestoreRepo(fs, graphRepo)
	postsRepo := posts.NewFirestoreRepo(fs)
	objs, err := objstore.New(e.bucket.BucketName())
	if err != nil {
		t.Fatal(err)
	}
	plan := &crashPlan{}
	pub := &memPublisher{plan: plan}
	l, err := identity.NewLifecycle(identity.LifecycleDeps{
		Repo: idRepo, Cache: identity.NewCache(e.cfg.CacheTTL), Publisher: pub,
		Auth: emulatorAuth{host: os.Getenv("FIREBASE_AUTH_EMULATOR_HOST"), project: e.cfg.ProjectID}, Objects: objs,
		Log: slog.New(slog.NewJSONHandler(io.Discard, nil)), ProjectID: e.cfg.ProjectID,
		ExportRetention: time.Hour, ExportURLTTL: time.Minute,
		ExportPagesPerDelivery: 7,
	})
	if err != nil {
		t.Fatal(err)
	}
	if err := l.RegisterExportSection(apilifecycle.PostsExportSection(postsRepo)); err != nil {
		t.Fatal(err)
	}
	c := &crashChain{h: l.JobsHandler(), plan: plan, pub: pub, l: l}

	view, err := l.RequestAccountExport(ctx, u.uid, "chain-export-key-0001")
	if err != nil {
		t.Fatal(err)
	}
	queued := pub.drain()
	if len(queued) != 1 {
		t.Fatalf("published %d messages, want 1", len(queued))
	}
	_, deliveries := c.pump(t, queued[0])
	// 100 pages of 500 posts at 7 pages a delivery: well over ten deliveries.
	if deliveries < 10 {
		t.Errorf("the export took %d deliveries; the chain did not run", deliveries)
	}

	snap, err := fs.Doc("exports/" + view.ID).Get(ctx)
	if err != nil {
		t.Fatal(err)
	}
	if st, _ := snap.DataAt("status"); st != "READY" {
		t.Fatalf("export status = %v, want READY", st)
	}
	rd, err := e.bucket.Object(view.ID + ".json").NewReader(ctx)
	if err != nil {
		t.Fatalf("export object: %v", err)
	}
	raw, _ := io.ReadAll(rd)
	_ = rd.Close()
	var env struct {
		ExportVersion int             `json:"exportVersion"`
		Account       json.RawMessage `json:"account"`
		Profile       struct {
			UserID string `json:"userId"`
		} `json:"profile"`
		Posts json.RawMessage `json:"posts"`
	}
	if err := json.Unmarshal(raw, &env); err != nil {
		t.Fatalf("the chained export is not one JSON value: %v", err)
	}
	if env.ExportVersion != 2 || env.Profile.UserID != u.uid || len(env.Account) == 0 {
		t.Errorf("envelope = version %d, profile %q, account %d bytes", env.ExportVersion, env.Profile.UserID, len(env.Account))
	}
	var section struct {
		Posts []struct {
			ID        string    `json:"id"`
			CreatedAt time.Time `json:"createdAt"`
		} `json:"posts"`
	}
	if err := json.Unmarshal(env.Posts, &section); err != nil {
		t.Fatal(err)
	}
	if len(section.Posts) != chainExportPosts {
		t.Fatalf("exported %d posts, want %d", len(section.Posts), chainExportPosts)
	}
	seen := make(map[string]bool, chainExportPosts)
	for i, p := range section.Posts {
		if seen[p.ID] {
			t.Fatalf("post %s exported twice", p.ID)
		}
		seen[p.ID] = true
		if i > 0 && p.CreatedAt.After(section.Posts[i-1].CreatedAt) {
			t.Fatalf("post %d is newer than the one before it", i)
		}
	}
	// No part object is left behind.
	it := e.bucket.Objects(ctx, &storage.Query{Prefix: view.ID + ".json.parts/"})
	for {
		a, err := it.Next()
		if errors.Is(err, iterator.Done) {
			break
		}
		if err != nil {
			t.Fatal(err)
		}
		t.Errorf("part object left behind: %s", a.Name)
	}
}
