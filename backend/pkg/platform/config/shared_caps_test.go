package config

import (
	"strings"
	"testing"
)

func TestLoad_SharedDailyCaps(t *testing.T) {
	tests := []struct {
		name, env string
		want      bool
	}{
		{"default off", "", false},
		{"true", "true", true},
		{"one", "1", true},
		{"false", "false", false},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			clearEnv(t)
			t.Setenv("ENV", "local")
			if tt.env != "" {
				t.Setenv("RATE_LIMIT_SHARED_DAILY_CAPS", tt.env)
			}
			cfg, err := Load()
			if err != nil {
				t.Fatal(err)
			}
			if cfg.RateLimit.SharedDailyCaps != tt.want {
				t.Errorf("SharedDailyCaps = %v, want %v", cfg.RateLimit.SharedDailyCaps, tt.want)
			}
		})
	}
}

func TestLoad_SharedDailyCapsInvalid(t *testing.T) {
	clearEnv(t)
	t.Setenv("ENV", "local")
	t.Setenv("RATE_LIMIT_SHARED_DAILY_CAPS", "maybe")
	if _, err := Load(); err == nil || !strings.Contains(err.Error(), "RATE_LIMIT_SHARED_DAILY_CAPS") {
		t.Fatalf("Load() error = %v, want it to name RATE_LIMIT_SHARED_DAILY_CAPS", err)
	}
}
