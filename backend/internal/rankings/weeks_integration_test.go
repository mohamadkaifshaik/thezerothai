//go:build integration

package rankings

import (
	"bytes"
	"context"
	"fmt"
	"strings"
	"testing"
	"time"
)

// The places of past weeks in Firestore: kept in order, six at most, exported, and gone with a withdrawal.
func TestFirestoreRepo_Weeks(t *testing.T) {
	repo, _ := newIntegrationRepo(t)
	ctx := context.Background()
	now := time.Date(2026, 12, 21, 3, 0, 0, 0, istLocation)
	a, b := itUID("weeks-a"), itUID("weeks-b")
	for i := range 8 {
		week := now.AddDate(0, 0, 7*i)
		places := map[string]WeekPlace{a: {Week: weekOf(week), CityCode: "in.hyd", Rank: int32(9 - i)}}
		if i == 0 {
			places[b] = WeekPlace{Week: weekOf(week), CityCode: "in.hyd", Rank: 1}
		}
		if err := repo.NoteWeek(ctx, places, week); err != nil {
			t.Fatal(err)
		}
	}
	// The same week again replaces it.
	last := now.AddDate(0, 0, 49)
	if err := repo.NoteWeek(ctx, map[string]WeekPlace{a: {Week: weekOf(last), CityCode: "in.hyd", Rank: 1}}, last); err != nil {
		t.Fatal(err)
	}
	weeks, err := repo.GetWeeks(ctx, a)
	if err != nil || len(weeks) != weeksKept {
		t.Fatalf("weeks = %+v, %v", weeks, err)
	}
	var ranks []int32
	for _, w := range weeks {
		ranks = append(ranks, w.Rank)
	}
	if fmt.Sprint(ranks) != "[7 6 5 4 3 1]" || weeks[0].Week != "20270104" {
		t.Errorf("weeks = %+v", weeks)
	}
	var out bytes.Buffer
	if err := repo.ExportUser(ctx, a, &out); err != nil || !strings.Contains(out.String(), "20270104") {
		t.Errorf("export = %s, %v", out.String(), err)
	}
	if err := repo.DeleteUserRanks(ctx, a); err != nil {
		t.Fatal(err)
	}
	if err := repo.PurgeUser(ctx, b); err != nil {
		t.Fatal(err)
	}
	for _, uid := range []string{a, b} {
		if weeks, err := repo.GetWeeks(ctx, uid); err != nil || len(weeks) != 0 {
			t.Errorf("after leaving, weeks = %+v, %v", weeks, err)
		}
	}
}
