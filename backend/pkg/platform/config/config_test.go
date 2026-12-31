package config

import (
	"os"
	"strings"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
)

func clearEnv(t *testing.T) {
	t.Helper()
	keys := []string{
		"PORT", "FIREBASE_PROJECT_ID", "GOOGLE_CLOUD_PROJECT", "GCP_PROJECT_ID", "GCP_PROJECT", "ENV", "DEGRADED_MODE",
		"APP_CHECK_MODE", "CURSOR_HMAC_KEY", "SHUTDOWN_TIMEOUT", "CACHE_TTL", "HANDLE_CHANGE_COOLDOWN",
		"QUOTA_NEW_ACCOUNT_WINDOW", "RATE_LIMIT_PER_USER_PER_MIN", "RATE_LIMIT_TIMELINE_PER_MIN",
		"RATE_LIMIT_CHECK_HANDLE_PER_MIN", "RATE_LIMIT_HANDLE_WRITE_PER_MIN", "RATE_LIMIT_BILLING_PER_MIN", "ACCOUNT_EXPORTS_PER_DAY", "RATE_LIMIT_LIKES_PER_MIN", "RATE_LIMIT_PER_IP_PER_MIN", "RATE_LIMIT_PRE_AUTH_IP_PER_MIN",
		"QUOTA_POSTS_PER_DAY", "QUOTA_FOLLOWS_PER_DAY", "QUOTA_MEDIA_PER_DAY", "QUOTA_EXPORTS_PER_DAY",
		"QUOTA_NEW_ACCOUNT_POSTS_PER_DAY", "QUOTA_NEW_ACCOUNT_FOLLOWS_PER_DAY", "QUOTA_NEW_ACCOUNT_MEDIA_PER_DAY",
		"POSTS_DAILY_CAP", "POSTS_DAILY_CAP_NEW_ACCOUNT",
		"INTERNAL_OIDC_AUDIENCE", "INTERNAL_OIDC_ALLOWED_EMAILS", "CORS_ALLOWED_ORIGINS", "TRUSTED_PROXY_HOPS", "RATE_LIMIT_SHARED_DAILY_CAPS",
		"FEATURE_GRAPH", "FEATURE_GRAPH_ALLOWLIST", "FEATURE_GRAPH_PERCENT", "NOTIFICATION_PREFS_UPDATES_PER_DAY",
		"FEATURE_POSTS", "FEATURE_POSTS_ALLOWLIST", "FEATURE_POSTS_PERCENT",
		"FEATURE_ACCOUNT_LIFECYCLE", "FEATURE_ACCOUNT_LIFECYCLE_ALLOWLIST", "FEATURE_ACCOUNT_LIFECYCLE_PERCENT",
		"ACCOUNT_DELETE_REAUTH_MAX_AGE", "MODERATION_STAFF_REAUTH_MAX_AGE", "EXPORT_BUCKET", "EXPORT_URL_TTL", "EXPORT_RETENTION", "JOBS_TOPIC",
		"CACHE_POSTS_ENTRIES", "CACHE_AUTHOR_RECENT_ENTRIES",
		"RATE_LIMIT_USER_TIMELINE_PER_MIN", "RATE_LIMIT_POST_CREATE_PER_MIN", "RATE_LIMIT_POST_DELETE_PER_MIN",
		"QUOTA_BLOCKS_PER_DAY", "QUOTA_NEW_ACCOUNT_BLOCKS_PER_DAY",
		"FEATURE_REPORTS", "FEATURE_REPORTS_ALLOWLIST", "FEATURE_REPORTS_PERCENT",
		"RATE_LIMIT_REPORT_PER_MIN", "QUOTA_REPORTS_PER_DAY", "QUOTA_NEW_ACCOUNT_REPORTS_PER_DAY",
		"RATE_LIMIT_GRAPH_FOLLOW_PER_MIN", "RATE_LIMIT_GRAPH_BLOCK_PER_MIN", "RATE_LIMIT_GRAPH_LIST_PER_MIN",
		"GRAPH_MUTATIONS_PER_DAY", "BOOKMARK_MUTATIONS_PER_DAY", "K_SERVICE", "CLOUD_RUN_JOB", "FIRESTORE_EMULATOR_HOST", "PUBSUB_EMULATOR_HOST", "STORAGE_EMULATOR_HOST",
		"FIREBASE_AUTH_EMULATOR_HOST", "TIMELINE_TOKEN_TTL",
		"FEATURE_CONTENT_DISCLOSURE", "FEATURE_CONTENT_DISCLOSURE_ALLOWLIST", "FEATURE_CONTENT_DISCLOSURE_PERCENT",
		"FEATURE_REPLY_AUDIENCE", "FEATURE_REPLY_AUDIENCE_ALLOWLIST", "FEATURE_REPLY_AUDIENCE_PERCENT",
		"FEATURE_SCHEDULED_POSTS", "FEATURE_SCHEDULED_POSTS_ALLOWLIST", "FEATURE_SCHEDULED_POSTS_PERCENT",
		"QUOTA_SCHEDULES_PER_DAY", "QUOTA_NEW_ACCOUNT_SCHEDULES_PER_DAY",
		"SCHEDULED_MAX_PENDING", "SCHEDULED_HORIZON", "SCHEDULED_MIN_LEAD", "SCHEDULED_PER_AUTHOR_PER_RUN",
		"SCHEDULED_SWEEP_LIMIT", "SCHEDULED_SWEEP_MAX_PAGES",
		"SCHEDULED_SWEEP_CONCURRENCY", "SCHEDULED_MAX_LATENESS", "SCHEDULED_MAX_ATTEMPTS", "SCHEDULED_TERMINAL_TTL",
		"FEATURE_BOOKMARKS", "FEATURE_BOOKMARKS_ALLOWLIST", "FEATURE_BOOKMARKS_PERCENT",
		"QUOTA_BOOKMARKS_PER_DAY", "QUOTA_NEW_ACCOUNT_BOOKMARKS_PER_DAY", "BOOKMARKS_MAX_PER_USER",
		"RATE_LIMIT_BOOKMARKS_PER_MIN", "RATE_LIMIT_BOOKMARKS_LIST_PER_MIN",
		"FEATURE_MESSAGING", "FEATURE_MESSAGING_ALLOWLIST", "FEATURE_MESSAGING_PERCENT",
		"RATE_LIMIT_MESSAGES_SEND_PER_MIN", "RATE_LIMIT_MESSAGES_READ_PER_MIN", "RATE_LIMIT_NOTIFICATIONS_LIST_PER_MIN", "RATE_LIMIT_GET_ME_PER_MIN", "MESSAGES_SENDS_PER_DAY", "MESSAGES_MARK_READ_PER_DAY", "MESSAGES_MUTATIONS_PER_DAY", "MESSAGES_NEW_ACCOUNT_SENDS_PER_DAY",
		"RATE_LIMIT_MESSAGES_COMMIT_PER_MIN", "RATE_LIMIT_MESSAGES_SYNC_PER_MIN", "MESSAGES_COMMITS_PER_DAY", "MESSAGES_COMMITS_PER_CONVERSATION_PER_DAY", "MESSAGES_RESETS_PER_DAY",
		"QUOTA_DM_NEW_CONVERSATIONS_PER_DAY", "QUOTA_NEW_ACCOUNT_DM_NEW_CONVERSATIONS_PER_DAY", "MESSAGES_REQUEST_MAX_UNANSWERED",
		"MESSAGES_PUSHES_PER_RECIPIENT_PER_HOUR", "CACHE_MESSAGING_CONVERSATION_ENTRIES",
		"FEATURE_PROFILE_EXTRAS", "FEATURE_PROFILE_EXTRAS_ALLOWLIST", "FEATURE_PROFILE_EXTRAS_PERCENT",
		"FEATURE_PROFILE_TABS", "FEATURE_PROFILE_TABS_ALLOWLIST", "FEATURE_PROFILE_TABS_PERCENT",
		"FEATURE_LIKES_LIST", "FEATURE_LIKES_LIST_ALLOWLIST", "FEATURE_LIKES_LIST_PERCENT",
		"FEATURE_FOLLOW_SUGGESTIONS", "FEATURE_FOLLOW_SUGGESTIONS_ALLOWLIST", "FEATURE_FOLLOW_SUGGESTIONS_PERCENT",
		"FEATURE_PRIVATE_ACCOUNTS", "FEATURE_PRIVATE_ACCOUNTS_ALLOWLIST", "FEATURE_PRIVATE_ACCOUNTS_PERCENT",
		"QUOTA_PRIVACY_TOGGLES_PER_DAY", "PROTECTED_AUTHORS_MAX", "PROTECTED_SET_MAX_STALE", "RATE_LIMIT_FOLLOW_REQUESTS_RESPOND_PER_MIN",
		"RATE_LIMIT_SUGGESTIONS_PER_MIN", "RATE_LIMIT_LIKES_LIST_PER_MIN", "RATE_LIMIT_PROFILE_RELATIONSHIP_PER_MIN", "PROFILE_UPDATES_PER_DAY",
		"FEATURE_SEARCH", "FEATURE_SEARCH_ALLOWLIST", "FEATURE_SEARCH_PERCENT", "FEATURE_TRENDS", "FEATURE_TRENDS_ALLOWLIST", "FEATURE_TRENDS_PERCENT",
		"RATE_LIMIT_SEARCH_PEOPLE_PER_MIN", "RATE_LIMIT_SEARCH_POSTS_PER_MIN", "RATE_LIMIT_SEARCH_DIRECTORY_PER_MIN", "RATE_LIMIT_DM_SUGGESTIONS_PER_MIN", "CACHE_SEARCH_PREFIX_ENTRIES", "CACHE_SEARCH_TAG_ENTRIES",
		"TRENDS_MIN_AUTHORS", "TRENDS_MAX_POSTS_PER_AUTHOR", "TRENDS_MAX_POSTS_PER_RUN", "TRENDS_MIN_INTERVAL", "TRENDS_DENYLIST", "TRENDS_MIN_ACCOUNT_AGE", "TRENDS_MAX_AUTHOR_CHECKS",
		"FEATURE_POLLS", "FEATURE_POLLS_ALLOWLIST", "FEATURE_POLLS_PERCENT", "FEATURE_DRAFTS", "FEATURE_DRAFTS_ALLOWLIST", "FEATURE_DRAFTS_PERCENT",
		"FEATURE_GIF", "FEATURE_GIF_ALLOWLIST", "FEATURE_GIF_PERCENT",
		"POLL_MAX_CHOICES", "POLL_CHOICE_MAX_CODEPOINTS", "POLL_MIN_DURATION", "POLL_MAX_DURATION", "POLL_VOTE_TTL_AFTER_CLOSE", "POLL_VIEWER_VOTES_KEPT",
		"RATE_LIMIT_POLL_VOTE_PER_MIN", "GIF_MAX_FRAMES", "GIF_MAX_EDGE", "GIF_MAX_FRAME_AREA_SUM", "MEDIA_MAX_SCREEN_ATTEMPTS", "MEDIA_MAX_SCREEN_RETRIES", "MEDIA_VISION_UNITS_PER_DAY", "MEDIA_VISION_UNITS_PER_DAY_NEW_ACCOUNT", "MEDIA_VISION_UNITS_PER_MONTH", "RATE_LIMIT_MEDIA_FINALIZE_PER_MIN", "POLL_VOTE_CHANGES_MAX",
		"SUGGESTIONS_SAMPLE_FOLLOWEES", "SUGGESTIONS_EDGE_LIMIT", "SUGGESTIONS_HYDRATE_MAX", "SUGGESTIONS_MAX_RESULTS", "SUGGESTIONS_CACHE_TTL", "SUGGESTED_USER_IDS", "PROFILE_MEDIA_RETIRE", "MEDIA_ORPHAN_SWEEP",
		"FEATURE_COMMUNITIES", "FEATURE_COMMUNITIES_ALLOWLIST", "FEATURE_COMMUNITIES_PERCENT", "COMMUNITY_CREATORS", "COMMUNITY_CREATION", "COMMUNITY_CREATE_MIN_ACCOUNT_AGE", "COMMUNITY_PRIVATE",
		"FEATURE_CRASH_REPORTING", "FEATURE_CRASH_REPORTING_ALLOWLIST", "FEATURE_CRASH_REPORTING_PERCENT",
		"FEATURE_ANALYTICS", "FEATURE_ANALYTICS_ALLOWLIST", "FEATURE_ANALYTICS_PERCENT",
		"RATE_LIMIT_COMMUNITIES_WRITE_PER_MIN", "RATE_LIMIT_COMMUNITIES_READ_PER_MIN", "RATE_LIMIT_COMMUNITY_TIMELINE_PER_MIN",
		"COMMUNITY_MOD_ACTIONS_PER_DAY", "COMMUNITY_POSTS_PER_COMMUNITY_PER_DAY", "SEARCH_PEOPLE_CALLS_PER_DAY", "FOLLOW_LIST_CALLS_PER_DAY",
		"QUOTA_COMMUNITY_JOINS_PER_DAY", "QUOTA_NEW_ACCOUNT_COMMUNITY_JOINS_PER_DAY", "QUOTA_COMMUNITY_POSTS_PER_DAY", "QUOTA_NEW_ACCOUNT_COMMUNITY_POSTS_PER_DAY",
		"COMMUNITIES_MAX_OWNED", "COMMUNITIES_MAX_JOINED", "COMMUNITY_MAX_MODERATORS", "COMMUNITY_MAX_RULES", "COMMUNITY_RECENT_REMOVALS_MAX", "COMMUNITY_MODLOG_MAX",
		"CACHE_COMMUNITIES_ENTRIES", "CACHE_COMMUNITY_FEED_ENTRIES", "CACHE_COMMUNITY_MEMBERS_ENTRIES",
		"FEATURE_BEACONS", "FEATURE_BEACONS_ALLOWLIST", "FEATURE_BEACONS_PERCENT",
		"FEATURE_BEACON_QUICK_JOIN", "FEATURE_BEACON_QUICK_JOIN_ALLOWLIST", "FEATURE_BEACON_QUICK_JOIN_PERCENT",
		"FEATURE_COMMUNITY_MEMBER_SEARCH", "FEATURE_COMMUNITY_MEMBER_SEARCH_ALLOWLIST", "FEATURE_COMMUNITY_MEMBER_SEARCH_PERCENT",
		"FEATURE_DM_POST_SHARE", "FEATURE_DM_POST_SHARE_ALLOWLIST", "FEATURE_DM_POST_SHARE_PERCENT",
		"FEATURE_DM_SHARE_CHECK", "FEATURE_DM_SHARE_CHECK_ALLOWLIST", "FEATURE_DM_SHARE_CHECK_PERCENT",
		"RATE_LIMIT_MESSAGES_SHARE_CHECK_PER_MIN", "MESSAGES_SHARE_CHECKS_PER_DAY",
		"FEATURE_SHARE_COUNT", "FEATURE_SHARE_COUNT_ALLOWLIST", "FEATURE_SHARE_COUNT_PERCENT",
		"FEATURE_HANDLE_SUGGESTIONS", "FEATURE_HANDLE_SUGGESTIONS_ALLOWLIST", "FEATURE_HANDLE_SUGGESTIONS_PERCENT",
		"FEATURE_LIST_FOLLOWS", "FEATURE_LIST_FOLLOWS_ALLOWLIST", "FEATURE_LIST_FOLLOWS_PERCENT",
		"FEATURE_LIST_SUGGESTIONS", "FEATURE_LIST_SUGGESTIONS_ALLOWLIST", "FEATURE_LIST_SUGGESTIONS_PERCENT",
		"FEATURE_BOOKMARK_HISTORY", "FEATURE_BOOKMARK_HISTORY_ALLOWLIST", "FEATURE_BOOKMARK_HISTORY_PERCENT",
		"FEATURE_ARTICLE_IMAGES", "FEATURE_ARTICLE_IMAGES_ALLOWLIST", "FEATURE_ARTICLE_IMAGES_PERCENT",
		"FEATURE_EXPORT_ZIP", "FEATURE_EXPORT_ZIP_ALLOWLIST", "FEATURE_EXPORT_ZIP_PERCENT",
		"FEATURE_MESSAGE_SEARCH", "FEATURE_MESSAGE_SEARCH_ALLOWLIST", "FEATURE_MESSAGE_SEARCH_PERCENT",
		"FEATURE_SEARCH_LISTS", "FEATURE_SEARCH_LISTS_ALLOWLIST", "FEATURE_SEARCH_LISTS_PERCENT",
		"FEATURE_SEARCH_FILTERS", "FEATURE_SEARCH_FILTERS_ALLOWLIST", "FEATURE_SEARCH_FILTERS_PERCENT",
		"FEATURE_LOCATION", "FEATURE_LOCATION_ALLOWLIST", "FEATURE_LOCATION_PERCENT",
		"FEATURE_PUBLIC_IDS", "FEATURE_PUBLIC_IDS_ALLOWLIST", "FEATURE_PUBLIC_IDS_PERCENT",
		"FEATURE_DM_SUGGESTIONS", "FEATURE_DM_SUGGESTIONS_ALLOWLIST", "FEATURE_DM_SUGGESTIONS_PERCENT",
		"FEATURE_E2EE_DM", "FEATURE_E2EE_DM_ALLOWLIST", "FEATURE_E2EE_DM_PERCENT",
		"FEATURE_DEVICE_SIGN_OUT", "FEATURE_DEVICE_SIGN_OUT_ALLOWLIST", "FEATURE_DEVICE_SIGN_OUT_PERCENT",
		"FEATURE_E2EE_REQUIRED", "FEATURE_E2EE_REQUIRED_ALLOWLIST", "FEATURE_E2EE_REQUIRED_PERCENT",
		"FEATURE_E2EE_CLAIM", "FEATURE_E2EE_CLAIM_ALLOWLIST", "FEATURE_E2EE_CLAIM_PERCENT",
		"RATE_LIMIT_SHARES_PER_MIN", "SHARES_RECORDED_PER_DAY", "EXPLORE_HIDDEN_PER_DAY",
		"STORY_NODES_ADDED_PER_DAY", "STORY_VOTES_PER_DAY", "STORY_REPORTS_PER_DAY",
		"ENGAGEMENT_MUTATIONS_PER_DAY", "RESTRICTED_BLOCKS_ENGAGEMENT",
		"RATE_LIMIT_RANKINGS_SIGNALS_PER_MIN", "RATE_LIMIT_RANKINGS_REGION_PER_MIN", "RANKINGS_SIGNALS_PER_DAY", "RANKINGS_REGION_CHANGES_PER_DAY",
		"FEATURE_POST_VIEWS", "FEATURE_POST_VIEWS_ALLOWLIST", "FEATURE_POST_VIEWS_PERCENT", "POST_VIEWS_PUBLIC_THRESHOLD",
		"FEATURE_CREATOR_INSIGHTS", "FEATURE_CREATOR_INSIGHTS_ALLOWLIST", "FEATURE_CREATOR_INSIGHTS_PERCENT", "RATE_LIMIT_CREATOR_INSIGHTS_PER_MIN", "CREATOR_INSIGHTS_STATS_SINCE",
		"HOT_COUNTER_THRESHOLD", "HOT_SOCIAL_COUNTER_THRESHOLD", "GROUP_READ_POSITIONS",
		"RATE_LIMIT_IMPRESSIONS_PER_MIN", "IMPRESSIONS_RECORDED_PER_DAY",
		"FEATURE_VERIFIED_TICKS", "FEATURE_VERIFIED_TICKS_ALLOWLIST", "FEATURE_VERIFIED_TICKS_PERCENT",
		"FEATURE_PLUS_SALES", "FEATURE_PLUS_SALES_ALLOWLIST", "FEATURE_PLUS_SALES_PERCENT",
		"RATE_LIMIT_BEACONS_WRITE_PER_MIN", "RATE_LIMIT_BEACONS_ACTION_PER_MIN", "RATE_LIMIT_BEACONS_READ_PER_MIN", "BEACONS_CREATED_PER_DAY", "BEACONS_CANCELLED_PER_DAY",
		"RATE_LIMIT_LOCATION_READ_PER_MIN", "RATE_LIMIT_LOCATION_WRITE_PER_MIN", "RATE_LIMIT_LOCATION_CLEAR_PER_MIN", "LOCATION_CONSENT_CHANGES_PER_DAY", "LOCATION_AREA_CHANGES_PER_DAY", "LOCATION_CONSENT_MIN_COPY_VERSION", "LOCATION_CONSENT_COPY_VERSION", "LOCATION_NEARBY_K_MIN",
		"BEACONS_MAX_OPEN_PER_USER", "BEACONS_MAX_PENDING_REQUESTS", "BEACONS_MAX_OPEN_SPOTS",
		"RATE_LIMIT_KEYS_WRITE_PER_MIN", "RATE_LIMIT_KEYS_READ_PER_MIN", "RATE_LIMIT_KEYS_CLAIM_PER_MIN", "KEYS_CLAIMS_PER_DAY", "KEYS_CLAIMS_PER_TARGET_PER_DAY", "KEYS_OWN_CLAIMS_PER_DAY",
		"KEYS_DEVICE_LOOKUPS_PER_DAY", "KEYS_NEW_ACCOUNT_DEVICE_LOOKUPS_PER_DAY", "KEYS_SESSION_REVOKES_PER_DAY",
	}
	for _, k := range keys {
		t.Setenv(k, "")
		os.Unsetenv(k)
	}
}

func TestLoad_LocalDefaults(t *testing.T) {
	clearEnv(t)
	cfg, err := Load()
	if err != nil {
		t.Fatalf("Load() error = %v", err)
	}
	if cfg.Env != "local" {
		t.Errorf("Env = %q, want local", cfg.Env)
	}
	if cfg.ProjectID != "demo-dzeroth-local" {
		t.Errorf("ProjectID = %q, want demo-dzeroth-local", cfg.ProjectID)
	}
	if cfg.Degraded != DegradedOff {
		t.Errorf("Degraded = %q, want off", cfg.Degraded)
	}
	if cfg.AppCheck != AppCheckMonitor {
		t.Errorf("AppCheck = %q, want monitor (local default)", cfg.AppCheck)
	}
	if cfg.Port != "8081" {
		t.Errorf("Port = %q, want 8081 (M10: never collide with the Firestore emulator's fixed port 8080)", cfg.Port)
	}
	if len(cfg.CursorHMACKey) == 0 {
		t.Error("CursorHMACKey should have a local dev default")
	}
	if cfg.Quota.ReportsPerDay != 20 || cfg.Quota.NewAccountReportsPerDay != 5 || cfg.Quota.DMNewConversationsPerDay != 20 || cfg.Quota.SignInMethodRemovalsPerDay != 10 {
		t.Errorf("unexpected quota defaults: %+v", cfg.Quota)
	}
	if cfg.FeatureSignInMethods.Name != "sign_in_methods" || cfg.FeatureSignInMethods.Mode != flags.Off {
		t.Errorf("FeatureSignInMethods = %+v, want name=sign_in_methods mode=off", cfg.FeatureSignInMethods)
	}
	if cfg.RateLimit.PerUserPerMinute != 60 {
		t.Errorf("RateLimit.PerUserPerMinute = %d, want 60", cfg.RateLimit.PerUserPerMinute)
	}
	if cfg.RateLimit.PerIPPerMinute != 1200 {
		t.Errorf("RateLimit.PerIPPerMinute = %d, want 1200 (many signed-in people behind one address)", cfg.RateLimit.PerIPPerMinute)
	}
	if cfg.RateLimit.PreAuthIPPerMinute != 120 {
		t.Errorf("RateLimit.PreAuthIPPerMinute = %d, want 120 (M1 default)", cfg.RateLimit.PreAuthIPPerMinute)
	}
	if len(cfg.CORSAllowedOrigins) == 0 {
		t.Error("expected CORS to default on for local dev origins")
	}
	if cfg.TrustedProxyHops != 1 {
		t.Errorf("TrustedProxyHops = %d, want 1 (default: current/original rightmost-entry behavior)", cfg.TrustedProxyHops)
	}
}

// TestLoad_AccountLifecycle: the flag defaults off and the reauth window defaults to 5m; a window of 0,
// a negative one, one over 10m or an unparsable one fails startup with a clear error naming the variable.
func TestLoad_AccountLifecycle(t *testing.T) {
	tests := []struct {
		name    string
		flag    string
		maxAge  string
		wantErr string
		wantAge time.Duration
		wantOn  bool
	}{
		{name: "defaults", wantAge: 5 * time.Minute},
		{name: "flag on, 10m max", flag: "on", maxAge: "10m", wantAge: 10 * time.Minute, wantOn: true},
		{name: "zero", maxAge: "0", wantErr: "ACCOUNT_DELETE_REAUTH_MAX_AGE must be > 0"},
		{name: "negative", maxAge: "-1m", wantErr: "ACCOUNT_DELETE_REAUTH_MAX_AGE must be > 0"},
		{name: "over 10m", maxAge: "10m1s", wantErr: "ACCOUNT_DELETE_REAUTH_MAX_AGE must be > 0"},
		{name: "unparsable", maxAge: "soon", wantErr: "ACCOUNT_DELETE_REAUTH_MAX_AGE"},
		{name: "bad flag mode", flag: "maybe", wantErr: "FEATURE_ACCOUNT_LIFECYCLE"},
	}
	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			clearEnv(t)
			t.Setenv("FEATURE_ACCOUNT_LIFECYCLE", tc.flag)
			t.Setenv("ACCOUNT_DELETE_REAUTH_MAX_AGE", tc.maxAge)
			cfg, err := Load()
			if tc.wantErr != "" {
				if err == nil || !strings.Contains(err.Error(), tc.wantErr) {
					t.Fatalf("Load() error = %v, want containing %q", err, tc.wantErr)
				}
				return
			}
			if err != nil {
				t.Fatalf("Load() error = %v", err)
			}
			if cfg.AccountDeleteReauthMaxAge != tc.wantAge {
				t.Errorf("AccountDeleteReauthMaxAge = %s, want %s", cfg.AccountDeleteReauthMaxAge, tc.wantAge)
			}
			reg := flags.NewRegistry(cfg.FeatureAccountLifecycle)
			if got := reg.Enabled("uid-1", "account_lifecycle"); got != tc.wantOn {
				t.Errorf("account_lifecycle enabled = %v, want %v", got, tc.wantOn)
			}
		})
	}
}

// TestLoad_AccountExportSettings: the defaults and the bounds on the signed-URL lifetime and the
// export retention, which a typo must not turn into a bearer URL valid for days.
func TestLoad_AccountExportSettings(t *testing.T) {
	tests := []struct {
		name      string
		env       map[string]string
		wantErr   string
		wantTTL   time.Duration
		wantKeep  time.Duration
		wantBkt   string
		wantTopic string
	}{
		{name: "defaults", wantTTL: 15 * time.Minute, wantKeep: 168 * time.Hour, wantBkt: "demo-dzeroth-local-exports", wantTopic: "jobs"},
		{name: "overrides", env: map[string]string{"EXPORT_BUCKET": "b", "EXPORT_URL_TTL": "1h", "EXPORT_RETENTION": "24h", "JOBS_TOPIC": "t"},
			wantTTL: time.Hour, wantKeep: 24 * time.Hour, wantBkt: "b", wantTopic: "t"},
		{name: "ttl zero", env: map[string]string{"EXPORT_URL_TTL": "0"}, wantErr: "EXPORT_URL_TTL must be > 0"},
		{name: "ttl over 1h", env: map[string]string{"EXPORT_URL_TTL": "61m"}, wantErr: "EXPORT_URL_TTL must be > 0"},
		{name: "ttl unparsable", env: map[string]string{"EXPORT_URL_TTL": "soon"}, wantErr: "EXPORT_URL_TTL"},
		{name: "retention negative", env: map[string]string{"EXPORT_RETENTION": "-1h"}, wantErr: "EXPORT_RETENTION must be > 0"},
		{name: "retention over 7d", env: map[string]string{"EXPORT_RETENTION": "169h"}, wantErr: "EXPORT_RETENTION must be > 0"},
		{name: "retention unparsable", env: map[string]string{"EXPORT_RETENTION": "x"}, wantErr: "EXPORT_RETENTION"},
	}
	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			clearEnv(t)
			for k, v := range tc.env {
				t.Setenv(k, v)
			}
			cfg, err := Load()
			if tc.wantErr != "" {
				if err == nil || !strings.Contains(err.Error(), tc.wantErr) {
					t.Fatalf("Load() error = %v, want containing %q", err, tc.wantErr)
				}
				return
			}
			if err != nil {
				t.Fatalf("Load() error = %v", err)
			}
			if cfg.ExportURLTTL != tc.wantTTL || cfg.ExportRetention != tc.wantKeep || cfg.ExportBucket != tc.wantBkt || cfg.JobsTopic != tc.wantTopic {
				t.Errorf("got ttl=%s keep=%s bucket=%s topic=%s", cfg.ExportURLTTL, cfg.ExportRetention, cfg.ExportBucket, cfg.JobsTopic)
			}
		})
	}
}

func TestLoad_TrustedProxyHopsOverride(t *testing.T) {
	clearEnv(t)
	t.Setenv("TRUSTED_PROXY_HOPS", "2")
	cfg, err := Load()
	if err != nil {
		t.Fatalf("Load() error = %v", err)
	}
	if cfg.TrustedProxyHops != 2 {
		t.Errorf("TrustedProxyHops = %d, want 2", cfg.TrustedProxyHops)
	}
}

func TestLoad_InvalidTrustedProxyHops(t *testing.T) {
	clearEnv(t)
	t.Setenv("TRUSTED_PROXY_HOPS", "not-an-int")
	if _, err := Load(); err == nil {
		t.Fatal("expected error for invalid TRUSTED_PROXY_HOPS")
	}
}

func TestLoad_PreAuthIPPerMinuteOverride(t *testing.T) {
	clearEnv(t)
	t.Setenv("RATE_LIMIT_PRE_AUTH_IP_PER_MIN", "42")
	cfg, err := Load()
	if err != nil {
		t.Fatalf("Load() error = %v", err)
	}
	if cfg.RateLimit.PreAuthIPPerMinute != 42 {
		t.Errorf("RateLimit.PreAuthIPPerMinute = %d, want 42", cfg.RateLimit.PreAuthIPPerMinute)
	}
}

func TestLoad_ProjectIDFallbacks(t *testing.T) {
	tests := []struct {
		name string
		env  string
		val  string
	}{
		{"GOOGLE_CLOUD_PROJECT", "GOOGLE_CLOUD_PROJECT", "dzeroth-dev"},
		{"GCP_PROJECT_ID", "GCP_PROJECT_ID", "dzeroth-dev"},
		{"GCP_PROJECT", "GCP_PROJECT", "dzeroth-dev"},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			clearEnv(t)
			t.Setenv(tt.env, tt.val)
			cfg, err := Load()
			if err != nil {
				t.Fatalf("Load() error = %v", err)
			}
			if cfg.ProjectID != tt.val {
				t.Errorf("ProjectID = %q, want %q", cfg.ProjectID, tt.val)
			}
		})
	}
}

func TestLoad_ProdRequiresInternalOIDC(t *testing.T) {
	base := func(t *testing.T) {
		t.Helper()
		clearEnv(t)
		t.Setenv("ENV", "prod")
		t.Setenv("FIREBASE_PROJECT_ID", "dzeroth-prod")
		t.Setenv("CURSOR_HMAC_KEY", testCursorKey)
	}

	t.Run("both unset", func(t *testing.T) {
		base(t)
		if _, err := Load(); err == nil {
			t.Fatal("expected error when INTERNAL_OIDC_AUDIENCE/INTERNAL_OIDC_ALLOWED_EMAILS are unset in prod")
		}
	})
	t.Run("audience unset", func(t *testing.T) {
		base(t)
		t.Setenv("INTERNAL_OIDC_ALLOWED_EMAILS", "sa@x.iam.gserviceaccount.com")
		if _, err := Load(); err == nil {
			t.Fatal("expected error when INTERNAL_OIDC_AUDIENCE is unset in prod")
		}
	})
	t.Run("allowed emails unset", func(t *testing.T) {
		base(t)
		t.Setenv("INTERNAL_OIDC_AUDIENCE", "https://api-xyz.a.run.app")
		if _, err := Load(); err == nil {
			t.Fatal("expected error when INTERNAL_OIDC_ALLOWED_EMAILS is unset in prod")
		}
	})
	t.Run("both set", func(t *testing.T) {
		base(t)
		t.Setenv("INTERNAL_OIDC_AUDIENCE", "https://api-xyz.a.run.app")
		t.Setenv("INTERNAL_OIDC_ALLOWED_EMAILS", "sa@x.iam.gserviceaccount.com")
		if _, err := Load(); err != nil {
			t.Fatalf("Load() error = %v, want nil once both are set", err)
		}
	})
}

func TestLoad_CORSOffByDefaultOutsideLocal(t *testing.T) {
	clearEnv(t)
	t.Setenv("ENV", "dev")
	t.Setenv("FIREBASE_PROJECT_ID", "dzeroth-dev")
	t.Setenv("CURSOR_HMAC_KEY", testCursorKey)
	t.Setenv("INTERNAL_OIDC_AUDIENCE", "https://api-xyz.a.run.app")
	t.Setenv("INTERNAL_OIDC_ALLOWED_EMAILS", "sa@x.iam.gserviceaccount.com")

	cfg, err := Load()
	if err != nil {
		t.Fatalf("Load() error = %v", err)
	}
	if len(cfg.CORSAllowedOrigins) != 0 {
		t.Errorf("CORSAllowedOrigins = %v, want empty (off) outside local with no CORS_ALLOWED_ORIGINS set", cfg.CORSAllowedOrigins)
	}
	if cfg.Port != "8080" {
		t.Errorf("Port = %q, want 8080 outside local", cfg.Port)
	}

	t.Setenv("CORS_ALLOWED_ORIGINS", "https://app.example.com, https://admin.example.com")
	cfg2, err := Load()
	if err != nil {
		t.Fatalf("Load() error = %v", err)
	}
	if len(cfg2.CORSAllowedOrigins) != 2 {
		t.Fatalf("CORSAllowedOrigins = %v, want 2 entries", cfg2.CORSAllowedOrigins)
	}
}

func TestLoad_RefusesLocalOnCloudRun(t *testing.T) {
	for _, tc := range []struct{ name, env, key string }{
		{"service, ENV unset", "", "K_SERVICE"},
		{"service, ENV=local", "local", "K_SERVICE"},
	} {
		t.Run(tc.name, func(t *testing.T) {
			clearEnv(t)
			t.Setenv(tc.key, "api")
			if tc.env != "" {
				t.Setenv("ENV", tc.env)
			}
			_, err := Load()
			if err == nil || !strings.Contains(err.Error(), tc.key) {
				t.Fatalf("Load() error = %v, want a refusal mentioning %s", err, tc.key)
			}
		})
	}
}

func TestLoad_DevAndProdLoadOnCloudRun(t *testing.T) {
	for _, env := range []string{"dev", "prod"} {
		t.Run(env, func(t *testing.T) {
			clearEnv(t)
			t.Setenv("K_SERVICE", "api")
			t.Setenv("ENV", env)
			t.Setenv("FIREBASE_PROJECT_ID", "dzeroth-"+env)
			t.Setenv("CURSOR_HMAC_KEY", testCursorKey)
			t.Setenv("INTERNAL_OIDC_AUDIENCE", "https://api-xyz.a.run.app")
			t.Setenv("INTERNAL_OIDC_ALLOWED_EMAILS", "sa@x.iam.gserviceaccount.com")
			if _, err := Load(); err != nil {
				t.Fatalf("Load() error = %v, want nil", err)
			}
		})
	}
}

func TestLoad_RefusesLocalOnCloudRunJob(t *testing.T) {
	clearEnv(t)
	t.Setenv("CLOUD_RUN_JOB", "backfill")
	defer os.Unsetenv("CLOUD_RUN_JOB")
	if _, err := Load(); err == nil {
		t.Fatal("expected error for unset ENV with CLOUD_RUN_JOB set")
	}
}

func TestLoad_RejectsUnknownEnv(t *testing.T) {
	for _, env := range []string{"staging", "Prod", " prod", "production"} {
		clearEnv(t)
		t.Setenv("ENV", env)
		t.Setenv("FIREBASE_PROJECT_ID", "p")
		t.Setenv("CURSOR_HMAC_KEY", testCursorKey)
		if _, err := Load(); err == nil {
			t.Fatalf("expected error for ENV=%q", env)
		}
	}
}

func TestLoad_RejectsEmulatorHostsOutsideLocal(t *testing.T) {
	for _, k := range []string{"FIREBASE_AUTH_EMULATOR_HOST", "FIRESTORE_EMULATOR_HOST", "PUBSUB_EMULATOR_HOST", "STORAGE_EMULATOR_HOST"} {
		clearEnv(t)
		t.Setenv("ENV", "dev")
		t.Setenv("FIREBASE_PROJECT_ID", "p")
		t.Setenv("CURSOR_HMAC_KEY", testCursorKey)
		t.Setenv(k, "localhost:1")
		if _, err := Load(); err == nil {
			t.Fatalf("expected error with %s set in dev", k)
		}
	}
}

func TestLoad_ProdRequiresProjectID(t *testing.T) {
	clearEnv(t)
	t.Setenv("ENV", "prod")
	if _, err := Load(); err == nil {
		t.Fatal("expected error when FIREBASE_PROJECT_ID is unset in prod")
	}
}

func TestLoad_ProdRequiresCursorKey(t *testing.T) {
	clearEnv(t)
	t.Setenv("ENV", "prod")
	t.Setenv("FIREBASE_PROJECT_ID", "dzeroth-prod")
	if _, err := Load(); err == nil {
		t.Fatal("expected error when CURSOR_HMAC_KEY is unset in prod")
	}
}

func TestLoad_InvalidDegradedMode(t *testing.T) {
	clearEnv(t)
	t.Setenv("DEGRADED_MODE", "bogus")
	if _, err := Load(); err == nil {
		t.Fatal("expected error for invalid DEGRADED_MODE")
	}
}

func TestLoad_InvalidAppCheckMode(t *testing.T) {
	clearEnv(t)
	t.Setenv("APP_CHECK_MODE", "bogus")
	if _, err := Load(); err == nil {
		t.Fatal("expected error for invalid APP_CHECK_MODE")
	}
}

func TestLoad_InvalidDuration(t *testing.T) {
	clearEnv(t)
	t.Setenv("SHUTDOWN_TIMEOUT", "not-a-duration")
	if _, err := Load(); err == nil {
		t.Fatal("expected error for invalid duration")
	}
}

func TestLoad_InvalidInt(t *testing.T) {
	clearEnv(t)
	t.Setenv("QUOTA_REPORTS_PER_DAY", "not-an-int")
	if _, err := Load(); err == nil {
		t.Fatal("expected error for invalid int")
	}
}

func TestLoad_Overrides(t *testing.T) {
	clearEnv(t)
	t.Setenv("ENV", "dev")
	t.Setenv("FIREBASE_PROJECT_ID", "dzeroth-dev")
	t.Setenv("CURSOR_HMAC_KEY", testCursorKey)
	t.Setenv("PORT", "9090")
	t.Setenv("DEGRADED_MODE", "readonly")
	t.Setenv("APP_CHECK_MODE", "enforce")
	t.Setenv("CACHE_TTL", "30s")
	t.Setenv("INTERNAL_OIDC_AUDIENCE", "https://api-xyz.a.run.app")
	t.Setenv("INTERNAL_OIDC_ALLOWED_EMAILS", "a@x.iam.gserviceaccount.com, b@x.iam.gserviceaccount.com")

	cfg, err := Load()
	if err != nil {
		t.Fatalf("Load() error = %v", err)
	}
	if cfg.ProjectID != "dzeroth-dev" {
		t.Errorf("ProjectID = %q", cfg.ProjectID)
	}
	if cfg.Port != "9090" {
		t.Errorf("Port = %q", cfg.Port)
	}
	if cfg.Degraded != DegradedReadonly {
		t.Errorf("Degraded = %q", cfg.Degraded)
	}
	if cfg.AppCheck != AppCheckEnforce {
		t.Errorf("AppCheck = %q", cfg.AppCheck)
	}
	if cfg.CacheTTL != 30*time.Second {
		t.Errorf("CacheTTL = %v", cfg.CacheTTL)
	}
	if len(cfg.InternalOIDCAllowedEmails) != 2 {
		t.Fatalf("InternalOIDCAllowedEmails = %v", cfg.InternalOIDCAllowedEmails)
	}
}

// TestLoad_CacheTTLGuard: CACHE_TTL must stay <= 60 s, below the 120 s deletion start gate, and above 0 (the cache
// treats ttl <= 0 as "never expires", which would hide a session cut or a status change from other instances; SA L2).
func TestLoad_CacheTTLGuard(t *testing.T) {
	tooLong := []string{"CACHE_TTL", "60s", "120s"}
	notPositive := []string{"CACHE_TTL", "positive", "never expire"}
	tests := []struct {
		name    string
		ttl     string   // "" = unset (default)
		wantErr []string // nil = loads; else the error mentions each
	}{
		{"default", "", nil},
		{"boundary 60s ok", "60s", nil},
		{"1ms ok", "1ms", nil},
		{"61s rejected", "61s", tooLong},
		{"120s rejected", "120s", tooLong},
		{"0s rejected", "0s", notPositive},
		{"negative rejected", "-1s", notPositive},
	}
	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			clearEnv(t)
			if tc.ttl != "" {
				t.Setenv("CACHE_TTL", tc.ttl)
			}
			cfg, err := Load()
			if tc.wantErr != nil {
				if err == nil {
					t.Fatal("expected error")
				}
				for _, want := range tc.wantErr {
					if !strings.Contains(err.Error(), want) {
						t.Errorf("error %q does not mention %q", err, want)
					}
				}
				return
			}
			if err != nil {
				t.Fatalf("Load() error = %v", err)
			}
			if cfg.CacheTTL > MaxCacheTTL || cfg.CacheTTL <= 0 {
				t.Errorf("CacheTTL = %v", cfg.CacheTTL)
			}
		})
	}
}

// TestLoad_FeatureGraphDefaults (rollout plan): off in prod, on in dev and local by default.
func TestLoad_FeatureGraphDefaults(t *testing.T) {
	tests := []struct {
		name string
		env  string
		want flags.Mode
	}{
		{"local", "local", flags.On},
		{"dev", "dev", flags.On},
		{"prod", "prod", flags.Off},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			clearEnv(t)
			t.Setenv("ENV", tt.env)
			if tt.env != "local" {
				t.Setenv("FIREBASE_PROJECT_ID", "dzeroth-x")
				t.Setenv("CURSOR_HMAC_KEY", testCursorKey)
				t.Setenv("INTERNAL_OIDC_AUDIENCE", "https://api-xyz.a.run.app")
				t.Setenv("INTERNAL_OIDC_ALLOWED_EMAILS", "sa@x.iam.gserviceaccount.com")
			}
			cfg, err := Load()
			if err != nil {
				t.Fatalf("Load() error = %v", err)
			}
			if cfg.FeatureGraph.Mode != tt.want {
				t.Errorf("FeatureGraph.Mode = %q, want %q", cfg.FeatureGraph.Mode, tt.want)
			}
			if cfg.FeatureGraph.Name != "graph" {
				t.Errorf("FeatureGraph.Name = %q, want graph", cfg.FeatureGraph.Name)
			}
		})
	}
}

func TestLoad_FeatureGraphInvalidModeFailsFast(t *testing.T) {
	clearEnv(t)
	t.Setenv("FEATURE_GRAPH", "maybe")
	if _, err := Load(); err == nil {
		t.Fatal("expected an error for an invalid FEATURE_GRAPH value")
	}
}

func TestLoad_FeatureGraphOverride(t *testing.T) {
	clearEnv(t)
	t.Setenv("FEATURE_GRAPH", "allowlist")
	t.Setenv("FEATURE_GRAPH_ALLOWLIST", "uid-a,uid-b")
	cfg, err := Load()
	if err != nil {
		t.Fatalf("Load() error = %v", err)
	}
	if cfg.FeatureGraph.Mode != flags.Allowlist {
		t.Errorf("FeatureGraph.Mode = %q, want allowlist", cfg.FeatureGraph.Mode)
	}
	if _, ok := cfg.FeatureGraph.Allowlist["uid-a"]; !ok {
		t.Error("expected uid-a in FeatureGraph.Allowlist")
	}
}

// TestLoad_GraphRateLimitDefaults locks in the numbers.
func TestLoad_GraphRateLimitDefaults(t *testing.T) {
	clearEnv(t)
	cfg, err := Load()
	if err != nil {
		t.Fatalf("Load() error = %v", err)
	}
	if cfg.RateLimit.GraphFollowPerMinute != 30 {
		t.Errorf("RateLimit.GraphFollowPerMinute = %d, want 30", cfg.RateLimit.GraphFollowPerMinute)
	}
	if cfg.RateLimit.GraphBlockPerMinute != 20 {
		t.Errorf("RateLimit.GraphBlockPerMinute = %d, want 20", cfg.RateLimit.GraphBlockPerMinute)
	}
	if cfg.RateLimit.GraphListPerMinute != 20 {
		t.Errorf("RateLimit.GraphListPerMinute = %d, want 20", cfg.RateLimit.GraphListPerMinute)
	}
	if cfg.RateLimit.GraphMutationsPerDay != 500 {
		t.Errorf("RateLimit.GraphMutationsPerDay = %d, want 500", cfg.RateLimit.GraphMutationsPerDay)
	}
	// R-N8: CheckHandleAvailability raised from 10 to 20/min.
	if cfg.RateLimit.CheckHandlePerUserPerMinute != 20 {
		t.Errorf("RateLimit.CheckHandlePerUserPerMinute = %d, want 20", cfg.RateLimit.CheckHandlePerUserPerMinute)
	}
}

// m3: a zero or negative daily cap would lock every uid out after one call, so Load rejects it instead of
// treating it as "disabled".
func TestLoad_RejectsNonPositiveDailyCaps(t *testing.T) {
	for _, key := range []string{"BOOKMARK_MUTATIONS_PER_DAY", "PROFILE_UPDATES_PER_DAY"} {
		for _, val := range []string{"0", "-5"} {
			t.Run(key+"="+val, func(t *testing.T) {
				clearEnv(t)
				t.Setenv(key, val)
				_, err := Load()
				if err == nil || !strings.Contains(err.Error(), key) {
					t.Fatalf("Load() error = %v, want an error naming %s", err, key)
				}
			})
		}
	}
	clearEnv(t)
	t.Setenv("PROFILE_UPDATES_PER_DAY", "1")
	if _, err := Load(); err != nil {
		t.Fatalf("a positive cap must load: %v", err)
	}
}

// TestLoad_AuthEmulator: AuthEmulator mirrors FIREBASE_AUTH_EMULATOR_HOST, and Load refuses the
// variable in dev and prod, where the Admin SDK would accept unsigned emulator tokens.
func TestLoad_AuthEmulator(t *testing.T) {
	tests := []struct {
		name        string
		env         string
		host        string
		wantErr     bool
		wantEmulate bool
	}{
		{"local, unset", "local", "", false, false},
		{"local, set", "local", "127.0.0.1:9099", false, true},
		{"dev, unset", "dev", "", false, false},
		{"dev, set", "dev", "127.0.0.1:9099", true, false},
		{"prod, unset", "prod", "", false, false},
		{"prod, set", "prod", "127.0.0.1:9099", true, false},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			clearEnv(t)
			t.Setenv("ENV", tt.env)
			if tt.env != "local" {
				t.Setenv("FIREBASE_PROJECT_ID", "dzeroth-"+tt.env)
				t.Setenv("CURSOR_HMAC_KEY", testCursorKey)
				t.Setenv("INTERNAL_OIDC_AUDIENCE", "https://api-xyz.a.run.app")
				t.Setenv("INTERNAL_OIDC_ALLOWED_EMAILS", "sa@x.iam.gserviceaccount.com")
			}
			if tt.host != "" {
				t.Setenv("FIREBASE_AUTH_EMULATOR_HOST", tt.host)
			}
			cfg, err := Load()
			if (err != nil) != tt.wantErr {
				t.Fatalf("Load() error = %v, wantErr %v", err, tt.wantErr)
			}
			if err == nil && cfg.AuthEmulator != tt.wantEmulate {
				t.Errorf("AuthEmulator = %v, want %v", cfg.AuthEmulator, tt.wantEmulate)
			}
		})
	}
}

// TestLoad_BookmarkMutationsPerDay (M-1): the AddBookmark + RemoveBookmark daily call cap defaults to 1,500
// (200 adds + a 1,000 clear-out + headroom), takes an override, and refuses a value that would lock every user out.
func TestLoad_BookmarkMutationsPerDay(t *testing.T) {
	tests := []struct {
		name    string
		env     map[string]string
		want    int64
		wantErr string
	}{
		{name: "default", want: 1500},
		{name: "override", env: map[string]string{"BOOKMARK_MUTATIONS_PER_DAY": "300"}, want: 300},
		{name: "zero", env: map[string]string{"BOOKMARK_MUTATIONS_PER_DAY": "0"}, wantErr: "BOOKMARK_MUTATIONS_PER_DAY must be > 0"},
		{name: "negative", env: map[string]string{"BOOKMARK_MUTATIONS_PER_DAY": "-5"}, wantErr: "BOOKMARK_MUTATIONS_PER_DAY must be > 0"},
		{name: "unparsable", env: map[string]string{"BOOKMARK_MUTATIONS_PER_DAY": "lots"}, wantErr: "BOOKMARK_MUTATIONS_PER_DAY"},
	}
	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			clearEnv(t)
			for k, v := range tc.env {
				t.Setenv(k, v)
			}
			cfg, err := Load()
			if tc.wantErr != "" {
				if err == nil || !strings.Contains(err.Error(), tc.wantErr) {
					t.Fatalf("Load() error = %v, want containing %q", err, tc.wantErr)
				}
				return
			}
			if err != nil {
				t.Fatalf("Load() error = %v", err)
			}
			if cfg.RateLimit.BookmarkMutationsPerDay != tc.want {
				t.Errorf("BookmarkMutationsPerDay = %d, want %d", cfg.RateLimit.BookmarkMutationsPerDay, tc.want)
			}
		})
	}
}

// TestLoad_ExploreHiddenPerDay: the MarkNotInterested daily call cap defaults to 300, takes an override, and refuses a
// value that would lock every user out.
func TestLoad_ExploreHiddenPerDay(t *testing.T) {
	tests := []struct {
		name    string
		env     map[string]string
		want    int64
		wantErr string
	}{
		{name: "default", want: 300},
		{name: "override", env: map[string]string{"EXPLORE_HIDDEN_PER_DAY": "50"}, want: 50},
		{name: "zero", env: map[string]string{"EXPLORE_HIDDEN_PER_DAY": "0"}, wantErr: "EXPLORE_HIDDEN_PER_DAY must be > 0"},
		{name: "negative", env: map[string]string{"EXPLORE_HIDDEN_PER_DAY": "-5"}, wantErr: "EXPLORE_HIDDEN_PER_DAY must be > 0"},
		{name: "unparsable", env: map[string]string{"EXPLORE_HIDDEN_PER_DAY": "lots"}, wantErr: "EXPLORE_HIDDEN_PER_DAY"},
	}
	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			clearEnv(t)
			for k, v := range tc.env {
				t.Setenv(k, v)
			}
			cfg, err := Load()
			if tc.wantErr != "" {
				if err == nil || !strings.Contains(err.Error(), tc.wantErr) {
					t.Fatalf("Load() error = %v, want containing %q", err, tc.wantErr)
				}
				return
			}
			if err != nil {
				t.Fatalf("Load() error = %v", err)
			}
			if cfg.RateLimit.ExploreHiddenPerDay != tc.want {
				t.Errorf("ExploreHiddenPerDay = %d, want %d", cfg.RateLimit.ExploreHiddenPerDay, tc.want)
			}
		})
	}
}

// TestLoad_EngagementMutationsPerDay: the shared like/repost daily cap defaults to 1000, takes an override, 0 turns it
// off, and a negative or unparsable value is refused (Engagement audit E-07).
func TestLoad_EngagementMutationsPerDay(t *testing.T) {
	tests := []struct {
		name    string
		env     map[string]string
		want    int64
		wantErr string
	}{
		{name: "default", want: 1000},
		{name: "override", env: map[string]string{"ENGAGEMENT_MUTATIONS_PER_DAY": "2000"}, want: 2000},
		{name: "explicit zero", env: map[string]string{"ENGAGEMENT_MUTATIONS_PER_DAY": "0"}, want: 0},
		{name: "negative", env: map[string]string{"ENGAGEMENT_MUTATIONS_PER_DAY": "-1"}, wantErr: "ENGAGEMENT_MUTATIONS_PER_DAY must be >= 0"},
		{name: "unparsable", env: map[string]string{"ENGAGEMENT_MUTATIONS_PER_DAY": "lots"}, wantErr: "ENGAGEMENT_MUTATIONS_PER_DAY"},
	}
	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			clearEnv(t)
			for k, v := range tc.env {
				t.Setenv(k, v)
			}
			cfg, err := Load()
			if tc.wantErr != "" {
				if err == nil || !strings.Contains(err.Error(), tc.wantErr) {
					t.Fatalf("Load() error = %v, want containing %q", err, tc.wantErr)
				}
				return
			}
			if err != nil {
				t.Fatalf("Load() error = %v", err)
			}
			if cfg.RateLimit.EngagementMutationsPerDay != tc.want {
				t.Errorf("EngagementMutationsPerDay = %d, want %d", cfg.RateLimit.EngagementMutationsPerDay, tc.want)
			}
		})
	}
}

// TestLoad_RestrictedBlocksEngagement: on by default, so posting-restricted accounts cannot like or vote; false turns
// it off; anything else is refused (Engagement audit E-08).
func TestLoad_RestrictedBlocksEngagement(t *testing.T) {
	tests := []struct {
		name    string
		env     map[string]string
		want    bool
		wantErr string
	}{
		{name: "default is on", want: true},
		{name: "on", env: map[string]string{"RESTRICTED_BLOCKS_ENGAGEMENT": "true"}, want: true},
		{name: "off", env: map[string]string{"RESTRICTED_BLOCKS_ENGAGEMENT": "false"}, want: false},
		{name: "unparsable", env: map[string]string{"RESTRICTED_BLOCKS_ENGAGEMENT": "sometimes"}, wantErr: "RESTRICTED_BLOCKS_ENGAGEMENT"},
	}
	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			clearEnv(t)
			for k, v := range tc.env {
				t.Setenv(k, v)
			}
			cfg, err := Load()
			if tc.wantErr != "" {
				if err == nil || !strings.Contains(err.Error(), tc.wantErr) {
					t.Fatalf("Load() error = %v, want containing %q", err, tc.wantErr)
				}
				return
			}
			if err != nil {
				t.Fatalf("Load() error = %v", err)
			}
			if cfg.RestrictedBlocksEngagement != tc.want {
				t.Errorf("RestrictedBlocksEngagement = %v, want %v", cfg.RestrictedBlocksEngagement, tc.want)
			}
		})
	}
}

// TestLoad_NotificationPrefsUpdatesPerDay: the UpdateNotificationPrefs daily call cap defaults to 100, takes an
// override, and refuses a value that would lock every user out of their push settings.
func TestLoad_NotificationPrefsUpdatesPerDay(t *testing.T) {
	tests := []struct {
		name    string
		env     map[string]string
		want    int64
		wantErr string
	}{
		{name: "default", want: 100},
		{name: "override", env: map[string]string{"NOTIFICATION_PREFS_UPDATES_PER_DAY": "40"}, want: 40},
		{name: "zero", env: map[string]string{"NOTIFICATION_PREFS_UPDATES_PER_DAY": "0"}, wantErr: "NOTIFICATION_PREFS_UPDATES_PER_DAY must be > 0"},
		{name: "negative", env: map[string]string{"NOTIFICATION_PREFS_UPDATES_PER_DAY": "-1"}, wantErr: "NOTIFICATION_PREFS_UPDATES_PER_DAY must be > 0"},
		{name: "unparsable", env: map[string]string{"NOTIFICATION_PREFS_UPDATES_PER_DAY": "many"}, wantErr: "NOTIFICATION_PREFS_UPDATES_PER_DAY"},
	}
	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			clearEnv(t)
			for k, v := range tc.env {
				t.Setenv(k, v)
			}
			cfg, err := Load()
			if tc.wantErr != "" {
				if err == nil || !strings.Contains(err.Error(), tc.wantErr) {
					t.Fatalf("Load() error = %v, want containing %q", err, tc.wantErr)
				}
				return
			}
			if err != nil {
				t.Fatalf("Load() error = %v", err)
			}
			if cfg.RateLimit.NotificationPrefsUpdatesPerDay != tc.want {
				t.Errorf("NotificationPrefsUpdatesPerDay = %d, want %d", cfg.RateLimit.NotificationPrefsUpdatesPerDay, tc.want)
			}
		})
	}
}

// TestLoad_ProfileUpdatesPerDay (L-4): the UpdateProfile daily call cap defaults to 100, takes an override, and
// refuses a value that would lock every user out of editing their profile.
func TestLoad_ProfileUpdatesPerDay(t *testing.T) {
	tests := []struct {
		name    string
		env     map[string]string
		want    int64
		wantErr string
	}{
		{name: "default", want: 100},
		{name: "override", env: map[string]string{"PROFILE_UPDATES_PER_DAY": "25"}, want: 25},
		{name: "zero", env: map[string]string{"PROFILE_UPDATES_PER_DAY": "0"}, wantErr: "PROFILE_UPDATES_PER_DAY must be > 0"},
		{name: "negative", env: map[string]string{"PROFILE_UPDATES_PER_DAY": "-5"}, wantErr: "PROFILE_UPDATES_PER_DAY must be > 0"},
		{name: "unparsable", env: map[string]string{"PROFILE_UPDATES_PER_DAY": "lots"}, wantErr: "PROFILE_UPDATES_PER_DAY"},
	}
	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			clearEnv(t)
			for k, v := range tc.env {
				t.Setenv(k, v)
			}
			cfg, err := Load()
			if tc.wantErr != "" {
				if err == nil || !strings.Contains(err.Error(), tc.wantErr) {
					t.Fatalf("Load() error = %v, want containing %q", err, tc.wantErr)
				}
				return
			}
			if err != nil {
				t.Fatalf("Load() error = %v", err)
			}
			if cfg.RateLimit.ProfileUpdatesPerDay != tc.want {
				t.Errorf("ProfileUpdatesPerDay = %d, want %d", cfg.RateLimit.ProfileUpdatesPerDay, tc.want)
			}
		})
	}
}

// TestLoad_RemovedQuotaKeysIgnored: the in-memory daily call caps on lists and search (replaced by new keys), handle checks, account operations, devices,
// notification seen, suggestions, search, trends, poll votes and list and community mutations, and the old daily quotas on posts (now
// POSTS_DAILY_CAP, new key names so a stale old value is never picked up again), follows, uploads, exports, snapshot edits, blocks, likes,
// schedules, bookmarks, privacy toggles, list creates and adds, community joins and community posts were removed, and so were the Vision monthly
// cap and exhausted policy (every image is always screened; no value may switch screening off or change what is published). Their
// env vars may still be set on a running service until the Terraform change lands, so a value that used to fail startup
// (0, negative, unparseable) must now be ignored.
func TestLoad_RemovedQuotaKeysIgnored(t *testing.T) {
	for _, key := range []string{
		"QUOTA_POSTS_PER_DAY", "QUOTA_NEW_ACCOUNT_POSTS_PER_DAY", "QUOTA_FOLLOWS_PER_DAY", "QUOTA_NEW_ACCOUNT_FOLLOWS_PER_DAY",
		"QUOTA_MEDIA_PER_DAY", "QUOTA_NEW_ACCOUNT_MEDIA_PER_DAY", "QUOTA_EXPORTS_PER_DAY", "QUOTA_SNAPSHOT_EDITS_PER_DAY",
		"QUOTA_BLOCKS_PER_DAY", "QUOTA_NEW_ACCOUNT_BLOCKS_PER_DAY", "QUOTA_LIKES_PER_DAY", "QUOTA_NEW_ACCOUNT_LIKES_PER_DAY",
		"QUOTA_SCHEDULES_PER_DAY", "QUOTA_NEW_ACCOUNT_SCHEDULES_PER_DAY", "QUOTA_BOOKMARKS_PER_DAY", "QUOTA_NEW_ACCOUNT_BOOKMARKS_PER_DAY",
		"QUOTA_PRIVACY_TOGGLES_PER_DAY", "QUOTA_LIST_CREATES_PER_DAY", "QUOTA_NEW_ACCOUNT_LIST_CREATES_PER_DAY",
		"QUOTA_LIST_ADDS_PER_DAY", "QUOTA_NEW_ACCOUNT_LIST_ADDS_PER_DAY", "QUOTA_COMMUNITY_JOINS_PER_DAY",
		"QUOTA_NEW_ACCOUNT_COMMUNITY_JOINS_PER_DAY", "QUOTA_COMMUNITY_POSTS_PER_DAY", "QUOTA_NEW_ACCOUNT_COMMUNITY_POSTS_PER_DAY",
		"LIST_CALLS_PER_DAY", "CHECK_HANDLE_CALLS_PER_DAY", "ACCOUNT_OPS_CALLS_PER_DAY", "NOTIFICATION_DEVICES_CALLS_PER_DAY",
		"NOTIFICATION_SEEN_CALLS_PER_DAY", "SUGGESTIONS_CALLS_PER_DAY", "SEARCH_CALLS_PER_DAY", "TRENDS_CALLS_PER_DAY",
		"POLL_VOTES_PER_DAY", "POLL_VOTES_PER_DAY_NEW_ACCOUNT", "LIST_MUTATIONS_PER_DAY", "COMMUNITY_MUTATIONS_PER_DAY",
		// The Vision monthly cap and its exhausted policy: every image is now always screened.
		"VISION_MONTHLY_CAP", "VISION_EXHAUSTED_POLICY",
	} {
		for _, val := range []string{"0", "-1", "many", "reject", "unscreened_established", "allow_all"} {
			t.Run(key+"="+val, func(t *testing.T) {
				clearEnv(t)
				t.Setenv(key, val)
				if _, err := Load(); err != nil {
					t.Errorf("Load() error = %v, want the removed key ignored", err)
				}
			})
		}
	}
}

// TestLoad_BeaconQuickJoin: FEATURE_BEACON_QUICK_JOIN defaults off in every environment and parses an allowlist.
func TestLoad_BeaconQuickJoin(t *testing.T) {
	clearEnv(t)
	cfg, err := Load()
	if err != nil {
		t.Fatalf("Load() error = %v", err)
	}
	if cfg.FeatureBeaconQuickJoin.Name != "beacon_quick_join" || cfg.FeatureBeaconQuickJoin.Mode != flags.Off {
		t.Errorf("FeatureBeaconQuickJoin = %+v, want beacon_quick_join off", cfg.FeatureBeaconQuickJoin)
	}
	t.Setenv("FEATURE_BEACON_QUICK_JOIN", "allowlist")
	t.Setenv("FEATURE_BEACON_QUICK_JOIN_ALLOWLIST", "uid-a,uid-b")
	cfg, err = Load()
	if err != nil {
		t.Fatalf("Load() error = %v", err)
	}
	if cfg.FeatureBeaconQuickJoin.Mode != flags.Allowlist || len(cfg.FeatureBeaconQuickJoin.Allowlist) != 2 {
		t.Errorf("FeatureBeaconQuickJoin = %+v, want an allowlist of 2", cfg.FeatureBeaconQuickJoin)
	}
}

// TestLoad_PostViews (F1 post views): the flag defaults off, the public threshold defaults to 1000 and must be >= 1, and
// the RecordImpressions bucket and daily call cap have their defaults and refuse a zero cap.
func TestLoad_GroupReadPositions(t *testing.T) {
	for value, want := range map[string]bool{"false": false, "true": true, "1": true} {
		clearEnv(t)
		t.Setenv("GROUP_READ_POSITIONS", value)
		if cfg, err := Load(); err != nil || cfg.GroupReadPositions != want {
			t.Errorf("%q: %v, %v; want %v", value, cfg.GroupReadPositions, err, want)
		}
	}
	clearEnv(t)
	if cfg, err := Load(); err != nil || cfg.GroupReadPositions {
		t.Errorf("default: %v, %v; want off", cfg.GroupReadPositions, err)
	}
	t.Setenv("GROUP_READ_POSITIONS", "maybe")
	if _, err := Load(); err == nil {
		t.Error("an unknown value must be refused")
	}
}

func TestLoad_HotSocialCounterThreshold(t *testing.T) {
	for value, want := range map[string]int64{"": 0, "0": 0, "1000": 1000} {
		clearEnv(t)
		if value != "" {
			t.Setenv("HOT_SOCIAL_COUNTER_THRESHOLD", value)
		}
		if cfg, err := Load(); err != nil || cfg.HotSocialCounterThreshold != want {
			t.Errorf("%q: %d, %v; want %d", value, cfg.HotSocialCounterThreshold, err, want)
		}
	}
	for _, bad := range []string{"-1", "many"} {
		clearEnv(t)
		t.Setenv("HOT_SOCIAL_COUNTER_THRESHOLD", bad)
		if _, err := Load(); err == nil || !strings.Contains(err.Error(), "HOT_SOCIAL_COUNTER_THRESHOLD") {
			t.Errorf("%q: error = %v, want it refused by name", bad, err)
		}
	}
}

func TestLoad_HotCounterThreshold(t *testing.T) {
	clearEnv(t)
	cfg, err := Load()
	if err != nil {
		t.Fatalf("Load() error = %v", err)
	}
	if cfg.HotCounterThreshold != 0 {
		t.Errorf("HotCounterThreshold = %d, want 0 (off)", cfg.HotCounterThreshold)
	}
	for _, tc := range []struct {
		value   string
		want    int64
		wantErr string
	}{
		{"0", 0, ""},
		{"5000", 5000, ""},
		{"-1", 0, "HOT_COUNTER_THRESHOLD must be >= 0"},
		{"lots", 0, "HOT_COUNTER_THRESHOLD"},
	} {
		t.Run(tc.value, func(t *testing.T) {
			clearEnv(t)
			t.Setenv("HOT_COUNTER_THRESHOLD", tc.value)
			cfg, err := Load()
			if tc.wantErr != "" {
				if err == nil || !strings.Contains(err.Error(), tc.wantErr) {
					t.Fatalf("Load() error = %v, want %q", err, tc.wantErr)
				}
				return
			}
			if err != nil || cfg.HotCounterThreshold != tc.want {
				t.Fatalf("Load() = %d, %v; want %d", cfg.HotCounterThreshold, err, tc.want)
			}
		})
	}
}

func TestLoad_Location(t *testing.T) {
	clearEnv(t)
	cfg, err := Load()
	if err != nil {
		t.Fatalf("Load() error = %v", err)
	}
	if cfg.FeatureLocation.Mode != flags.Off || cfg.FeatureLocation.Name != "location" {
		t.Errorf("FeatureLocation = %+v, want off with wire name location", cfg.FeatureLocation)
	}
	for _, tc := range []struct {
		mode, list, percent string
		want                flags.Mode
	}{
		{"off", "", "", flags.Off},
		{"allowlist", "uid-a,uid-b", "", flags.Allowlist},
		{"percent", "", "10", flags.Percent},
		{"on", "", "", flags.On},
	} {
		t.Run(tc.mode, func(t *testing.T) {
			clearEnv(t)
			t.Setenv("FEATURE_LOCATION", tc.mode)
			t.Setenv("FEATURE_LOCATION_ALLOWLIST", tc.list)
			t.Setenv("FEATURE_LOCATION_PERCENT", tc.percent)
			cfg, err := Load()
			if err != nil {
				t.Fatalf("Load() error = %v", err)
			}
			if cfg.FeatureLocation.Mode != tc.want {
				t.Errorf("FeatureLocation.Mode = %q, want %q", cfg.FeatureLocation.Mode, tc.want)
			}
		})
	}
	clearEnv(t)
	t.Setenv("FEATURE_LOCATION", "sometimes")
	if _, err := Load(); err == nil {
		t.Fatal("Load() with FEATURE_LOCATION=sometimes: want error")
	}
}

func TestLoad_PublicIDs(t *testing.T) {
	clearEnv(t)
	cfg, err := Load()
	if err != nil {
		t.Fatalf("Load() error = %v", err)
	}
	if cfg.FeaturePublicIDs.Mode != flags.Off || cfg.FeaturePublicIDs.Name != "public_ids" {
		t.Errorf("FeaturePublicIDs = %+v, want off with wire name public_ids", cfg.FeaturePublicIDs)
	}
	for _, tc := range []struct {
		mode, list, percent string
		want                flags.Mode
	}{
		{"off", "", "", flags.Off},
		{"allowlist", "uid-a,uid-b", "", flags.Allowlist},
		{"percent", "", "10", flags.Percent},
		{"on", "", "", flags.On},
	} {
		t.Run(tc.mode, func(t *testing.T) {
			clearEnv(t)
			t.Setenv("FEATURE_PUBLIC_IDS", tc.mode)
			t.Setenv("FEATURE_PUBLIC_IDS_ALLOWLIST", tc.list)
			t.Setenv("FEATURE_PUBLIC_IDS_PERCENT", tc.percent)
			cfg, err := Load()
			if err != nil {
				t.Fatalf("Load() error = %v", err)
			}
			if cfg.FeaturePublicIDs.Mode != tc.want {
				t.Errorf("FeaturePublicIDs.Mode = %q, want %q", cfg.FeaturePublicIDs.Mode, tc.want)
			}
		})
	}
	clearEnv(t)
	t.Setenv("FEATURE_PUBLIC_IDS", "sometimes")
	if _, err := Load(); err == nil {
		t.Fatal("Load() with FEATURE_PUBLIC_IDS=sometimes: want error")
	}
}

func TestLoad_PostViews(t *testing.T) {
	clearEnv(t)
	cfg, err := Load()
	if err != nil {
		t.Fatalf("Load() error = %v", err)
	}
	if cfg.FeaturePostViews.Mode != flags.Off || cfg.FeaturePostViews.Name != "post_views" {
		t.Errorf("FeaturePostViews = %+v, want off with wire name post_views", cfg.FeaturePostViews)
	}
	if cfg.PostViewsPublicThreshold != 1000 {
		t.Errorf("PostViewsPublicThreshold = %d, want 1000", cfg.PostViewsPublicThreshold)
	}
	if cfg.RateLimit.ImpressionsPerUserPerMinute != 6 || cfg.RateLimit.ImpressionsRecordedPerDay != 500 {
		t.Errorf("impressions limits = %d/min, %d/day, want 6 and 500", cfg.RateLimit.ImpressionsPerUserPerMinute, cfg.RateLimit.ImpressionsRecordedPerDay)
	}
	for _, tc := range []struct {
		name, key, value, wantErr string
	}{
		{"threshold zero", "POST_VIEWS_PUBLIC_THRESHOLD", "0", "POST_VIEWS_PUBLIC_THRESHOLD must be >= 1"},
		{"threshold negative", "POST_VIEWS_PUBLIC_THRESHOLD", "-5", "POST_VIEWS_PUBLIC_THRESHOLD must be >= 1"},
		{"daily cap zero", "IMPRESSIONS_RECORDED_PER_DAY", "0", "IMPRESSIONS_RECORDED_PER_DAY must be > 0"},
	} {
		t.Run(tc.name, func(t *testing.T) {
			clearEnv(t)
			t.Setenv(tc.key, tc.value)
			if _, err := Load(); err == nil || !strings.Contains(err.Error(), tc.wantErr) {
				t.Fatalf("Load() error = %v, want %q", err, tc.wantErr)
			}
		})
	}
	clearEnv(t)
	t.Setenv("POST_VIEWS_PUBLIC_THRESHOLD", "25")
	t.Setenv("FEATURE_POST_VIEWS", "on")
	cfg, err = Load()
	if err != nil {
		t.Fatalf("Load() error = %v", err)
	}
	if cfg.PostViewsPublicThreshold != 25 || cfg.FeaturePostViews.Mode != flags.On {
		t.Errorf("override: threshold %d mode %q, want 25 and on", cfg.PostViewsPublicThreshold, cfg.FeaturePostViews.Mode)
	}
}

// TestLoad_PostsDailyCap: the CreatePost daily cap defaults to 300 and 50 for new accounts, reads its own keys (not the
// removed QUOTA_*POSTS* ones), and refuses a new-account tier above the normal one or a value of 0 or below.
func TestLoad_PostsDailyCap(t *testing.T) {
	clearEnv(t)
	cfg, err := Load()
	if err != nil {
		t.Fatalf("Load() error = %v", err)
	}
	if cfg.Quota.PostsPerDay != 300 || cfg.Quota.NewAccountPostsPerDay != 50 {
		t.Errorf("defaults = %d / %d, want 300 / 50", cfg.Quota.PostsPerDay, cfg.Quota.NewAccountPostsPerDay)
	}

	clearEnv(t)
	t.Setenv("QUOTA_POSTS_PER_DAY", "100")
	t.Setenv("QUOTA_NEW_ACCOUNT_POSTS_PER_DAY", "20")
	t.Setenv("POSTS_DAILY_CAP", "500")
	t.Setenv("POSTS_DAILY_CAP_NEW_ACCOUNT", "60")
	if cfg, err = Load(); err != nil {
		t.Fatalf("Load() error = %v", err)
	}
	if cfg.Quota.PostsPerDay != 500 || cfg.Quota.NewAccountPostsPerDay != 60 {
		t.Errorf("set = %d / %d, want 500 / 60 (old keys ignored)", cfg.Quota.PostsPerDay, cfg.Quota.NewAccountPostsPerDay)
	}

	for _, bad := range []map[string]string{
		{"POSTS_DAILY_CAP": "40"}, // under the new-account default of 50
		{"POSTS_DAILY_CAP": "0"},
		{"POSTS_DAILY_CAP_NEW_ACCOUNT": "-1"},
		{"POSTS_DAILY_CAP": "many"},
	} {
		clearEnv(t)
		for k, v := range bad {
			t.Setenv(k, v)
		}
		if _, err := Load(); err == nil {
			t.Errorf("Load() with %v: want an error", bad)
		}
	}
}

// testCursorKey has the shape of the generated secret: 64 letters and digits.
var testCursorKey = strings.Repeat("k3Y9", 16)

func TestEnvironmentResolution(t *testing.T) {
	for _, tc := range []struct{ name, env, project, key, wantError string }{
		{"absent", "", "", "", ""},
		{"invalid", "Dev", "", "", "config: invalid ENV \"Dev\" (want local|dev|prod)"},
		{"missing project", "dev", "", "", "config: one of FIREBASE_PROJECT_ID, GOOGLE_CLOUD_PROJECT, GCP_PROJECT_ID or GCP_PROJECT is required in env \"dev\""},
		{"missing key", "dev", "demo", "", "config: CURSOR_HMAC_KEY is required in env \"dev\" (Secret Manager secret \"cursor-hmac-key\" wired to this env var)"},
		{"short key", "dev", "demo", strings.Repeat("k", 31), "config: CURSOR_HMAC_KEY in env \"dev\" must be at least 32 bytes with no whitespace, and not the local placeholder"},
		{"key with a trailing newline", "prod", "demo", testCursorKey + "\n", "config: CURSOR_HMAC_KEY in env \"prod\" must be at least 32 bytes with no whitespace, and not the local placeholder"},
		{"local placeholder key", "prod", "demo", localCursorKey, "config: CURSOR_HMAC_KEY in env \"prod\" must be at least 32 bytes with no whitespace, and not the local placeholder"},
		{"dev", "dev", "demo", testCursorKey, ""},
	} {
		t.Run(tc.name, func(t *testing.T) {
			clearEnv(t)
			t.Setenv("ENV", tc.env)
			t.Setenv("GOOGLE_CLOUD_PROJECT", tc.project)
			t.Setenv("CURSOR_HMAC_KEY", tc.key)
			t.Setenv("INTERNAL_OIDC_AUDIENCE", "https://api.example")
			t.Setenv("INTERNAL_OIDC_ALLOWED_EMAILS", "service@example.com")
			cfg, err := Load()
			if tc.wantError != "" {
				if err == nil || err.Error() != tc.wantError {
					t.Fatalf("unexpected error: %v", err)
				}
				return
			}
			if err != nil {
				t.Fatal(err)
			}
			if tc.env == "" {
				if cfg.Env != "local" || cfg.AppCheck != AppCheckMonitor {
					t.Fatal("local defaults changed")
				}
			} else if cfg.Env != "dev" || cfg.ProjectID != tc.project || string(cfg.CursorHMACKey) != tc.key || cfg.AppCheck != AppCheckEnforce || cfg.Degraded != DegradedOff || cfg.InternalOIDCAudience != "https://api.example" {
				t.Fatal("resolved dev settings changed")
			}
		})
	}
}
