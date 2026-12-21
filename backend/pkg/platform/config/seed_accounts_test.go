package config

import (
	"fmt"
	"slices"
	"strings"
	"testing"
)

func TestLoad_SeedAccounts(t *testing.T) {
	clearEnv(t)
	cfg, err := Load()
	if err != nil {
		t.Fatalf("Load() error = %v", err)
	}
	if len(cfg.SeedAccounts.UIDs) != 0 || len(cfg.SeedAccounts.Set()) != 0 {
		t.Fatalf("default SeedAccounts = %+v, want none", cfg.SeedAccounts)
	}

	t.Setenv("SEED_ACCOUNT_UIDS", " uid-1, uid-2 ,uid-1,,uid-3")
	cfg, err = Load()
	if err != nil {
		t.Fatalf("Load() error = %v", err)
	}
	if want := []string{"uid-1", "uid-2", "uid-3"}; !slices.Equal(cfg.SeedAccounts.UIDs, want) {
		t.Fatalf("UIDs = %v, want %v", cfg.SeedAccounts.UIDs, want)
	}
	set := cfg.SeedAccounts.Set()
	if _, ok := set["uid-2"]; !ok || len(set) != 3 {
		t.Fatalf("Set() = %v", set)
	}
}

func TestLoad_SeedAccountsRejectsBadValues(t *testing.T) {
	tooMany := make([]string, MaxSeedAccountUIDs+1)
	for i := range tooMany {
		tooMany[i] = fmt.Sprintf("uid-%d", i)
	}
	for _, v := range []string{"uid-1,bad_uid", "uid 1", strings.Join(tooMany, ",")} {
		clearEnv(t)
		t.Setenv("SEED_ACCOUNT_UIDS", v)
		if _, err := Load(); err == nil || !strings.Contains(err.Error(), "SEED_ACCOUNT_UIDS") {
			t.Errorf("SEED_ACCOUNT_UIDS=%q: err = %v, want a SEED_ACCOUNT_UIDS error", v, err)
		}
	}
}
