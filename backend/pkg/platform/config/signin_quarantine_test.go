package config

import (
	"testing"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
)

func TestLoad_SignInQuarantine(t *testing.T) {
	t.Run("defaults", func(t *testing.T) {
		t.Setenv("FEATURE_SIGN_IN_QUARANTINE", "")
		t.Setenv("SIGN_IN_QUARANTINE_MODE", "")
		cfg, err := Load()
		if err != nil {
			t.Fatalf("Load: %v", err)
		}
		if cfg.FeatureSignInQuarantine.Name != "sign_in_quarantine" || cfg.FeatureSignInQuarantine.Mode != flags.Off {
			t.Errorf("FeatureSignInQuarantine = %+v, want name=sign_in_quarantine mode=off", cfg.FeatureSignInQuarantine)
		}
		if cfg.SignInQuarantineMode != SignInQuarantineMonitor {
			t.Errorf("SignInQuarantineMode = %q, want %q", cfg.SignInQuarantineMode, SignInQuarantineMonitor)
		}
	})

	for _, mode := range []SignInQuarantineMode{SignInQuarantineMonitor, SignInQuarantineEnforce} {
		t.Run("valid mode "+string(mode), func(t *testing.T) {
			t.Setenv("SIGN_IN_QUARANTINE_MODE", string(mode))
			cfg, err := Load()
			if err != nil {
				t.Fatalf("Load: %v", err)
			}
			if cfg.SignInQuarantineMode != mode {
				t.Errorf("SignInQuarantineMode = %q, want %q", cfg.SignInQuarantineMode, mode)
			}
		})
	}

	for _, bad := range []string{"off", "strict", "ENFORCE", "Monitor"} {
		t.Run("invalid mode "+bad, func(t *testing.T) {
			t.Setenv("SIGN_IN_QUARANTINE_MODE", bad)
			if _, err := Load(); err == nil {
				t.Errorf("Load accepted invalid SIGN_IN_QUARANTINE_MODE=%q", bad)
			}
		})
	}
}
