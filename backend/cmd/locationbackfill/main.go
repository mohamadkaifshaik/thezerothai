// Command locationbackfill performs a bounded, resumable migration of public
// profile labels. No access to private location settings or consent records.
package main

import (
	"context"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"os"
	"os/signal"
	"path/filepath"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/internal/location"
)

type checkpoint struct {
	Project string
	Version int64
	Apply   bool
	After   string
	Done    bool
}

func main() {
	project := flag.String("project", "", "explicit Firebase project ID")
	apply := flag.Bool("apply", false, "write matched IDs (default dry-run)")
	path := flag.String("checkpoint", "", "private local checkpoint file, separate per project and mode")
	pages := flag.Int("pages", 1, "maximum 100-row pages this invocation (1-100)")
	flag.Parse()
	if *project == "" || *path == "" || *pages < 1 || *pages > 100 {
		flag.Usage()
		os.Exit(2)
	}
	ctx, cancel := signal.NotifyContext(context.Background(), os.Interrupt)
	defer cancel()
	if err := run(ctx, *project, *path, *apply, *pages); err != nil {
		// Firestore errors can contain document paths with user IDs.
		fmt.Fprintf(os.Stderr, "location backfill stopped (%s). Check project, permissions and checkpoint. Re-run to resume.\n", status.Code(err))
		os.Exit(1)
	}
}

func run(ctx context.Context, project, path string, apply bool, pages int) error {
	cat, err := location.DefaultCatalog()
	if err != nil {
		return err
	}
	cp := checkpoint{Project: project, Version: cat.Version(), Apply: apply}
	data, err := os.ReadFile(path)
	if err == nil {
		var saved checkpoint
		if json.Unmarshal(data, &saved) != nil || saved.Project != project || saved.Version != cp.Version || saved.Apply != apply {
			return errors.New("checkpoint mismatch")
		}
		cp = saved
	} else if !os.IsNotExist(err) {
		return err
	}
	if cp.Done {
		return nil
	}
	db, err := firestore.NewClient(ctx, project)
	if err != nil {
		return err
	}
	defer db.Close()
	for range pages {
		pageCtx, cancel := context.WithTimeout(ctx, time.Minute)
		n, matched, changed, skipped, err := page(pageCtx, db, cat, &cp)
		cancel()
		if err != nil {
			return err
		}
		if err = save(path, cp); err != nil {
			return err
		}
		fmt.Printf("apply=%t read=%d matched=%d changed=%d concurrent_edits=%d done=%t\n", apply, n, matched, changed, skipped, cp.Done)
		if cp.Done {
			break
		}
	}
	return nil
}

func save(path string, cp checkpoint) error {
	tmp, err := os.CreateTemp(filepath.Dir(path), ".city-checkpoint-*")
	if err != nil {
		return err
	}
	defer os.Remove(tmp.Name())
	if err := json.NewEncoder(tmp).Encode(cp); err != nil {
		_ = tmp.Close()
		return err
	}
	if err := tmp.Close(); err != nil {
		return err
	}
	return os.Rename(tmp.Name(), path)
}

func page(ctx context.Context, db *firestore.Client, cat *location.StaticCatalog, cp *checkpoint) (read, matched, changed, skipped int, err error) {
	const size = 100
	q := db.Collection("users").Select("location", "locationCityId", "status").OrderBy(firestore.DocumentID, firestore.Asc).Limit(size)
	if cp.After != "" {
		q = q.StartAfter(cp.After)
	}
	rows, err := q.Documents(ctx).GetAll()
	if err != nil {
		return 0, 0, 0, 0, err
	}
	for _, row := range rows {
		var profile struct {
			Label  string `firestore:"location"`
			ID     string `firestore:"locationCityId"`
			Status string `firestore:"status"`
		}
		if err := row.DataTo(&profile); err != nil {
			return 0, 0, 0, 0, err
		}
		cp.After = row.Ref.ID
		if profile.Status != "ACTIVE" || profile.ID != "" {
			continue
		}
		city, ok := cat.ExactCity(profile.Label)
		if !ok {
			continue
		}
		matched++
		if !cp.Apply {
			continue
		}
		_, err := row.Ref.Update(ctx, []firestore.Update{{Path: "locationCityId", Value: city.ID}}, firestore.LastUpdateTime(row.UpdateTime))
		if status.Code(err) == codes.FailedPrecondition || status.Code(err) == codes.NotFound {
			skipped++
			continue
		}
		if err != nil {
			return 0, 0, 0, 0, err
		}
		changed++
	}
	cp.Done = len(rows) < size
	return len(rows), matched, changed, skipped, nil
}
