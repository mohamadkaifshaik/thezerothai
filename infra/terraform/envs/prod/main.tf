locals {
  env          = "prod"
  service_name = "api"
  labels = {
    env         = "prod"
    cost-center = "stage0"
  }

  # Deterministic Cloud Run v2 URL, computed from the project number instead
  # of read from `module.cloud_run_api.url` — that output only exists after
  # the service is created, and this same value has to be fed back INTO the
  # cloud_run_api module as INTERNAL_OIDC_AUDIENCE, which would otherwise be
  # a dependency cycle (a module's input can't depend on its own output).
  # Also used as the pubsub/scheduler OIDC audience so all three agree
  # byte-for-byte without any module depending on cloud_run_api's output.
  api_url = "https://${local.service_name}-${data.google_project.this.number}.${var.region}.run.app"

  # Same deterministic form for the private media-screen service: the API's MEDIA_SCREEN_URL and its ID token audience.
  media_screen_url = "https://media-screen-${data.google_project.this.number}.${var.region}.run.app"
}

data "google_project" "this" {
  project_id = var.project_id
}

module "project_services" {
  source     = "../../modules/project-services"
  project_id = var.project_id
}

// Cloud Vision consumer-quota caps (security review of PR #449, M-A): a stolen CI plan token must not be able to bill
// the Vision API at the 1,800 requests/minute default. Sized from the app's peak; no fixed cost. See the module header.
module "vision_quota" {
  source     = "../../modules/vision-quota"
  project_id = var.project_id

  depends_on = [module.project_services]
}

module "iam" {
  source          = "../../modules/iam"
  project_id      = var.project_id
  billing_account = var.billing_account
  env             = local.env
  github_repo     = var.github_repo

  # The state bucket is in this project, so its read access for the plan account is managed here, limited to prod's own prefix. Dev's
  # account needs the same binding by hand (modules/iam, "Read access to remote state").
  tfstate_bucket = var.tfstate_bucket

  # ci_deploy_can_move_ar_tags is intentionally left at its default (false): prod's ci-deploy does not move AR tags (promote-prod only
  # reads them, release-prod only creates new ones) and must not be able to delete the v* release tags.

  # prod deploys ONLY from version tags
  # (tag v* -> --no-traffic --tag candidate -> smoke -> VERDICT: GO -> founder dispatches promote-prod 10% then 100%).
  deploy_ref_condition   = "assertion.ref.startsWith('refs/tags/v')"
  deploy_ref_description = "version tags only (refs/tags/v*)"

  # M6: pin the deploy WIF token to the exact release/promote workflow files (a
  # modified/forked copy on some other ref can't mint a usable token even if
  # it satisfies repository+ref) and to the `prod` GitHub Environment both
  # workflows declare on every job that needs GCP credentials.
  #
  # Free-plan trust model (GitHub Free, private repo, single collaborator):
  # there are no required reviewers and no tag rulesets available, so the
  # `prod` Environment's deployment policy (tags matching `v*` only) plus
  # this WIF pin are the whole machine-enforced boundary — the human gate is
  # the founder running promote-prod.yml deliberately, plus the
  # production-reviewer `VERDICT: GO` file check inside that workflow.
  # Revisit with GitHub Pro/Team
  # (required reviewers, tag rulesets) via an ADR if collaborators are added.
  deploy_extra_conditions = [
    "assertion.job_workflow_ref.startsWith('${var.github_repo}/.github/workflows/release-prod.yml@refs/tags/v') || assertion.job_workflow_ref.startsWith('${var.github_repo}/.github/workflows/promote-prod.yml@refs/tags/v')",
    "assertion.environment == 'prod'",
  ]

  depends_on = [module.project_services]
}

module "artifact_registry" {
  source        = "../../modules/artifact-registry"
  project_id    = var.project_id
  region        = var.region
  repository_id = "api"
  env           = local.env
  labels        = merge(local.labels, { module = "artifact-registry" })

  depends_on = [module.project_services]
}

module "firestore" {
  source     = "../../modules/firestore"
  project_id = var.project_id
  location   = var.firestore_location # PERMANENT — see variables.tf warning; confirm before apply

  point_in_time_recovery_enablement = "POINT_IN_TIME_RECOVERY_ENABLED"
  weekly_backup_enabled             = true # Weekly, 14-day retention (founder-approved 2026-09-27)

  depends_on = [module.project_services]
}

module "media_buckets" {
  source                        = "../../modules/media-buckets"
  project_id                    = var.project_id
  region                        = var.media_bucket_region
  runtime_service_account_email = module.iam.runtime_service_account_email
  cors_origins                  = var.cors_origins
  labels                        = merge(local.labels, { module = "media-buckets" })

  depends_on = [module.project_services]
}

# Open-source models for speech to text on the device; filled by scripts/asr/publish-models.sh.
module "speech_models" {
  source       = "../../modules/speech-models"
  project_id   = var.project_id
  region       = var.media_bucket_region
  cors_origins = var.cors_origins
  labels       = merge(local.labels, { module = "speech-models" })

  depends_on = [module.project_services]
}

module "secrets" {
  source                        = "../../modules/secrets"
  project_id                    = var.project_id
  runtime_service_account_email = module.iam.runtime_service_account_email
  secret_ids                    = var.billing_secret_ids # import_billing_secrets.tf
  # cursor-hmac-key: pure random HMAC signing material (cursors) —
  # Terraform generates and seeds it; nothing to set manually. Prod gets its
  # own independent secret/value from dev's (separate module instance).
  generated_secret_ids = ["cursor-hmac-key"]
  labels               = merge(local.labels, { module = "secrets" })

  depends_on = [module.project_services]
}

// Graph slice. Names and defaults mirror backend/pkg/platform/config/config.go and
// backend/pkg/platform/flags; caps are code, so a change here needs a cost note in the PR.
// FEATURE_GRAPH: off | allowlist | percent | on. The rollout (allowlist -> percent -> on) is driven by
// changing var.feature_graph* here, not by ad-hoc `gcloud run services update`, so state never drifts.
locals {
  graph_env_vars = [
    { name = "FEATURE_GRAPH", value = var.feature_graph },
    { name = "FEATURE_GRAPH_ALLOWLIST", value = var.feature_graph_allowlist },
    { name = "FEATURE_GRAPH_PERCENT", value = tostring(var.feature_graph_percent) },
    { name = "GRAPH_MUTATIONS_PER_DAY", value = "500" },
    { name = "RATE_LIMIT_GRAPH_FOLLOW_PER_MIN", value = "30" },
    { name = "RATE_LIMIT_GRAPH_BLOCK_PER_MIN", value = "20" },
    { name = "RATE_LIMIT_GRAPH_LIST_PER_MIN", value = "20" },
    { name = "RATE_LIMIT_CHECK_HANDLE_PER_MIN", value = "20" },
    # Accounts audit P2-7: CreateProfile + ChangeHandle bucket. Must match the config.go default; config.Load rejects a value <= 0.
    { name = "RATE_LIMIT_HANDLE_WRITE_PER_MIN", value = "5" },
    # Premium audit P2-3: BillingService bucket. Must match the config.go default; config.Load rejects a value <= 0.
    { name = "RATE_LIMIT_BILLING_PER_MIN", value = "12" },
    # The abuse-sensitive daily caps count across instances (apiserver/shared_caps.go): 1 read and up to 2 writes per
    # call of those RPCs. Needs the sharedDailyCaps TTL policy (modules/firestore), which the same apply creates.
    { name = "RATE_LIMIT_SHARED_DAILY_CAPS", value = "true" },
  ]
}

// Posts + timeline slice. Names and defaults mirror backend/pkg/platform/config/config.go;
// caps are code, so a change here needs a cost note in the PR. FEATURE_POSTS is set explicitly in both envs so the
// environment does not depend on the code default (on in dev/local, off in prod). The rollout (off -> allowlist ->
// percent -> on) is driven by var.feature_posts*, not by ad-hoc `gcloud run services update`.
locals {
  posts_env_vars = [
    { name = "FEATURE_POSTS", value = var.feature_posts },
    { name = "FEATURE_POSTS_ALLOWLIST", value = var.feature_posts_allowlist },
    { name = "FEATURE_POSTS_PERCENT", value = tostring(var.feature_posts_percent) },
    { name = "TIMELINE_SETTLE_WINDOW", value = "15s" }, # validated >= 15s at startup (3 x the 5 s CreatePost deadline)
    { name = "TIMELINE_TOKEN_TTL", value = "720h" },
    { name = "CACHE_POSTS_ENTRIES", value = "40000" },
    { name = "CACHE_AUTHOR_RECENT_ENTRIES", value = "2000" },
    { name = "RATE_LIMIT_TIMELINE_PER_MIN", value = "15" },
    { name = "HOT_COUNTER_THRESHOLD", value = "50" },
    { name = "HOT_SOCIAL_COUNTER_THRESHOLD", value = "0" }, # off until dev has run it; 1000 turns it on (docs/runbooks/hot-social-counters.md)
    { name = "GROUP_READ_POSITIONS", value = "false" },     # a read of a group chat writes the reader's own document (messaging/groups_read_marks.go)
    { name = "RATE_LIMIT_USER_TIMELINE_PER_MIN", value = "30" },
    { name = "RATE_LIMIT_POST_CREATE_PER_MIN", value = "10" },
    { name = "RATE_LIMIT_POST_DELETE_PER_MIN", value = "20" },
    { name = "RATE_LIMIT_MEDIA_FINALIZE_PER_MIN", value = "10" },     # FinalizeUpload's own bucket (W6-40, ADR-0029 Amendment 1 A5.5); config.go default
    { name = "MEDIA_MAX_SCREEN_RETRIES", value = "5" },               # Security review L-5: claimed screening attempts with no valid assessment; config/composer.go default, startup range 0..10
    { name = "MEDIA_VISION_UNITS_PER_DAY", value = "30" },            # per-uid Vision units per IST day, per instance (~180 at prod's max 6, as 60 was at 3); config/composer.go default, startup range 2..200
    { name = "MEDIA_VISION_UNITS_PER_DAY_NEW_ACCOUNT", value = "6" }, # the same for accounts inside the new-account window (~36 at max 6); config/composer.go default, startup range 2..60
    { name = "MEDIA_VISION_UNITS_PER_MONTH", value = "900" },         # project-wide Vision units per UTC month, all instances (audit H1); under the 1,000 free units with room for a minute of lag; 0 = off; config/composer.go default, startup range 0..1000000
    { name = "POLL_VOTE_CHANGES_MAX", value = "5" },                  # vote changes per voter per poll (ADR-0029 Amendment 1 A2.2; security review L-3); 0 = votes final again (kill switch); config/composer.go default, startup range 0..20
  ]
}

// Account lifecycle slice. Names and defaults mirror backend/pkg/platform/config/config.go; caps are
// code, so a change here needs a cost note in the PR. FEATURE_ACCOUNT_LIFECYCLE is set explicitly in both envs
// (dev on, prod off) and rolled out via var.feature_account_lifecycle*. It gates exports only: account deletion is
// always on (store and privacy-law requirement), whatever this flag says. EXPORT_RETENTION must equal the exports
// bucket lifecycle age (7 days) in modules/media-buckets.
locals {
  account_lifecycle_env_vars = [
    { name = "FEATURE_ACCOUNT_LIFECYCLE", value = var.feature_account_lifecycle },
    { name = "FEATURE_ACCOUNT_LIFECYCLE_ALLOWLIST", value = var.feature_account_lifecycle_allowlist },
    { name = "FEATURE_ACCOUNT_LIFECYCLE_PERCENT", value = tostring(var.feature_account_lifecycle_percent) },
    { name = "EXPORT_BUCKET", value = module.media_buckets.exports_bucket_name },
    { name = "CHAT_MEDIA_BUCKET", value = module.media_buckets.chat_media_bucket_name },
    { name = "EXPORT_URL_TTL", value = "15m" },
    { name = "EXPORT_RETENTION", value = "168h" },
    { name = "ACCOUNT_DELETE_REAUTH_MAX_AGE", value = "5m" },
    { name = "JOBS_TOPIC", value = "jobs" },
  ]
}

// Reports and moderation. FEATURE_REPORTS is off in both envs until the founder ramps it
// (var.feature_reports*); no code path or apply turns it on. Quotas mirror backend/pkg/platform/config/config.go.
locals {
  reports_env_vars = [
    { name = "FEATURE_REPORTS", value = var.feature_reports },
    { name = "FEATURE_REPORTS_ALLOWLIST", value = var.feature_reports_allowlist },
    { name = "FEATURE_REPORTS_PERCENT", value = tostring(var.feature_reports_percent) },
    // The moderation removal log read on since_token refreshes. Off = no log reads and no feed reset.
    { name = "FEATURE_REMOVED_IDS", value = var.feature_removed_ids },
    { name = "FEATURE_REMOVED_IDS_ALLOWLIST", value = var.feature_removed_ids_allowlist },
    { name = "FEATURE_REMOVED_IDS_PERCENT", value = tostring(var.feature_removed_ids_percent) },
    // Search and trends. Default off; dev ceiling allowlist 6, no prod raise.
    { name = "FEATURE_SEARCH", value = var.feature_search },
    { name = "FEATURE_SEARCH_ALLOWLIST", value = var.feature_search_allowlist },
    { name = "FEATURE_SEARCH_PERCENT", value = tostring(var.feature_search_percent) },
    { name = "FEATURE_TRENDS", value = var.feature_trends },
    { name = "FEATURE_TRENDS_ALLOWLIST", value = var.feature_trends_allowlist },
    { name = "FEATURE_TRENDS_PERCENT", value = tostring(var.feature_trends_percent) },
    { name = "FEATURE_TRENDING_MEDIA", value = var.feature_trending_media },
    { name = "FEATURE_TRENDING_MEDIA_ALLOWLIST", value = var.feature_trending_media_allowlist },
    { name = "FEATURE_TRENDING_MEDIA_PERCENT", value = tostring(var.feature_trending_media_percent) },
    { name = "FEATURE_TRENDING_POSTS", value = var.feature_trending_posts },
    { name = "FEATURE_TRENDING_POSTS_ALLOWLIST", value = var.feature_trending_posts_allowlist },
    { name = "FEATURE_TRENDING_POSTS_PERCENT", value = tostring(var.feature_trending_posts_percent) },
    { name = "FEATURE_EXPLORE_FEED", value = var.feature_explore_feed },
    { name = "FEATURE_EXPLORE_FEED_ALLOWLIST", value = var.feature_explore_feed_allowlist },
    { name = "FEATURE_EXPLORE_FEED_PERCENT", value = tostring(var.feature_explore_feed_percent) },
    // Hosting rewrites /post, /profile, /communities, /articles, /plans and /rankings links to the API (firebase.json): while
    // this is off every one of them answers a 404 page instead of the app.
    { name = "FEATURE_WEB_PREVIEW", value = var.feature_web_preview },
    { name = "FEATURE_WEB_PREVIEW_ALLOWLIST", value = var.feature_web_preview_allowlist },
    { name = "FEATURE_WEB_PREVIEW_PERCENT", value = tostring(var.feature_web_preview_percent) },
    { name = "FEATURE_PUBLIC_IDS", value = var.feature_public_ids },
    { name = "FEATURE_PUBLIC_IDS_ALLOWLIST", value = var.feature_public_ids_allowlist },
    { name = "FEATURE_PUBLIC_IDS_PERCENT", value = tostring(var.feature_public_ids_percent) },
    // Regional rankings (RankingService). Off until the founder ramps it, after the dev checklist in
    // docs/runbooks/rankings-release.md. The rollup rides the hourly trends-refresh tick, so no new Scheduler job.
    { name = "FEATURE_RANKINGS", value = var.feature_rankings },
    { name = "FEATURE_RANKINGS_ALLOWLIST", value = var.feature_rankings_allowlist },
    { name = "FEATURE_RANKINGS_PERCENT", value = tostring(var.feature_rankings_percent) },
    // Tags that never trend, applied at serve time and by the sweep. Operators hide a tag
    // at once with `opsctl trends hide`; this list is the deploy-time floor. Comma-separated tag bodies, no leading #.
    { name = "TRENDS_MIN_AUTHORS", value = tostring(var.trends_min_authors) },
    { name = "TRENDS_MAX_POSTS_PER_AUTHOR", value = tostring(var.trends_max_posts_per_author) },
    { name = "TRENDS_MIN_INTERVAL", value = var.trends_min_interval },
    { name = "TRENDS_MIN_ACCOUNT_AGE", value = var.trends_min_account_age },
    { name = "TRENDS_DENYLIST", value = var.trends_denylist },
    // Polls, drafts (client only) and GIF. Default off; dev ceiling allowlist 6, no prod raise.
    { name = "FEATURE_POLLS", value = var.feature_polls },
    { name = "FEATURE_POLLS_ALLOWLIST", value = var.feature_polls_allowlist },
    { name = "FEATURE_POLLS_PERCENT", value = tostring(var.feature_polls_percent) },
    { name = "FEATURE_DRAFTS", value = var.feature_drafts },
    { name = "FEATURE_DRAFTS_ALLOWLIST", value = var.feature_drafts_allowlist },
    { name = "FEATURE_DRAFTS_PERCENT", value = tostring(var.feature_drafts_percent) },
    { name = "FEATURE_GIF", value = var.feature_gif },
    { name = "FEATURE_GIF_ALLOWLIST", value = var.feature_gif_allowlist },
    { name = "FEATURE_GIF_PERCENT", value = tostring(var.feature_gif_percent) },
    { name = "QUOTA_REPORTS_PER_DAY", value = "20" },
    { name = "QUOTA_NEW_ACCOUNT_REPORTS_PER_DAY", value = "5" },
  ]
}

// Notifications slice. FEATURE_NOTIFICATIONS is off in every environment until the founder rolls it
// out via var.feature_notifications*. No new resource: the topic, push subscription and DLQ already exist in
// modules/pubsub and the runtime SA's publish binding is in runtime_publisher_topics.
locals {
  notifications_env_vars = [
    { name = "FEATURE_NOTIFICATIONS", value = var.feature_notifications },
    { name = "FEATURE_NOTIFICATIONS_ALLOWLIST", value = var.feature_notifications_allowlist },
    { name = "FEATURE_NOTIFICATIONS_PERCENT", value = tostring(var.feature_notifications_percent) },
    { name = "NOTIFICATIONS_TOPIC", value = "notifications-fanout" },
    { name = "NOTIFICATIONS_DELIVERY", value = "pubsub" },
    # ListNotifications' own per-user bucket (it used to fall back to the 60/min default). Must match the config.go default.
    { name = "RATE_LIMIT_NOTIFICATIONS_LIST_PER_MIN", value = "30" },
    # GetMe's own per-user bucket (it used to share the 60/min default). Must match the config.go default.
    { name = "RATE_LIMIT_GET_ME_PER_MIN", value = "60" },
    { name = "RATE_LIMIT_CREATOR_INSIGHTS_PER_MIN", value = "10" },
  ]
}

// Media, engagement, replies and profile snapshot. All four flags are off in every
// environment until the founder ramps them via var.feature_*; nothing here turns one on. The non-flag values below
// are the config.go defaults written out so they are reviewed as code (caps are code); changing one needs a cost note.
// vision.googleapis.com is already enabled in modules/project-services.
locals {
  media_engagement_env_vars = [
    { name = "FEATURE_MEDIA", value = var.feature_media },
    { name = "FEATURE_MEDIA_ALLOWLIST", value = var.feature_media_allowlist },
    { name = "FEATURE_MEDIA_PERCENT", value = tostring(var.feature_media_percent) },
    { name = "VISION_SCREEN_THUMB", value = "true" },
    { name = "MEDIA_PUBLIC_BASE_URL", value = "https://storage.googleapis.com/${module.media_buckets.media_bucket_name}" },
    { name = "FEATURE_ENGAGEMENT", value = var.feature_engagement },
    { name = "FEATURE_ENGAGEMENT_ALLOWLIST", value = var.feature_engagement_allowlist },
    { name = "FEATURE_ENGAGEMENT_PERCENT", value = tostring(var.feature_engagement_percent) },
    { name = "FEATURE_QUOTES", value = var.feature_quotes },
    { name = "FEATURE_QUOTES_ALLOWLIST", value = var.feature_quotes_allowlist },
    { name = "FEATURE_QUOTES_PERCENT", value = tostring(var.feature_quotes_percent) },
    { name = "FEATURE_BOOKMARKS", value = var.feature_bookmarks },
    { name = "FEATURE_BOOKMARKS_ALLOWLIST", value = var.feature_bookmarks_allowlist },
    { name = "FEATURE_BOOKMARKS_PERCENT", value = tostring(var.feature_bookmarks_percent) },
    { name = "FEATURE_MESSAGING", value = var.feature_messaging },
    { name = "FEATURE_MESSAGING_ALLOWLIST", value = var.feature_messaging_allowlist },
    { name = "FEATURE_MESSAGING_PERCENT", value = tostring(var.feature_messaging_percent) },
    # The messaging limits as explicit config (rule 11), each equal to its backend/pkg/platform/config default, as in envs/dev. Inert
    # while FEATURE_MESSAGING is off (prod's flag stays off; nothing here is applied until the held prod apply, step 1.2 of the credit plan).
    { name = "RATE_LIMIT_MESSAGES_SEND_PER_MIN", value = "20" },
    { name = "RATE_LIMIT_MESSAGES_READ_PER_MIN", value = "30" },
    { name = "MESSAGES_SENDS_PER_DAY", value = "300" },
    { name = "MESSAGES_NEW_ACCOUNT_SENDS_PER_DAY", value = "50" },
    # Security review M-1: MarkConversationRead's own daily cap (limit_name messages_mark_read_daily) and one cap shared by
    # AcceptMessageRequest + DeleteConversation (limit_name messages_mutation_daily). Must match the config.go defaults (500 and 500).
    { name = "MESSAGES_MARK_READ_PER_DAY", value = "500" },
    { name = "MESSAGES_MUTATIONS_PER_DAY", value = "500" },
    # Encrypted control messages (receipts, edits, unsends, reactions, timers): their own cap, limit_name messages_control_daily.
    { name = "MESSAGES_CONTROL_PER_DAY", value = "1000" },
    { name = "QUOTA_DM_NEW_CONVERSATIONS_PER_DAY", value = "20" },
    { name = "QUOTA_NEW_ACCOUNT_DM_NEW_CONVERSATIONS_PER_DAY", value = "5" },
    { name = "MESSAGES_REQUEST_MAX_UNANSWERED", value = "3" },
    { name = "MESSAGES_PUSHES_PER_RECIPIENT_PER_HOUR", value = "200" },
    { name = "CACHE_MESSAGING_CONVERSATION_ENTRIES", value = "5000" },
    # FEATURE_LISTS and the list limits as explicit config (rule 11), each equal to its backend/pkg/platform/config
    # default. Inert while FEATURE_LISTS is off. Nothing here is applied by the build ticket (plans a targeted dev apply; prod waits for
    # the held prod apply, step 1.2 of the credit plan).
    { name = "FEATURE_LISTS", value = var.feature_lists },
    { name = "FEATURE_LISTS_ALLOWLIST", value = var.feature_lists_allowlist },
    { name = "FEATURE_LISTS_PERCENT", value = tostring(var.feature_lists_percent) },
    { name = "LISTS_MAX_PER_USER", value = "20" },
    { name = "LIST_MAX_MEMBERS", value = "150" },
    { name = "HOME_TABS_MAX_PINNED", value = "5" },
    { name = "RATE_LIMIT_LISTS_WRITE_PER_MIN", value = "30" },
    { name = "RATE_LIMIT_LISTS_READ_PER_MIN", value = "30" },
    { name = "RATE_LIMIT_LIST_TIMELINE_PER_MIN", value = "12" },
    { name = "CACHE_LISTS_ENTRIES", value = "2000" },
    # FEATURE_COMMUNITIES, COMMUNITY_CREATORS and the community limits as explicit config (rule 11), each equal to
    # its backend/pkg/platform/config default. Inert while FEATURE_COMMUNITIES is off. Nothing here is applied by the build ticket (plans the
    # targeted dev apply with an allowlist of 3; prod waits for the held prod apply).
    { name = "FEATURE_COMMUNITIES", value = var.feature_communities },
    { name = "FEATURE_COMMUNITIES_ALLOWLIST", value = var.feature_communities_allowlist },
    { name = "FEATURE_COMMUNITIES_PERCENT", value = tostring(var.feature_communities_percent) },
    { name = "COMMUNITY_CREATORS", value = var.community_creators },
    { name = "COMMUNITY_CREATION", value = var.community_creation },
    { name = "COMMUNITY_CREATE_MIN_ACCOUNT_AGE", value = "168h" },
    { name = "COMMUNITIES_MAX_OWNED", value = "2" },
    { name = "COMMUNITIES_MAX_JOINED", value = "50" },
    { name = "COMMUNITY_MAX_MODERATORS", value = "10" },
    { name = "COMMUNITY_MAX_RULES", value = "10" },
    { name = "COMMUNITY_RECENT_REMOVALS_MAX", value = "50" },
    { name = "COMMUNITY_MODLOG_MAX", value = "100" },
    { name = "COMMUNITY_MOD_ACTIONS_PER_DAY", value = "200" },
    { name = "COMMUNITY_POSTS_PER_COMMUNITY_PER_DAY", value = "20" },
    { name = "RATE_LIMIT_COMMUNITIES_WRITE_PER_MIN", value = "20" },
    { name = "RATE_LIMIT_COMMUNITIES_READ_PER_MIN", value = "30" },
    { name = "RATE_LIMIT_COMMUNITY_TIMELINE_PER_MIN", value = "12" },
    { name = "CACHE_COMMUNITIES_ENTRIES", value = "200" },
    { name = "CACHE_COMMUNITY_FEED_ENTRIES", value = "100" },
    { name = "CACHE_COMMUNITY_MEMBERS_ENTRIES", value = "5000" },
    # FEATURE_BEACONS and the beacon limits as explicit config (rule 11), each equal to its backend/pkg/platform/config
    # default. Inert while FEATURE_BEACONS is off; the prod ceiling in scripts/promotion/flag-ceiling.json is off.
    { name = "FEATURE_BEACONS", value = var.feature_beacons },
    { name = "FEATURE_BEACONS_ALLOWLIST", value = var.feature_beacons_allowlist },
    { name = "FEATURE_BEACONS_PERCENT", value = tostring(var.feature_beacons_percent) },
    { name = "BEACONS_MAX_OPEN_PER_USER", value = "5" },
    { name = "BEACONS_MAX_PENDING_REQUESTS", value = "10" },
    { name = "BEACONS_MAX_OPEN_SPOTS", value = "20" },
    { name = "RATE_LIMIT_BEACONS_WRITE_PER_MIN", value = "10" },
    { name = "RATE_LIMIT_BEACONS_ACTION_PER_MIN", value = "20" },
    { name = "RATE_LIMIT_BEACONS_READ_PER_MIN", value = "30" },
    { name = "BEACONS_CREATED_PER_DAY", value = "10" },
    { name = "BEACONS_CANCELLED_PER_DAY", value = "20" },
    { name = "BOOKMARKS_MAX_PER_USER", value = "1000" },
    { name = "RATE_LIMIT_BOOKMARKS_PER_MIN", value = "30" },
    { name = "RATE_LIMIT_BOOKMARKS_LIST_PER_MIN", value = "10" },
    # M-1: shared AddBookmark + RemoveBookmark daily call cap (limit_name bookmark_mutation_daily). Must match the config.go default.
    { name = "BOOKMARK_MUTATIONS_PER_DAY", value = "1500" },
    # Likes, reposts and their undos share one daily cap (Engagement audit E-07). Must match the config.go default.
    { name = "ENGAGEMENT_MUTATIONS_PER_DAY", value = "1000" },
    # Posting-restricted accounts cannot like or vote in polls (Engagement audit E-08). Must match the config.go default.
    { name = "RESTRICTED_BLOCKS_ENGAGEMENT", value = "true" },
    { name = "FEATURE_PROFILE_EXTRAS", value = var.feature_profile_extras },
    { name = "FEATURE_PROFILE_EXTRAS_ALLOWLIST", value = var.feature_profile_extras_allowlist },
    { name = "FEATURE_PROFILE_EXTRAS_PERCENT", value = tostring(var.feature_profile_extras_percent) },
    { name = "FEATURE_PROFILE_TABS", value = var.feature_profile_tabs },
    { name = "FEATURE_PROFILE_TABS_ALLOWLIST", value = var.feature_profile_tabs_allowlist },
    { name = "FEATURE_PROFILE_TABS_PERCENT", value = tostring(var.feature_profile_tabs_percent) },
    { name = "FEATURE_LIKES_LIST", value = var.feature_likes_list },
    { name = "FEATURE_LIKES_LIST_ALLOWLIST", value = var.feature_likes_list_allowlist },
    { name = "FEATURE_LIKES_LIST_PERCENT", value = tostring(var.feature_likes_list_percent) },
    { name = "FEATURE_FOLLOW_SUGGESTIONS", value = var.feature_follow_suggestions },
    { name = "FEATURE_FOLLOW_SUGGESTIONS_ALLOWLIST", value = var.feature_follow_suggestions_allowlist },
    { name = "FEATURE_FOLLOW_SUGGESTIONS_PERCENT", value = tostring(var.feature_follow_suggestions_percent) },
    { name = "FEATURE_PRIVATE_ACCOUNTS", value = var.feature_private_accounts },
    { name = "FEATURE_PRIVATE_ACCOUNTS_ALLOWLIST", value = var.feature_private_accounts_allowlist },
    { name = "FEATURE_PRIVATE_ACCOUNTS_PERCENT", value = tostring(var.feature_private_accounts_percent) },
    # Private-accounts limits. Must match the config.go defaults; config.Load rejects a toggle quota <= 0,
    # a protected-set cap outside 1..20000 and a stale window outside 1s..1h.
    { name = "PROTECTED_AUTHORS_MAX", value = "20000" },
    { name = "PROTECTED_SET_MAX_STALE", value = "10m" },
    { name = "RATE_LIMIT_FOLLOW_REQUESTS_RESPOND_PER_MIN", value = "60" },
    # Per-instance rate limits (effective x max-instances), the suggestions daily call cap and read caps, and the
    # curated fallback list. Must match the config.go defaults; config.Load rejects edge > 50, hydrate > 50, sample > 30 and max results > 5.
    { name = "RATE_LIMIT_SUGGESTIONS_PER_MIN", value = "10" },
    { name = "RATE_LIMIT_LIKES_LIST_PER_MIN", value = "10" },
    { name = "RATE_LIMIT_PROFILE_RELATIONSHIP_PER_MIN", value = "60" },
    { name = "RATE_LIMIT_PROFILE_VIEW_PER_MIN", value = "60" },
    # L-4: UpdateProfile daily call cap (limit_name profile_update_daily). Must match the config.go default; config.Load rejects a value <= 0.
    { name = "PROFILE_UPDATES_PER_DAY", value = "100" },
    # Accounts audit P2-9: RequestAccountExport daily cap (limit_name account_exports_daily). Must match the config.go default; config.Load rejects a value <= 0.
    { name = "ACCOUNT_EXPORTS_PER_DAY", value = "5" },
    # Delete replaced or removed profile images 24-48 h after the change. Per-project retention, default off: raise it to all only after the media bucket's customTime lifecycle rule is applied here and after the avatar placeholder app release (the legacy value banner means off). Must match config.Load's accepted values.
    { name = "PROFILE_MEDIA_RETIRE", value = var.profile_media_retire },
    # Kill switch of the media orphan sweep (last step of daily-maintenance): off = nothing (default) | mark = phase 1 and
    # restores only, never a claim or delete | delete = both phases. Must match config.Load's accepted values.
    { name = "MEDIA_ORPHAN_SWEEP", value = var.media_orphan_sweep },
    # Where GIF and video contact sheets are built: local = in the API (default) | remote = the private media-screen
    # service below (module.media_screen). Must match config.Load's accepted values.
    { name = "MEDIA_SCREEN_MODE", value = var.media_screen_mode },
    { name = "MEDIA_SCREEN_URL", value = var.media_screen_mode == "remote" ? local.media_screen_url : "" },
    { name = "SUGGESTIONS_SAMPLE_FOLLOWEES", value = "30" },
    { name = "SUGGESTIONS_EDGE_LIMIT", value = "20" },
    { name = "SUGGESTIONS_HYDRATE_MAX", value = "10" },
    { name = "SUGGESTIONS_MAX_RESULTS", value = "5" },
    { name = "SUGGESTIONS_CACHE_TTL", value = "1h" },
    { name = "SUGGESTED_USER_IDS", value = var.suggested_user_ids },
    { name = "FEATURE_SHELLS", value = var.feature_shells },
    { name = "FEATURE_SHELLS_ALLOWLIST", value = var.feature_shells_allowlist },
    { name = "FEATURE_SHELLS_PERCENT", value = tostring(var.feature_shells_percent) },
    // Sub-flags gated on top of a parent flag (backend/pkg/platform/config). Default off = the code default.
    { name = "FEATURE_COMMUNITY_MEMBER_SEARCH", value = var.feature_community_member_search },
    { name = "FEATURE_COMMUNITY_MEMBER_SEARCH_ALLOWLIST", value = var.feature_community_member_search_allowlist },
    { name = "FEATURE_COMMUNITY_MEMBER_SEARCH_PERCENT", value = tostring(var.feature_community_member_search_percent) },
    { name = "FEATURE_POST_BEACON_EMBED", value = var.feature_post_beacon_embed },
    { name = "FEATURE_POST_BEACON_EMBED_ALLOWLIST", value = var.feature_post_beacon_embed_allowlist },
    { name = "FEATURE_POST_BEACON_EMBED_PERCENT", value = tostring(var.feature_post_beacon_embed_percent) },
    { name = "FEATURE_CHAT_SHARED_PLANS", value = var.feature_chat_shared_plans },
    { name = "FEATURE_CHAT_SHARED_PLANS_ALLOWLIST", value = var.feature_chat_shared_plans_allowlist },
    { name = "FEATURE_CHAT_SHARED_PLANS_PERCENT", value = tostring(var.feature_chat_shared_plans_percent) },
    { name = "FEATURE_BEACON_QUICK_JOIN", value = var.feature_beacon_quick_join },
    { name = "FEATURE_BEACON_QUICK_JOIN_ALLOWLIST", value = var.feature_beacon_quick_join_allowlist },
    { name = "FEATURE_BEACON_QUICK_JOIN_PERCENT", value = tostring(var.feature_beacon_quick_join_percent) },
    { name = "FEATURE_DM_POST_SHARE", value = var.feature_dm_post_share },
    { name = "FEATURE_DM_POST_SHARE_ALLOWLIST", value = var.feature_dm_post_share_allowlist },
    { name = "FEATURE_DM_POST_SHARE_PERCENT", value = tostring(var.feature_dm_post_share_percent) },
    { name = "FEATURE_DM_SHARE_CHECK", value = var.feature_dm_share_check },
    { name = "FEATURE_DM_SHARE_CHECK_ALLOWLIST", value = var.feature_dm_share_check_allowlist },
    { name = "FEATURE_DM_SHARE_CHECK_PERCENT", value = tostring(var.feature_dm_share_check_percent) },
    { name = "FEATURE_E2EE_DM", value = var.feature_e2ee_dm },
    { name = "FEATURE_E2EE_DM_ALLOWLIST", value = var.feature_e2ee_dm_allowlist },
    { name = "FEATURE_E2EE_DM_PERCENT", value = tostring(var.feature_e2ee_dm_percent) },
    # Group chats and encrypted chat images (messaging audit P1-15, phase 3.7): default off; the prod ceiling keeps them
    # off until the owner raises it. CHAT_MEDIA needs the chat-media bucket (modules/media-buckets) applied first.
    { name = "FEATURE_GROUPS", value = var.feature_groups },
    { name = "FEATURE_GROUPS_ALLOWLIST", value = var.feature_groups_allowlist },
    { name = "FEATURE_GROUPS_PERCENT", value = tostring(var.feature_groups_percent) },
    { name = "FEATURE_GROUPS_RESET", value = var.feature_groups_reset },
    { name = "FEATURE_GROUPS_RESET_ALLOWLIST", value = var.feature_groups_reset_allowlist },
    { name = "FEATURE_GROUPS_RESET_PERCENT", value = tostring(var.feature_groups_reset_percent) },
    { name = "FEATURE_GROUPS_OUTBOX", value = var.feature_groups_outbox },
    { name = "FEATURE_GROUPS_OUTBOX_ALLOWLIST", value = var.feature_groups_outbox_allowlist },
    { name = "FEATURE_GROUPS_OUTBOX_PERCENT", value = tostring(var.feature_groups_outbox_percent) },
    { name = "FEATURE_DM_REPLIES", value = var.feature_dm_replies },
    { name = "FEATURE_DM_REPLIES_ALLOWLIST", value = var.feature_dm_replies_allowlist },
    { name = "FEATURE_DM_REPLIES_PERCENT", value = tostring(var.feature_dm_replies_percent) },
    { name = "FEATURE_KEY_PRUNE", value = var.feature_key_prune },
    { name = "FEATURE_KEY_PRUNE_ALLOWLIST", value = var.feature_key_prune_allowlist },
    { name = "FEATURE_KEY_PRUNE_PERCENT", value = tostring(var.feature_key_prune_percent) },
    { name = "FEATURE_INBOX_ORGANIZE", value = var.feature_inbox_organize },
    { name = "FEATURE_INBOX_ORGANIZE_ALLOWLIST", value = var.feature_inbox_organize_allowlist },
    { name = "FEATURE_INBOX_ORGANIZE_PERCENT", value = tostring(var.feature_inbox_organize_percent) },
    { name = "FEATURE_ANDROID_PUSH_PREVIEW", value = var.feature_android_push_preview },
    { name = "FEATURE_ANDROID_PUSH_PREVIEW_ALLOWLIST", value = var.feature_android_push_preview_allowlist },
    { name = "FEATURE_ANDROID_PUSH_PREVIEW_PERCENT", value = tostring(var.feature_android_push_preview_percent) },
    { name = "FEATURE_CHAT_VOICE", value = var.feature_chat_voice },
    { name = "FEATURE_CHAT_VOICE_ALLOWLIST", value = var.feature_chat_voice_allowlist },
    { name = "FEATURE_CHAT_VOICE_PERCENT", value = tostring(var.feature_chat_voice_percent) },
    { name = "FEATURE_CHAT_FILES", value = var.feature_chat_files },
    { name = "FEATURE_CHAT_FILES_ALLOWLIST", value = var.feature_chat_files_allowlist },
    { name = "FEATURE_CHAT_FILES_PERCENT", value = tostring(var.feature_chat_files_percent) },
    { name = "FEATURE_CHAT_VIDEO", value = var.feature_chat_video },
    { name = "FEATURE_CHAT_VIDEO_ALLOWLIST", value = var.feature_chat_video_allowlist },
    { name = "FEATURE_CHAT_VIDEO_PERCENT", value = tostring(var.feature_chat_video_percent) },
    { name = "FEATURE_LOCAL_VOICE_TRANSCRIBE", value = var.feature_local_voice_transcribe },
    { name = "FEATURE_LOCAL_VOICE_TRANSCRIBE_ALLOWLIST", value = var.feature_local_voice_transcribe_allowlist },
    { name = "FEATURE_LOCAL_VOICE_TRANSCRIBE_PERCENT", value = tostring(var.feature_local_voice_transcribe_percent) },
    { name = "FEATURE_LOCAL_VIDEO_CAPTIONS", value = var.feature_local_video_captions },
    { name = "FEATURE_LOCAL_VIDEO_CAPTIONS_ALLOWLIST", value = var.feature_local_video_captions_allowlist },
    { name = "FEATURE_LOCAL_VIDEO_CAPTIONS_PERCENT", value = tostring(var.feature_local_video_captions_percent) },
    { name = "FEATURE_LOCAL_DICTATION", value = var.feature_local_dictation },
    { name = "FEATURE_LOCAL_DICTATION_ALLOWLIST", value = var.feature_local_dictation_allowlist },
    { name = "FEATURE_LOCAL_DICTATION_PERCENT", value = tostring(var.feature_local_dictation_percent) },
    { name = "FEATURE_LOCAL_TRANSLATION", value = var.feature_local_translation },
    { name = "FEATURE_LOCAL_TRANSLATION_ALLOWLIST", value = var.feature_local_translation_allowlist },
    { name = "FEATURE_LOCAL_TRANSLATION_PERCENT", value = tostring(var.feature_local_translation_percent) },
    { name = "FEATURE_MESSAGE_FORWARD", value = var.feature_message_forward },
    { name = "FEATURE_MESSAGE_FORWARD_ALLOWLIST", value = var.feature_message_forward_allowlist },
    { name = "FEATURE_MESSAGE_FORWARD_PERCENT", value = tostring(var.feature_message_forward_percent) },
    { name = "FEATURE_MESSAGE_PIN", value = var.feature_message_pin },
    { name = "FEATURE_MESSAGE_PIN_ALLOWLIST", value = var.feature_message_pin_allowlist },
    { name = "FEATURE_MESSAGE_PIN_PERCENT", value = tostring(var.feature_message_pin_percent) },
    { name = "FEATURE_TIMER_CHOICES", value = var.feature_timer_choices },
    { name = "FEATURE_TIMER_CHOICES_ALLOWLIST", value = var.feature_timer_choices_allowlist },
    { name = "FEATURE_TIMER_CHOICES_PERCENT", value = tostring(var.feature_timer_choices_percent) },
    { name = "FEATURE_GROUPS_LARGE", value = var.feature_groups_large },
    { name = "FEATURE_GROUPS_LARGE_ALLOWLIST", value = var.feature_groups_large_allowlist },
    { name = "FEATURE_GROUPS_LARGE_PERCENT", value = tostring(var.feature_groups_large_percent) },
    { name = "FEATURE_HISTORY_TRANSFER", value = var.feature_history_transfer },
    { name = "FEATURE_HISTORY_TRANSFER_ALLOWLIST", value = var.feature_history_transfer_allowlist },
    { name = "FEATURE_HISTORY_TRANSFER_PERCENT", value = tostring(var.feature_history_transfer_percent) },
    { name = "FEATURE_ENCRYPTED_BACKUP", value = var.feature_encrypted_backup },
    { name = "FEATURE_ENCRYPTED_BACKUP_ALLOWLIST", value = var.feature_encrypted_backup_allowlist },
    { name = "FEATURE_ENCRYPTED_BACKUP_PERCENT", value = tostring(var.feature_encrypted_backup_percent) },
    { name = "FEATURE_CHAT_MEDIA", value = var.feature_chat_media },
    { name = "FEATURE_CHAT_MEDIA_ALLOWLIST", value = var.feature_chat_media_allowlist },
    { name = "FEATURE_CHAT_MEDIA_PERCENT", value = tostring(var.feature_chat_media_percent) },
    { name = "FEATURE_DEVICE_HOLD", value = var.feature_device_hold },
    { name = "FEATURE_DEVICE_HOLD_ALLOWLIST", value = var.feature_device_hold_allowlist },
    { name = "FEATURE_DEVICE_HOLD_PERCENT", value = tostring(var.feature_device_hold_percent) },
    { name = "FEATURE_KEYS_SIGNED_WRITES", value = var.feature_keys_signed_writes },
    { name = "FEATURE_KEYS_SIGNED_WRITES_ALLOWLIST", value = var.feature_keys_signed_writes_allowlist },
    { name = "FEATURE_KEYS_SIGNED_WRITES_PERCENT", value = tostring(var.feature_keys_signed_writes_percent) },
    { name = "FEATURE_DEVICE_SIGN_OUT", value = var.feature_device_sign_out },
    { name = "FEATURE_DEVICE_SIGN_OUT_ALLOWLIST", value = var.feature_device_sign_out_allowlist },
    { name = "FEATURE_DEVICE_SIGN_OUT_PERCENT", value = tostring(var.feature_device_sign_out_percent) },
    { name = "FEATURE_SIGN_IN_METHODS", value = var.feature_sign_in_methods },
    { name = "FEATURE_SIGN_IN_METHODS_ALLOWLIST", value = var.feature_sign_in_methods_allowlist },
    { name = "FEATURE_SIGN_IN_METHODS_PERCENT", value = tostring(var.feature_sign_in_methods_percent) },
    { name = "FEATURE_SIGN_IN_QUARANTINE", value = var.feature_sign_in_quarantine },
    { name = "FEATURE_SIGN_IN_QUARANTINE_ALLOWLIST", value = var.feature_sign_in_quarantine_allowlist },
    { name = "FEATURE_SIGN_IN_QUARANTINE_PERCENT", value = tostring(var.feature_sign_in_quarantine_percent) },
    { name = "SIGN_IN_QUARANTINE_MODE", value = var.sign_in_quarantine_mode },
    // E2EE Plan 6: plaintext refusal and the public claim. Default off. validate-revision.sh section 2b judges the couplings.
    { name = "FEATURE_E2EE_REQUIRED", value = var.feature_e2ee_required },
    { name = "FEATURE_E2EE_REQUIRED_ALLOWLIST", value = var.feature_e2ee_required_allowlist },
    { name = "FEATURE_E2EE_REQUIRED_PERCENT", value = tostring(var.feature_e2ee_required_percent) },
    { name = "FEATURE_E2EE_CLAIM", value = var.feature_e2ee_claim },
    { name = "FEATURE_E2EE_CLAIM_ALLOWLIST", value = var.feature_e2ee_claim_allowlist },
    { name = "FEATURE_E2EE_CLAIM_PERCENT", value = tostring(var.feature_e2ee_claim_percent) },
    // App version floor for messaging (plan 6 section 3.1). Not feature flags: plain ints 0..1000, 0 = no floor.
    { name = "CLIENT_FLOOR_ANDROID", value = tostring(var.client_floor_android) },
    { name = "CLIENT_FLOOR_WEB", value = tostring(var.client_floor_web) },
    { name = "CLIENT_FLOOR_IOS", value = tostring(var.client_floor_ios) },
    { name = "FEATURE_SHARE_COUNT", value = var.feature_share_count },
    { name = "FEATURE_SHARE_COUNT_ALLOWLIST", value = var.feature_share_count_allowlist },
    { name = "FEATURE_SHARE_COUNT_PERCENT", value = tostring(var.feature_share_count_percent) },
    { name = "FEATURE_HANDLE_SUGGESTIONS", value = var.feature_handle_suggestions },
    { name = "FEATURE_HANDLE_SUGGESTIONS_ALLOWLIST", value = var.feature_handle_suggestions_allowlist },
    { name = "FEATURE_HANDLE_SUGGESTIONS_PERCENT", value = tostring(var.feature_handle_suggestions_percent) },
    { name = "FEATURE_LIST_FOLLOWS", value = var.feature_list_follows },
    { name = "FEATURE_LIST_FOLLOWS_ALLOWLIST", value = var.feature_list_follows_allowlist },
    { name = "FEATURE_LIST_FOLLOWS_PERCENT", value = tostring(var.feature_list_follows_percent) },
    { name = "FEATURE_LIST_SUGGESTIONS", value = var.feature_list_suggestions },
    { name = "FEATURE_LIST_SUGGESTIONS_ALLOWLIST", value = var.feature_list_suggestions_allowlist },
    { name = "FEATURE_LIST_SUGGESTIONS_PERCENT", value = tostring(var.feature_list_suggestions_percent) },
    { name = "FEATURE_BOOKMARK_HISTORY", value = var.feature_bookmark_history },
    { name = "FEATURE_BOOKMARK_HISTORY_ALLOWLIST", value = var.feature_bookmark_history_allowlist },
    { name = "FEATURE_BOOKMARK_HISTORY_PERCENT", value = tostring(var.feature_bookmark_history_percent) },
    { name = "FEATURE_FULL_STORY", value = var.feature_full_story },
    { name = "FEATURE_FULL_STORY_ALLOWLIST", value = var.feature_full_story_allowlist },
    { name = "FEATURE_FULL_STORY_PERCENT", value = tostring(var.feature_full_story_percent) },
    { name = "FEATURE_STORY_REWARDS", value = var.feature_story_rewards },
    { name = "FEATURE_STORY_REWARDS_ALLOWLIST", value = var.feature_story_rewards_allowlist },
    { name = "FEATURE_STORY_REWARDS_PERCENT", value = tostring(var.feature_story_rewards_percent) },
    { name = "FEATURE_PLUS_SALES", value = var.feature_plus_sales },
    { name = "FEATURE_PLUS_SALES_ALLOWLIST", value = var.feature_plus_sales_allowlist },
    { name = "FEATURE_PLUS_SALES_PERCENT", value = tostring(var.feature_plus_sales_percent) },
    // In dev only so far; off here, as when unset.
    { name = "FEATURE_REPORT_INTEGRITY", value = var.feature_report_integrity },
    { name = "FEATURE_REPORT_INTEGRITY_ALLOWLIST", value = var.feature_report_integrity_allowlist },
    { name = "FEATURE_REPORT_INTEGRITY_PERCENT", value = tostring(var.feature_report_integrity_percent) },
    { name = "FEATURE_ACCOUNT_RISK", value = var.feature_account_risk },
    { name = "FEATURE_ACCOUNT_RISK_ALLOWLIST", value = var.feature_account_risk_allowlist },
    { name = "FEATURE_ACCOUNT_RISK_PERCENT", value = tostring(var.feature_account_risk_percent) },
    { name = "FEATURE_CONTENT_CHALLENGES", value = var.feature_content_challenges },
    { name = "FEATURE_CONTENT_CHALLENGES_ALLOWLIST", value = var.feature_content_challenges_allowlist },
    { name = "FEATURE_CONTENT_CHALLENGES_PERCENT", value = tostring(var.feature_content_challenges_percent) },
    { name = "FEATURE_ETHICAL_ENGAGEMENT", value = var.feature_ethical_engagement },
    { name = "FEATURE_ETHICAL_ENGAGEMENT_ALLOWLIST", value = var.feature_ethical_engagement_allowlist },
    { name = "FEATURE_ETHICAL_ENGAGEMENT_PERCENT", value = tostring(var.feature_ethical_engagement_percent) },
    { name = "FEATURE_CONTENT_LABELS", value = var.feature_content_labels },
    { name = "FEATURE_CONTENT_LABELS_ALLOWLIST", value = var.feature_content_labels_allowlist },
    { name = "FEATURE_CONTENT_LABELS_PERCENT", value = tostring(var.feature_content_labels_percent) },
    { name = "FEATURE_FEED_EXPLAINER", value = var.feature_feed_explainer },
    { name = "FEATURE_FEED_EXPLAINER_ALLOWLIST", value = var.feature_feed_explainer_allowlist },
    { name = "FEATURE_FEED_EXPLAINER_PERCENT", value = tostring(var.feature_feed_explainer_percent) },
    { name = "FEATURE_TRANSPARENT_REPLIES", value = var.feature_transparent_replies },
    { name = "FEATURE_TRANSPARENT_REPLIES_ALLOWLIST", value = var.feature_transparent_replies_allowlist },
    { name = "FEATURE_TRANSPARENT_REPLIES_PERCENT", value = tostring(var.feature_transparent_replies_percent) },
    { name = "FEATURE_ARTICLE_IMAGES", value = var.feature_article_images },
    { name = "FEATURE_ARTICLE_IMAGES_ALLOWLIST", value = var.feature_article_images_allowlist },
    { name = "FEATURE_ARTICLE_IMAGES_PERCENT", value = tostring(var.feature_article_images_percent) },
    { name = "FEATURE_EXPORT_ZIP", value = var.feature_export_zip },
    { name = "FEATURE_EXPORT_ZIP_ALLOWLIST", value = var.feature_export_zip_allowlist },
    { name = "FEATURE_EXPORT_ZIP_PERCENT", value = tostring(var.feature_export_zip_percent) },
    { name = "FEATURE_MESSAGE_SEARCH", value = var.feature_message_search },
    { name = "FEATURE_MESSAGE_SEARCH_ALLOWLIST", value = var.feature_message_search_allowlist },
    { name = "FEATURE_MESSAGE_SEARCH_PERCENT", value = tostring(var.feature_message_search_percent) },
    { name = "FEATURE_SEARCH_LISTS", value = var.feature_search_lists },
    { name = "FEATURE_SEARCH_LISTS_ALLOWLIST", value = var.feature_search_lists_allowlist },
    { name = "FEATURE_SEARCH_LISTS_PERCENT", value = tostring(var.feature_search_lists_percent) },
    { name = "FEATURE_SEARCH_FILTERS", value = var.feature_search_filters },
    { name = "FEATURE_SEARCH_FILTERS_ALLOWLIST", value = var.feature_search_filters_allowlist },
    { name = "FEATURE_SEARCH_FILTERS_PERCENT", value = tostring(var.feature_search_filters_percent) },
    { name = "FEATURE_LOCATION", value = var.feature_location },
    { name = "FEATURE_LOCATION_ALLOWLIST", value = var.feature_location_allowlist },
    { name = "FEATURE_LOCATION_PERCENT", value = tostring(var.feature_location_percent) },
    { name = "FEATURE_DM_SUGGESTIONS", value = var.feature_dm_suggestions },
    { name = "FEATURE_DM_SUGGESTIONS_ALLOWLIST", value = var.feature_dm_suggestions_allowlist },
    { name = "FEATURE_DM_SUGGESTIONS_PERCENT", value = tostring(var.feature_dm_suggestions_percent) },
    { name = "FEATURE_POST_VIEWS", value = var.feature_post_views },
    { name = "FEATURE_POST_VIEWS_ALLOWLIST", value = var.feature_post_views_allowlist },
    { name = "FEATURE_POST_VIEWS_PERCENT", value = tostring(var.feature_post_views_percent) },
    { name = "FEATURE_CREATOR_INSIGHTS", value = var.feature_creator_insights },
    { name = "FEATURE_CREATOR_INSIGHTS_ALLOWLIST", value = var.feature_creator_insights_allowlist },
    { name = "FEATURE_CREATOR_INSIGHTS_PERCENT", value = tostring(var.feature_creator_insights_percent) },
    { name = "CREATOR_INSIGHTS_STATS_SINCE", value = var.creator_insights_stats_since },
    { name = "FEATURE_READ_RECEIPTS", value = var.feature_read_receipts },
    { name = "FEATURE_READ_RECEIPTS_ALLOWLIST", value = var.feature_read_receipts_allowlist },
    { name = "FEATURE_READ_RECEIPTS_PERCENT", value = tostring(var.feature_read_receipts_percent) },
    { name = "FEATURE_DM_POLICY", value = var.feature_dm_policy },
    { name = "FEATURE_DM_POLICY_ALLOWLIST", value = var.feature_dm_policy_allowlist },
    { name = "FEATURE_DM_POLICY_PERCENT", value = tostring(var.feature_dm_policy_percent) },
    { name = "FEATURE_NOTIFICATION_PREFS", value = var.feature_notification_prefs },
    { name = "FEATURE_NOTIFICATION_PREFS_ALLOWLIST", value = var.feature_notification_prefs_allowlist },
    { name = "FEATURE_NOTIFICATION_PREFS_PERCENT", value = tostring(var.feature_notification_prefs_percent) },
    { name = "FEATURE_CRASH_REPORTING", value = var.feature_crash_reporting },
    { name = "FEATURE_CRASH_REPORTING_ALLOWLIST", value = var.feature_crash_reporting_allowlist },
    { name = "FEATURE_CRASH_REPORTING_PERCENT", value = tostring(var.feature_crash_reporting_percent) },
    { name = "FEATURE_ANALYTICS", value = var.feature_analytics },
    { name = "FEATURE_ANALYTICS_ALLOWLIST", value = var.feature_analytics_allowlist },
    { name = "FEATURE_ANALYTICS_PERCENT", value = tostring(var.feature_analytics_percent) },
    { name = "FEATURE_CONTENT_DISCLOSURE", value = var.feature_content_disclosure },
    { name = "FEATURE_CONTENT_DISCLOSURE_ALLOWLIST", value = var.feature_content_disclosure_allowlist },
    { name = "FEATURE_CONTENT_DISCLOSURE_PERCENT", value = tostring(var.feature_content_disclosure_percent) },
    { name = "FEATURE_REPLY_AUDIENCE", value = var.feature_reply_audience },
    { name = "FEATURE_REPLY_AUDIENCE_ALLOWLIST", value = var.feature_reply_audience_allowlist },
    { name = "FEATURE_REPLY_AUDIENCE_PERCENT", value = tostring(var.feature_reply_audience_percent) },
    { name = "FEATURE_SCHEDULED_POSTS", value = var.feature_scheduled_posts },
    { name = "FEATURE_SCHEDULED_POSTS_ALLOWLIST", value = var.feature_scheduled_posts_allowlist },
    { name = "FEATURE_SCHEDULED_POSTS_PERCENT", value = tostring(var.feature_scheduled_posts_percent) },
    { name = "FEATURE_REPLIES", value = var.feature_replies },
    { name = "FEATURE_REPLIES_ALLOWLIST", value = var.feature_replies_allowlist },
    { name = "FEATURE_REPLIES_PERCENT", value = tostring(var.feature_replies_percent) },
    { name = "FEATURE_PROFILE_SNAPSHOT", value = var.feature_profile_snapshot },
    { name = "FEATURE_PROFILE_SNAPSHOT_ALLOWLIST", value = var.feature_profile_snapshot_allowlist },
    { name = "FEATURE_PROFILE_SNAPSHOT_PERCENT", value = tostring(var.feature_profile_snapshot_percent) },
    { name = "FEATURE_VERIFIED_TICKS", value = var.feature_verified_ticks },
    { name = "FEATURE_VERIFIED_TICKS_ALLOWLIST", value = var.feature_verified_ticks_allowlist },
    { name = "FEATURE_VERIFIED_TICKS_PERCENT", value = tostring(var.feature_verified_ticks_percent) },
  ]
}

module "cloud_run_api" {
  source                            = "../../modules/cloud-run-api"
  project_id                        = var.project_id
  env                               = local.env
  region                            = var.region
  service_name                      = local.service_name
  runtime_service_account_email     = module.iam.runtime_service_account_email
  pubsub_push_service_account_email = module.iam.pubsub_push_service_account_email
  image                             = var.image
  degraded_mode                     = "off"
  app_check_mode                    = var.app_check_mode # Parameterized (defaults to "monitor"); flip to "enforce" in prod.tfvars once release attestation is active
  internal_oidc_audience            = local.api_url
  internal_oidc_allowed_emails      = [module.iam.pubsub_push_service_account_email]
  labels                            = merge(local.labels, { module = "cloud-run-api" })
  preserve_deployed_billing_env     = true # billing env comes from the deploy (Premium audit P1-1)

  secret_env_vars = [
    # Pinned: with "latest" a rolled-back revision would read the new key after a rotation, and every page token would break again.
    { name = "CURSOR_HMAC_KEY", secret = module.secrets.generated_secret_ids["cursor-hmac-key"], version = module.secrets.generated_secret_versions["cursor-hmac-key"] },
  ]

  extra_env_vars = concat([
    { name = "MEDIA_UPLOAD_BUCKET", value = module.media_buckets.upload_bucket_name },
    { name = "MEDIA_BUCKET", value = module.media_buckets.media_bucket_name },
    ],
    local.graph_env_vars,
    local.posts_env_vars,
    local.account_lifecycle_env_vars,
    local.notifications_env_vars,
    local.reports_env_vars,
    local.media_engagement_env_vars,
  )

  depends_on = [module.project_services, module.secrets]
}

// Private Cloud Run service that builds GIF and video contact sheets for the API, so ffmpeg never runs on the API's
// CPU. Scales to zero; it costs nothing until MEDIA_SCREEN_MODE is remote and media is uploaded.
module "media_screen" {
  source                          = "../../modules/cloud-run-media-screen"
  project_id                      = var.project_id
  env                             = local.env
  region                          = var.region
  image                           = var.image
  upload_bucket_name              = module.media_buckets.upload_bucket_name
  api_service_account_email       = module.iam.runtime_service_account_email
  ci_deploy_service_account_email = module.iam.ci_deploy_service_account_email
  labels                          = merge(local.labels, { module = "cloud-run-media-screen" })

  depends_on = [module.project_services]
}

// Google creates the Pub/Sub service agent lazily; force it into existence before granting it roles
// (DLQ publisher), otherwise the first apply fails with "service account does not exist".
resource "google_project_service_identity" "pubsub" {
  provider = google-beta
  project  = var.project_id
  service  = "pubsub.googleapis.com"

  depends_on = [module.project_services]
}

module "pubsub" {
  source                            = "../../modules/pubsub"
  project_id                        = var.project_id
  push_base_url                     = local.api_url
  runtime_service_account_email     = module.iam.runtime_service_account_email
  pubsub_push_service_account_email = module.iam.pubsub_push_service_account_email
  pubsub_service_agent_email        = google_project_service_identity.pubsub.email
  labels                            = merge(local.labels, { module = "pubsub" })

  depends_on = [module.project_services, module.cloud_run_api]
}

module "scheduler" {
  source                            = "../../modules/scheduler"
  project_id                        = var.project_id
  region                            = var.region
  push_base_url                     = local.api_url
  pubsub_push_service_account_email = module.iam.pubsub_push_service_account_email

  # Cloud Scheduler's free tier is 3 jobs PER BILLING ACCOUNT, shared by dev and prod. Count today:
  #   prod: 3  (daily-maintenance, publish-scheduled, trends-refresh)
  #   dev : 1  (trends-refresh)
  #   total: 4, one over the 3 free; the fourth is paid (owner-approved with the hourly trends work). Any job beyond the third on the billing account is
  #   paid (about $0.10/month) and needs an ADR. This also assumes (founder decision) no Scheduler job lives
  #   outside dzeroth-dev and dzeroth-prod: confirm that before every prod apply that adds a job.
  # Dev carries only trends-refresh; exercise other cron routes in dev by calling them directly.
  jobs = {
    "daily-maintenance" = {
      schedule                 = "0 3 * * *"
      path                     = "/internal/cron/daily-maintenance"
      attempt_deadline_seconds = 60
    }

    # The scheduled-post publish sweep. The route answers 204, or 500 only when its due query fails
    # (the module retries 3 times), and its handler runs under a 25 s deadline. The deadline chain is
    # handler 25 s < Cloud Run request timeout 30 s < this attempt deadline 60 s, so Scheduler never cancels an
    # attempt that Cloud Run would still finish. Overlapping runs (a retry and the next tick) are safe because the
    # publish is guarded by the PENDING state. Apply this job only after 100% of traffic serves a revision that has
    # the route; until then a tick reaches PlaceholderHandler and gets a harmless 202.
    # The same tick also runs the outbox sweep (durable post_delete republish) after the publish sweep, within the same
    # deadlines and without changing the route's status, so the outbox needs no Scheduler job of its own.
    "publish-scheduled" = {
      schedule                 = var.publish_scheduled_schedule
      path                     = "/internal/cron/publish-scheduled"
      attempt_deadline_seconds = 60
    }

    # Hourly trends refresh (cold start: Popular hashtags within about an hour, not at the 03:00 daily step). Same OIDC
    # and route as the daily step's trends part; the sweep reads only posts newer than its watermark (at most
    # TRENDS_MAX_POSTS_PER_RUN 2000 posts and TRENDS_MAX_AUTHOR_CHECKS 500 profiles per run), writes one document, and a
    # run within TRENDS_MIN_INTERVAL (45m) of the last list is skipped, so retries and overlaps are safe. Minute 7 keeps it
    # off the 03:00 daily-maintenance tick. Deadlines: handler 25 s < Cloud Run 30 s < attempt deadline 60 s.
    "trends-refresh" = {
      schedule                 = "7 * * * *"
      path                     = "/internal/cron/trends-refresh"
      attempt_deadline_seconds = 60
    }
  }

  depends_on = [module.project_services, module.cloud_run_api]
}

module "monitoring" {
  outbox_tick_minutes = try(tonumber(split("/", split(" ", var.publish_scheduled_schedule)[0])[1]), 1)
  source              = "../../modules/monitoring"
  project_id          = var.project_id
  env                 = local.env
  founder_emails      = var.founder_emails
  api_hostname        = replace(module.cloud_run_api.url, "https://", "")

  # Alert policy: ~$0.40/month, prod only.
  enable_auth_admin_alert = true # cost-approved: ADR-0011
  enable_ops_alerts       = true # R4: prod keeps uptime, 5xx and Firestore-reads alerts, plus DLQ, Scheduler and heartbeat alerts

  # E2EE: alert on the epoch order fallback before any prod E2EE_DM change (5a ledger).
  enable_epoch_order_fallback_alert = true # cost-approved: founder 2026-11-28 (PR #1139)

  # Messages P0.6: groups that stop, STALE_EPOCH and read-limit spikes. Free until Google starts to charge for
  # alerting (2027-09-01), then about $2.50/month. The owner approves the cost with the pull request that adds this line.
  enable_messaging_alerts = true

  # Release review 2026-12-27, O-08. Free until 2027-09-01, then about $0.70 a month; the owner approves the cost with the pull request
  # that adds this line.
  enable_firestore_health_alert = true

  # F2 creator insights: daily budget alert on the extra dailyStats writes (docs/runbooks/creator-insights-rollout.md).
  enable_creator_insights_staging_alert = true # cost-approved: KK 2026-12-12 (creator insights staging budget)

  # Audit H2: a monthly spend budget that emails at 5%, 25% and 100% of it and on a forecast overrun. Free. The amount is in the
  # billing account's own currency, INR (owner, 2026-12-27); any other makes the apply fail. 1700 is about $20. Applying needs Billing Account Costs Manager on the billing account.
  billing_account         = var.billing_account
  monthly_budget_amount   = 1700
  monthly_budget_currency = "INR"

  # A flood is billed even when every request is answered 429, and the budget email lags by hours. Free until Google
  # starts to charge for alerting (2027-09-01), then about $0.35/month; decide again before then.
  enable_request_flood_alert = true # cost-approved: owner 2026-12-27 (architecture review)

  # Release review 2026-12-27, O-08. Free until Google starts to charge for alerting (2027-09-01), then about $0.35 per condition a
  # month: 13 for the first line, 3, 2, 1 and 1 for the others, about $7 in all. The owner approves the cost with the pull request
  # that adds these lines.
  enable_reliability_alerts    = true
  enable_auth_failure_alert    = true
  enable_notification_alerts   = true
  enable_outbox_lag_alert      = true
  enable_rankings_rollup_alert = var.feature_rankings != "off" # the rollup does not run while the feature is off
  web_hostname                 = "dzeroth.com"
  page_channel_ids             = var.page_channel_ids

  depends_on = [module.cloud_run_api]
}

module "firebase" {
  source               = "../../modules/firebase"
  project_id           = var.project_id
  env                  = local.env
  android_package_name = var.android_package_name
  ios_bundle_id        = var.ios_bundle_id
  hosting_site_id      = var.hosting_site_id

  # dzeroth.com serves the prod web app; www redirects to it (301). DNS is at Squarespace
  # (manual); see the custom_domain_dns_records output.
  custom_domains = {
    "dzeroth.com"     = {}
    "www.dzeroth.com" = { redirect_to = "dzeroth.com" }
  }

  depends_on = [module.project_services]
}

# A warning in every plan, not an error: the fingerprint exists only once Play has the first upload.
check "android_key_is_restricted" {
  assert {
    condition     = length(var.android_allowed_applications) > 0
    error_message = "android_allowed_applications is empty: anyone can use the Android API key outside the app. Set com.dzeroth.dzeroth with the SHA-1 of the Play App Signing key in terraform.tfvars."
  }
}

// Security audit M3: restrict the three Firebase-auto-created API keys
// (imported by UID, see import_apikeys.tf) instead of leaving them open to
// any referrer/app/API.
// PLAN ONLY until the founder reviews dev's verified result -- do not apply
// to prod without a separate, explicit go-ahead.
module "apikeys" {
  source         = "../../modules/apikeys"
  project_number = data.google_project.this.number

  browser_key_uid = var.browser_key_uid
  android_key_uid = var.android_key_uid
  ios_key_uid     = var.ios_key_uid

  # Real prod origins only -- no localhost. www redirects to the apex in
  # Hosting but still needs to be an allowed referrer since the browser sends
  # its own Referer header before the 301 completes. The *.web.app /
  # *.firebaseapp.com fallbacks stay allowed (Firebase Auth's popup/iframe
  # runs on firebaseapp.com, and .web.app is the Hosting default URL).
  browser_allowed_referrers = [
    "https://dzeroth.com/*",
    "https://www.dzeroth.com/*",
    "https://dzeroth-prod.web.app/*",
    "https://dzeroth-prod.firebaseapp.com/*",
  ]

  # See envs/dev/main.tf for the full rationale (identical set). Checked by
  # app/test/guards/web_api_key_guard_test.dart.
  browser_api_targets = [
    "identitytoolkit.googleapis.com",
    "securetoken.googleapis.com",
    "firebaseinstallations.googleapis.com",
    "firebaseappcheck.googleapis.com", # the web app exchanges its reCAPTCHA token here (bootstrap.dart)
    "fcmregistrations.googleapis.com", # web push gets its device token here (push_messaging.dart)
  ]

  # Android/iOS activate real attestation providers (Play Integrity / App
  # Attest) in release builds.
  android_api_targets = [
    "identitytoolkit.googleapis.com",
    "securetoken.googleapis.com",
    "firebaseinstallations.googleapis.com",
    "firebaseappcheck.googleapis.com",
    "fcmregistrations.googleapis.com",
  ]
  ios_api_targets = [
    "identitytoolkit.googleapis.com",
    "securetoken.googleapis.com",
    "firebaseinstallations.googleapis.com",
    "firebaseappcheck.googleapis.com",
    "fcmregistrations.googleapis.com",
  ]

  ios_bundle_id                = var.ios_bundle_id
  android_allowed_applications = var.android_allowed_applications

  depends_on = [module.project_services]
}

# F2 creator insights: users/{uid}/dailyStats is written for every author once FEATURE_CREATOR_INSIGHTS is not "off", and
# only the TTL policy bounds its retention. Planning the flag above "off" fails while the module has no dailyStats TTL,
# so the policy is created in the same apply (it is part of module.firestore) and can never be dropped silently.
resource "terraform_data" "creator_insights_ttl_guard" {
  input = var.feature_creator_insights

  lifecycle {
    precondition {
      condition     = var.feature_creator_insights == "off" || contains(module.firestore.ttl_collections, "dailyStats")
      error_message = "FEATURE_CREATOR_INSIGHTS is not off, but module.firestore has no dailyStats TTL policy (ttl_fields.daily_stats_expire_at). Restore it before rolling the flag out."
    }
  }
}

# Full Story vote dedup: a device or network claim (storyVoteClaims) carries expireAt and only the TTL policy deletes
# it. Planning FEATURE_FULL_STORY above "off" fails while that policy is missing, or the claims are kept forever.
resource "terraform_data" "full_story_ttl_guard" {
  input = var.feature_full_story

  lifecycle {
    precondition {
      condition     = var.feature_full_story == "off" || contains(module.firestore.ttl_collections, "storyVoteClaims")
      error_message = "FEATURE_FULL_STORY is not off, but module.firestore has no storyVoteClaims TTL policy (ttl_fields.story_vote_claims_expire_at). Restore it before rolling the flag out."
    }
  }
}

# MLS handshake retention: commits and welcomes (1:1 and group) carry expireAt = createdAt + 30 days, and only the TTL
# policies delete them. Planning FEATURE_E2EE_DM or FEATURE_GROUPS above "off" fails while any of the five is missing.
resource "terraform_data" "mls_ttl_guard" {
  input = [var.feature_e2ee_dm, var.feature_groups]

  lifecycle {
    precondition {
      condition = (var.feature_e2ee_dm == "off" && var.feature_groups == "off") || alltrue([
        for c in ["commits", "dmWelcomes", "groupCommits", "groupWelcomeData", "groupWelcomes"] : contains(module.firestore.ttl_collections, c)
      ])
      error_message = "FEATURE_E2EE_DM or FEATURE_GROUPS is not off, but module.firestore lacks an MLS TTL policy (ttl_fields.mls_*). Restore it before rolling the flags out."
    }
  }
}
