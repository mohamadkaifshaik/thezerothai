package config

import (
	"strings"
	"testing"
)

// TestLoad_KeysRateLimitDefaults pins the key directory's limits: the write bucket 20/min, the read bucket 60/min, the
// claim bucket 70/min (a group of 64 is 63 claims), the claim daily cap 300 and the per-target claim daily cap 20.
func TestLoad_KeysRateLimitDefaults(t *testing.T) {
	clearEnv(t)
	cfg, err := Load()
	if err != nil {
		t.Fatalf("Load() error = %v", err)
	}
	rl := cfg.RateLimit
	if rl.KeysDeviceLookupsPerDay != 2000 || rl.KeysNewAccountDeviceLookupsPerDay != 600 {
		t.Errorf("device lookup defaults = %d/%d, want 2000/600", rl.KeysDeviceLookupsPerDay, rl.KeysNewAccountDeviceLookupsPerDay)
	}
	if rl.KeysWritePerUserPerMinute != 20 || rl.KeysReadPerUserPerMinute != 60 || rl.KeysClaimPerUserPerMinute != 70 {
		t.Errorf("keys buckets = %d/%d/%d, want 20/60/70", rl.KeysWritePerUserPerMinute, rl.KeysReadPerUserPerMinute, rl.KeysClaimPerUserPerMinute)
	}
	if rl.KeysClaimsPerDay != 300 {
		t.Errorf("KeysClaimsPerDay = %d, want 300", rl.KeysClaimsPerDay)
	}
	if rl.KeysClaimsPerTargetPerDay != 5 || rl.KeysOwnClaimsPerDay != 20 {
		t.Errorf("claims of another person = %d, of the caller's own devices = %d; want 5 and 20", rl.KeysClaimsPerTargetPerDay, rl.KeysOwnClaimsPerDay)
	}
	if rl.KeysSessionRevokesPerDay != 50 {
		t.Errorf("KeysSessionRevokesPerDay = %d, want 50", rl.KeysSessionRevokesPerDay)
	}
}

// TestLoad_KeysSessionRevokesPerDay: KEYS_SESSION_REVOKES_PER_DAY is overridable, 0 is valid (off, uncapped: over the cap
// the removal still succeeds, so 0 locks nobody out), and a negative or unparseable value fails startup naming the key.
func TestLoad_KeysSessionRevokesPerDay(t *testing.T) {
	for _, tc := range []struct {
		val  string
		want int64
	}{{"3", 3}, {"0", 0}} {
		t.Run("ok="+tc.val, func(t *testing.T) {
			clearEnv(t)
			t.Setenv("KEYS_SESSION_REVOKES_PER_DAY", tc.val)
			cfg, err := Load()
			if err != nil {
				t.Fatalf("Load() error = %v", err)
			}
			if got := cfg.RateLimit.KeysSessionRevokesPerDay; got != tc.want {
				t.Errorf("KeysSessionRevokesPerDay = %d, want %d", got, tc.want)
			}
		})
	}
	for _, val := range []string{"-1", "many"} {
		t.Run("bad="+val, func(t *testing.T) {
			clearEnv(t)
			t.Setenv("KEYS_SESSION_REVOKES_PER_DAY", val)
			if _, err := Load(); err == nil || !strings.Contains(err.Error(), "KEYS_SESSION_REVOKES_PER_DAY") {
				t.Errorf("Load() error = %v, want one naming KEYS_SESSION_REVOKES_PER_DAY", err)
			}
		})
	}
}

// TestLoad_KeysRateLimitOverridesAndValidation: every key is overridable, and a zero, negative or unparseable value fails
// startup naming the key.
func TestLoad_KeysRateLimitOverridesAndValidation(t *testing.T) {
	t.Run("overrides", func(t *testing.T) {
		clearEnv(t)
		for k, v := range map[string]string{
			"RATE_LIMIT_KEYS_WRITE_PER_MIN": "7", "RATE_LIMIT_KEYS_READ_PER_MIN": "8", "RATE_LIMIT_KEYS_CLAIM_PER_MIN": "9",
			"KEYS_CLAIMS_PER_DAY": "11", "KEYS_CLAIMS_PER_TARGET_PER_DAY": "12", "KEYS_OWN_CLAIMS_PER_DAY": "13",
			"KEYS_DEVICE_LOOKUPS_PER_DAY": "19", "KEYS_NEW_ACCOUNT_DEVICE_LOOKUPS_PER_DAY": "7",
		} {
			t.Setenv(k, v)
		}
		cfg, err := Load()
		if err != nil {
			t.Fatalf("Load() error = %v", err)
		}
		rl := cfg.RateLimit
		if rl.KeysDeviceLookupsPerDay != 19 || rl.KeysNewAccountDeviceLookupsPerDay != 7 {
			t.Errorf("device lookup overrides = %d/%d, want 19/7", rl.KeysDeviceLookupsPerDay, rl.KeysNewAccountDeviceLookupsPerDay)
		}
		if rl.KeysWritePerUserPerMinute != 7 || rl.KeysReadPerUserPerMinute != 8 || rl.KeysClaimPerUserPerMinute != 9 || rl.KeysClaimsPerDay != 11 ||
			rl.KeysClaimsPerTargetPerDay != 12 || rl.KeysOwnClaimsPerDay != 13 {
			t.Errorf("override = %d/%d/%d/%d/%d/%d", rl.KeysWritePerUserPerMinute, rl.KeysReadPerUserPerMinute, rl.KeysClaimPerUserPerMinute,
				rl.KeysClaimsPerDay, rl.KeysClaimsPerTargetPerDay, rl.KeysOwnClaimsPerDay)
		}
	})
	for _, key := range []string{
		"RATE_LIMIT_KEYS_WRITE_PER_MIN", "RATE_LIMIT_KEYS_READ_PER_MIN", "RATE_LIMIT_KEYS_CLAIM_PER_MIN", "KEYS_CLAIMS_PER_DAY",
		"KEYS_CLAIMS_PER_TARGET_PER_DAY", "KEYS_OWN_CLAIMS_PER_DAY",
		"KEYS_DEVICE_LOOKUPS_PER_DAY", "KEYS_NEW_ACCOUNT_DEVICE_LOOKUPS_PER_DAY",
	} {
		for _, val := range []string{"0", "-1", "many"} {
			t.Run(key+"="+val, func(t *testing.T) {
				clearEnv(t)
				t.Setenv(key, val)
				if _, err := Load(); err == nil || !strings.Contains(err.Error(), key) {
					t.Errorf("Load() error = %v, want one naming %s", err, key)
				}
			})
		}
	}
}
