//go:build integration

package main

import (
	"context"
	"fmt"
	"os"
	"path/filepath"
	"testing"
	"time"

	"cloud.google.com/go/firestore"
)

func TestCityBackfill(t *testing.T) {
	if os.Getenv("FIRESTORE_EMULATOR_HOST") == "" {
		t.Skip("requires Firestore emulator")
	}
	ctx := context.Background()
	project := fmt.Sprintf("demo-test-%d", time.Now().UnixNano())
	db, err := firestore.NewClient(ctx, project)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	users := db.Collection("users")
	for id, label := range map[string]string{"one": "pune", "two": "Pune, India", "three": "Telangana"} {
		if _, err := users.Doc(id).Set(ctx, map[string]string{"location": label, "status": "ACTIVE"}); err != nil {
			t.Fatal(err)
		}
	}
	dir := t.TempDir()
	for _, apply := range []bool{false, true, true} {
		path := filepath.Join(dir, fmt.Sprint(apply))
		if err := run(ctx, project, path, apply, 1); err != nil {
			t.Fatal(err)
		}
		for _, uid := range []string{"one", "two", "three"} {
			snap, err := users.Doc(uid).Get(ctx)
			if err != nil {
				t.Fatal(err)
			}
			id := snap.Data()["locationCityId"]
			if apply && uid == "one" {
				if id != "in.pune" || snap.Data()["location"] != "pune" {
					t.Fatal("incorrect city match")
				}
			} else if id != nil {
				t.Fatal("unexpected backfill")
			}
		}
	}
}
