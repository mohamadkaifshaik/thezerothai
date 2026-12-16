package config

import "testing"

func TestLoad_AuthRevocationCheck(t *testing.T) {
	t.Run("default is sensitive", func(t *testing.T) {
		t.Setenv("AUTH_REVOCATION_CHECK", "")
		cfg, err := Load()
		if err != nil {
			t.Fatalf("Load: %v", err)
		}
		if cfg.AuthRevocationCheck != AuthRevocationCheckSensitive {
			t.Errorf("AuthRevocationCheck = %q, want %q", cfg.AuthRevocationCheck, AuthRevocationCheckSensitive)
		}
	})
	for _, mode := range []AuthRevocationCheck{AuthRevocationCheckSensitive, AuthRevocationCheckAll} {
		t.Run("valid "+string(mode), func(t *testing.T) {
			t.Setenv("AUTH_REVOCATION_CHECK", string(mode))
			cfg, err := Load()
			if err != nil {
				t.Fatalf("Load: %v", err)
			}
			if cfg.AuthRevocationCheck != mode {
				t.Errorf("AuthRevocationCheck = %q, want %q", cfg.AuthRevocationCheck, mode)
			}
		})
	}
	for _, bad := range []string{"off", "none", "ALL", "Sensitive"} {
		t.Run("invalid "+bad, func(t *testing.T) {
			t.Setenv("AUTH_REVOCATION_CHECK", bad)
			if _, err := Load(); err == nil {
				t.Errorf("Load accepted invalid AUTH_REVOCATION_CHECK=%q", bad)
			}
		})
	}
}
