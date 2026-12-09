package config

import (
	"strings"
	"testing"
)

func TestLoad_RealtimeWS(t *testing.T) {
	tests := []struct {
		name, env string
		want      bool
	}{
		{"default off", "", false},
		{"true", "true", true},
		{"one", "1", true},
		{"false", "false", false},
		{"zero", "0", false},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			clearEnv(t)
			t.Setenv("ENV", "local")
			t.Setenv("REALTIME_WS", tt.env)
			cfg, err := Load()
			if err != nil {
				t.Fatal(err)
			}
			if cfg.RealtimeWS != tt.want {
				t.Errorf("RealtimeWS = %v, want %v", cfg.RealtimeWS, tt.want)
			}
		})
	}
}

func TestLoad_RealtimeWSInvalid(t *testing.T) {
	clearEnv(t)
	t.Setenv("ENV", "local")
	t.Setenv("REALTIME_WS", "maybe")
	if _, err := Load(); err == nil || !strings.Contains(err.Error(), "REALTIME_WS") {
		t.Fatalf("Load() error = %v, want it to name REALTIME_WS", err)
	}
}
