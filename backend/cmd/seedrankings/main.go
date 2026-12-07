// Command seedrankings seeds demo Regional Influencer Ranking data into the local Firebase Emulator Suite.
// Usage:
//
//	cd backend
//	FIRESTORE_EMULATOR_HOST=127.0.0.1:8080 FIREBASE_PROJECT_ID=demo-dzeroth-local go run ./cmd/seedrankings
package main

import (
	"context"
	"fmt"
	"os"
	"time"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/internal/location"
	"github.com/dzeroth/dzeroth/backend/internal/rankings"
)

func main() {
	projectID := os.Getenv("FIREBASE_PROJECT_ID")
	if projectID == "" {
		projectID = "demo-dzeroth-local"
	}
	if os.Getenv("FIRESTORE_EMULATOR_HOST") == "" {
		fmt.Fprintln(os.Stderr, "refusing to seed without FIRESTORE_EMULATOR_HOST set (emulator only)")
		os.Exit(1)
	}
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()

	client, err := firestore.NewClient(ctx, projectID)
	if err != nil {
		fmt.Fprintf(os.Stderr, "firestore client: %v\n", err)
		os.Exit(1)
	}
	defer func() { _ = client.Close() }()

	cat, err := location.DefaultCatalog()
	if err != nil {
		fmt.Fprintf(os.Stderr, "location catalog: %v\n", err)
		os.Exit(1)
	}
	if err := rankings.SeedLocalDemo(ctx, client, rankings.NewGeoResolver(cat)); err != nil {
		fmt.Fprintf(os.Stderr, "seed rankings: %v\n", err)
		os.Exit(1)
	}
	fmt.Println("Seeded local Regional Influencer Ranking demo data (Hyderabad / Telangana / India Top 10).")
}
