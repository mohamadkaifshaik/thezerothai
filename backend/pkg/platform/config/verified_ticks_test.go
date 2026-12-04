package config

import (
	"testing"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
)

// TestLoad_VerifiedTicksFlag: FEATURE_VERIFIED_TICKS is a registered flag (wire name verified_ticks), off by default
// and overridable; an invalid mode refuses to start.
func TestLoad_VerifiedTicksFlag(t *testing.T) {
	clearEnv(t)
	cfg, err := Load()
	if err != nil {
		t.Fatalf("Load() error = %v", err)
	}
	if cfg.FeatureVerifiedTicks.Name != "verified_ticks" || cfg.FeatureVerifiedTicks.Mode != flags.Off {
		t.Errorf("FeatureVerifiedTicks = %+v, want name verified_ticks, mode off", cfg.FeatureVerifiedTicks)
	}
	clearEnv(t)
	t.Setenv("FEATURE_VERIFIED_TICKS", "allowlist")
	t.Setenv("FEATURE_VERIFIED_TICKS_ALLOWLIST", "uid-a")
	if cfg, err = Load(); err != nil || cfg.FeatureVerifiedTicks.Mode != flags.Allowlist || len(cfg.FeatureVerifiedTicks.Allowlist) != 1 {
		t.Fatalf("override: %+v err=%v", cfg.FeatureVerifiedTicks, err)
	}
	clearEnv(t)
	t.Setenv("FEATURE_VERIFIED_TICKS", "bogus")
	if _, err = Load(); err == nil {
		t.Error("an invalid FEATURE_VERIFIED_TICKS must fail startup")
	}
}
