package config

import (
	"strings"
	"testing"
)

func TestLoad_RefusesUnsafeURLsOutsideLocal(t *testing.T) {
	for _, tc := range []struct {
		env, key, value string
		ok              bool
	}{
		{"prod", "CORS_ALLOWED_ORIGINS", "https://dzeroth.com,https://admin.dzeroth.com:8443", true},
		{"prod", "CORS_ALLOWED_ORIGINS", "*", false},
		{"prod", "CORS_ALLOWED_ORIGINS", "https://*.dzeroth.com", false},
		{"prod", "CORS_ALLOWED_ORIGINS", "http://dzeroth.com", false},
		{"prod", "CORS_ALLOWED_ORIGINS", "https://localhost", false},
		{"prod", "CORS_ALLOWED_ORIGINS", "https://dzeroth.com/app", false},
		{"dev", "CORS_ALLOWED_ORIGINS", "http://localhost:5000", true},
		{"dev", "CORS_ALLOWED_ORIGINS", "http://example.com", false},
		{"local", "CORS_ALLOWED_ORIGINS", "http://192.168.1.5:5000", true},
		{"prod", "PUBLIC_WEB_ORIGIN", "https://dzeroth.com/", true},
		{"prod", "PUBLIC_WEB_ORIGIN", "http://dzeroth.com", false},
		{"prod", "MEDIA_PUBLIC_BASE_URL", "https://cdn.example.com/m/", true},
		{"prod", "MEDIA_PUBLIC_BASE_URL", "http://cdn.example.com/m/", false},
		{"dev", "INTERNAL_OIDC_AUDIENCE", "api-xyz", false},
		{"dev", "INTERNAL_OIDC_ALLOWED_EMAILS", "a@x.iam.gserviceaccount.com, not an address", false},
	} {
		t.Run(tc.env+" "+tc.key+"="+tc.value, func(t *testing.T) {
			if tc.env == "local" {
				clearEnv(t)
			} else {
				deployedEnv(t, tc.env)
			}
			t.Setenv(tc.key, tc.value)
			_, err := Load()
			if (err == nil) != tc.ok {
				t.Fatalf("Load() = %v, want ok %v", err, tc.ok)
			}
			if err != nil && !strings.Contains(err.Error(), tc.key) {
				t.Errorf("error %q does not name %s", err, tc.key)
			}
		})
	}
}

// A limiter reads 0 as 1, so a mistyped 0 would lock users out instead of failing the deploy.
func TestLoad_LimitsMustBePositive(t *testing.T) {
	for _, key := range []string{
		"RATE_LIMIT_PER_USER_PER_MIN", "RATE_LIMIT_TIMELINE_PER_MIN", "RATE_LIMIT_CHECK_HANDLE_PER_MIN", "RATE_LIMIT_LIKES_PER_MIN",
		"RATE_LIMIT_PER_IP_PER_MIN", "RATE_LIMIT_PRE_AUTH_IP_PER_MIN", "RATE_LIMIT_GRAPH_FOLLOW_PER_MIN", "RATE_LIMIT_GRAPH_BLOCK_PER_MIN",
		"RATE_LIMIT_GRAPH_LIST_PER_MIN", "GRAPH_MUTATIONS_PER_DAY", "QUOTA_REPORTS_PER_DAY", "QUOTA_NEW_ACCOUNT_REPORTS_PER_DAY",
	} {
		for _, v := range []string{"0", "-1"} {
			clearEnv(t)
			t.Setenv(key, v)
			if _, err := Load(); err == nil || !strings.Contains(err.Error(), key) {
				t.Errorf("%s=%s: err = %v, want one that names it", key, v, err)
			}
		}
	}
	for key, v := range map[string]string{"HANDLE_CHANGE_COOLDOWN": "-1h", "QUOTA_NEW_ACCOUNT_WINDOW": "-1h", "TRUSTED_PROXY_HOPS": "-1"} {
		clearEnv(t)
		t.Setenv(key, v)
		if _, err := Load(); err == nil || !strings.Contains(err.Error(), key) {
			t.Errorf("%s=%s: err = %v, want one that names it", key, v, err)
		}
	}
}
