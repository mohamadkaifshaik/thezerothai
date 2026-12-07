package config

import (
	"testing"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
)

// TestFeatureExploreFeedDefaultsOff: FEATURE_EXPLORE_FEED (wire name explore_feed, the ExploreFeed RPC) is off when unset
// and moves no neighbouring flag.
func TestFeatureExploreFeedDefaultsOff(t *testing.T) {
	clearEnv(t)
	cfg, err := Load()
	if err != nil {
		t.Fatalf("Load() error = %v", err)
	}
	got := cfg.FeatureExploreFeed
	if got.Name != "explore_feed" || got.Mode != flags.Off || got.Percent != 0 || len(got.Allowlist) != 0 {
		t.Fatalf("FeatureExploreFeed = %+v, want name explore_feed, off, no percent, no allowlist", got)
	}
}

// TestFeatureExploreFeedAllowlist: every mode the env can set parses, with its allowlist and percent, and an unknown
// mode fails startup.
func TestFeatureExploreFeedAllowlist(t *testing.T) {
	tests := []struct {
		name    string
		env     map[string]string
		mode    flags.Mode
		percent int
		allow   []string
	}{
		{"off", map[string]string{"FEATURE_EXPLORE_FEED": "off"}, flags.Off, 0, nil},
		{"allowlist", map[string]string{"FEATURE_EXPLORE_FEED": "allowlist", "FEATURE_EXPLORE_FEED_ALLOWLIST": "uid-a,uid-b"}, flags.Allowlist, 0, []string{"uid-a", "uid-b"}},
		{"percent", map[string]string{"FEATURE_EXPLORE_FEED": "percent", "FEATURE_EXPLORE_FEED_PERCENT": "25"}, flags.Percent, 25, nil},
		{"on", map[string]string{"FEATURE_EXPLORE_FEED": "on"}, flags.On, 0, nil},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			clearEnv(t)
			for _, k := range []string{"FEATURE_EXPLORE_FEED", "FEATURE_EXPLORE_FEED_ALLOWLIST", "FEATURE_EXPLORE_FEED_PERCENT"} {
				t.Setenv(k, tt.env[k])
			}
			cfg, err := Load()
			if err != nil {
				t.Fatalf("Load() error = %v", err)
			}
			got := cfg.FeatureExploreFeed
			if got.Name != "explore_feed" || got.Mode != tt.mode || got.Percent != tt.percent {
				t.Fatalf("FeatureExploreFeed = %+v, want name explore_feed mode %q percent %d", got, tt.mode, tt.percent)
			}
			for _, uid := range tt.allow {
				if _, ok := got.Allowlist[uid]; !ok {
					t.Errorf("allowlist misses %s: %+v", uid, got.Allowlist)
				}
			}
			if cfg.FeatureTrendingPosts.Mode != flags.Off || cfg.FeatureTrendingMedia.Mode != flags.Off {
				t.Errorf("FEATURE_EXPLORE_FEED moved a neighbouring flag: posts %q media %q", cfg.FeatureTrendingPosts.Mode, cfg.FeatureTrendingMedia.Mode)
			}
		})
	}
	t.Run("an unknown mode fails startup", func(t *testing.T) {
		clearEnv(t)
		t.Setenv("FEATURE_EXPLORE_FEED", "sometimes")
		if _, err := Load(); err == nil {
			t.Fatal("Load() accepted FEATURE_EXPLORE_FEED=sometimes")
		}
	})
}
