package rankings

import (
	"context"
	"fmt"
	"time"

	"cloud.google.com/go/firestore"
)

// SeedLocalDemo populates realistic demo creators, opted-in ranking profiles, daily scores,
// and materialized Top-10 snapshots in the local Firestore emulator (Hyderabad / Telangana / India).
func SeedLocalDemo(ctx context.Context, client *firestore.Client, geo *GeoResolver) error {
	now := time.Now().UTC()
	day := ISTDay(now)

	type demoCreator struct {
		uid      string
		handle   string
		name     string
		cityID   string
		plans    int64
		videos   int64
		articles int64
		posts    int64
	}
	creators := []demoCreator{
		{"demo_rank_01", "suresh_k", "Suresh K.", "in.hyd", 6200, 12400, 3100, 2800},
		{"demo_rank_02", "ananya_r", "Ananya R.", "in.hyd", 11200, 3200, 2100, 1700},
		{"demo_rank_03", "rahul_m", "Rahul M.", "in.hyd", 2800, 3900, 2900, 6200},
		{"demo_rank_04", "priya_s", "Priya Sharma", "in.hyd", 4500, 3400, 2500, 2000},
		{"demo_rank_05", "amit_r", "Amit Reddy", "in.hyd", 3200, 4100, 2400, 2100},
		{"demo_rank_06", "neha_k", "Neha Kapoor", "in.hyd", 2400, 2800, 3150, 1800},
		{"demo_rank_07", "vikram_s", "Vikram Singh", "in.hyd", 2100, 2900, 2600, 2200},
		{"demo_rank_08", "kavya_n", "Kavya Nair", "in.hyd", 3100, 1900, 2200, 1900},
		{"demo_rank_09", "rohan_d", "Rohan Deshmukh", "in.hyd", 1800, 2700, 2100, 1850},
		{"demo_rank_10", "meera_j", "Meera Joshi", "in.hyd", 1600, 2200, 2400, 1700},
		{"demo_rank_11", "arjun_b", "Arjun Bhat", "in.blr", 5400, 7200, 2800, 2400},
		{"demo_rank_12", "divya_m", "Divya Menon", "in.chn", 4900, 6100, 3200, 2100},
	}

	for _, c := range creators {
		h, err := geo.ResolveArea(c.cityID)
		if err != nil {
			return fmt.Errorf("seed resolve %s: %w", c.cityID, err)
		}
		if _, err := client.Collection("users").Doc(c.uid).Set(ctx, map[string]any{
			"handle":      c.handle,
			"handleLower": c.handle,
			"displayName": c.name,
			"status":      "ACTIVE",
			"isPrivate":   false,
			"createdAt":   now.AddDate(0, -2, 0),
			"updatedAt":   now,
		}, firestore.MergeAll); err != nil {
			return err
		}
		prof := RankingProfile{
			UID:              c.uid,
			OptedIn:          true,
			CountryCode:      h.CountryCode,
			CountryName:      h.CountryName,
			StateCode:        h.StateCode,
			StateName:        h.StateName,
			DistrictCode:     h.DistrictCode,
			DistrictName:     h.DistrictName,
			GeoCooldownUntil: now.Add(GeoChangeCooldown),
			UpdatedAt:        now,
		}
		if _, err := client.Collection(colProfiles).Doc(c.uid).Set(ctx, prof); err != nil {
			return err
		}
		total := c.plans + c.videos + c.articles + c.posts
		ds := DailyScore{
			UID:          c.uid,
			Day:          day,
			CountryCode:  h.CountryCode,
			StateCode:    h.StateCode,
			DistrictCode: h.DistrictCode,
			Breakdown: ScoreBreakdown{
				PlansPoints:    c.plans,
				VideosPoints:   c.videos,
				ArticlesPoints: c.articles,
				PostsPoints:    c.posts,
				TotalPoints:    total,
			},
			UpdatedAt: now,
			ExpireAt:  now.Add(DailyScoreTTL),
		}
		if _, err := client.Collection(colDaily).Doc(fmt.Sprintf("%s_%s", c.uid, day)).Set(ctx, ds); err != nil {
			return err
		}
	}

	svc := NewService(Deps{
		Repo: NewFirestoreRepo(client),
		Geo:  geo,
	})
	_, err := svc.RunRollup(ctx)
	return err
}
