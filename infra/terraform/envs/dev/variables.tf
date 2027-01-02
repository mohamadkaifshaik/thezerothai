variable "project_id" {
  description = "GCP project ID for dev, e.g. \"dzeroth-dev\"."
  type        = string
}

variable "billing_account" {
  description = "Billing account ID, format XXXXXX-XXXXXX-XXXXXX. Same billing account as prod."
  type        = string
}

variable "github_repo" {
  description = "GitHub repo allowed to federate via WIF, as \"owner/name\"."
  type        = string
}

variable "founder_emails" {
  description = "Emails to receive uptime/error alerts."
  type        = list(string)
}

variable "region" {
  description = "Cloud Run / Firestore / Artifact Registry region."
  type        = string
  default     = "asia-south1"
}

variable "firestore_location" {
  description = <<-EOT
    ****************************************************************
    * PERMANENT. Firestore location cannot be changed after the     *
    * database is created — the only way to move it is export all   *
    * data, delete the project's Firestore, and reimport elsewhere. *
    * CONFIRM this value with a human before the first apply.        *
    ****************************************************************
    Defaults to "asia-south1" by project decision — founder-confirmed 2026-09-27 (ADR-0007).(Cloud Run/Firestore/Artifact
    Registry colocated in Mumbai for Indian users; Firestore's free daily
    quota applies to the (default) database in any location).
  EOT
  type        = string
  default     = "asia-south1"
}

variable "media_bucket_region" {
  description = "Must be a US region — GCS Always Free storage is US-only. Media bucket is deliberately NOT colocated with Cloud Run/Firestore."
  type        = string
  default     = "us-central1"
}

variable "cors_origins" {
  description = "Origins allowed to PUT to the upload bucket (local dev + this env's web app domain)."
  type        = list(string)
  default     = ["http://localhost:5000", "http://localhost:8080"]
}

variable "android_package_name" {
  type    = string
  default = "com.dzeroth.dzeroth"
}

variable "ios_bundle_id" {
  type    = string
  default = "com.dzeroth.dzeroth"
}

variable "hosting_site_id" {
  description = "Firebase Hosting site ID — must be globally unique across ALL Firebase projects."
  type        = string
}

variable "image" {
  description = "Placeholder image for the very first apply, before CI has built anything. CI-managed afterwards."
  type        = string
  default     = "us-docker.pkg.dev/cloudrun/container/hello@sha256:9654ebfdd31387ad4c1b79ca025ce55ed157d55abb29bdd6ec2231f754d8da0e"
}

# Find with: gcloud services api-keys list --project=<project_id> --format="table(uid,displayName)"
variable "browser_key_uid" {
  description = "UID of the Firebase-auto-created browser API key (security audit M3)."
  type        = string
  # Not a secret: the UID only identifies the key (the key string itself ships in the app).
  default = "b2413e40-5b82-4c43-9898-6479d55c37c7"
}

variable "android_key_uid" {
  description = "UID of the Firebase-auto-created Android API key (security audit M3)."
  type        = string
  # Not a secret: the UID only identifies the key (the key string itself ships in the app).
  default = "3093a811-6a7e-463e-a30a-9d345152ae2f"
}

variable "ios_key_uid" {
  description = "UID of the Firebase-auto-created iOS API key (security audit M3)."
  type        = string
  # Not a secret: the UID only identifies the key (the key string itself ships in the app).
  default = "e6fc1659-2bc0-46bc-849c-2a82cab88ad3"
}

variable "feature_graph" {
  description = "FEATURE_GRAPH rollout mode for the graph slice (ADR-0008 D6): off | allowlist | percent | on."
  type        = string
  default     = "on"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_graph)
    error_message = "feature_graph must be one of: off, allowlist, percent, on."
  }
}

variable "feature_graph_allowlist" {
  description = "FEATURE_GRAPH_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_graph_percent" {
  description = "FEATURE_GRAPH_PERCENT: 0-100, only meaningful when feature_graph = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_graph_percent >= 0 && var.feature_graph_percent <= 100 && floor(var.feature_graph_percent) == var.feature_graph_percent
    error_message = "feature_graph_percent must be an integer 0-100."
  }
}

variable "feature_posts" {
  description = "FEATURE_POSTS rollout mode for the posts and timeline slice (ADR-0010): off | allowlist | percent | on."
  type        = string
  default     = "on"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_posts)
    error_message = "feature_posts must be one of: off, allowlist, percent, on."
  }
}

variable "feature_posts_allowlist" {
  description = "FEATURE_POSTS_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_posts_percent" {
  description = "FEATURE_POSTS_PERCENT: 0-100, only meaningful when feature_posts = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_posts_percent >= 0 && var.feature_posts_percent <= 100 && floor(var.feature_posts_percent) == var.feature_posts_percent
    error_message = "feature_posts_percent must be an integer 0-100."
  }
}

variable "feature_account_lifecycle" {
  description = "FEATURE_ACCOUNT_LIFECYCLE rollout mode for account export (ADR-0011): off | allowlist | percent | on. Account deletion is never behind it."
  type        = string
  default     = "on"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_account_lifecycle)
    error_message = "feature_account_lifecycle must be one of: off, allowlist, percent, on."
  }
}

variable "feature_account_lifecycle_allowlist" {
  description = "FEATURE_ACCOUNT_LIFECYCLE_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_account_lifecycle_percent" {
  description = "FEATURE_ACCOUNT_LIFECYCLE_PERCENT: 0-100, only meaningful when feature_account_lifecycle = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_account_lifecycle_percent >= 0 && var.feature_account_lifecycle_percent <= 100 && floor(var.feature_account_lifecycle_percent) == var.feature_account_lifecycle_percent
    error_message = "feature_account_lifecycle_percent must be an integer 0-100."
  }
}

variable "feature_notifications" {
  description = "FEATURE_NOTIFICATIONS rollout mode for in-app notifications and FCM push (ADR-0017): off | allowlist | percent | on."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_notifications)
    error_message = "feature_notifications must be one of: off, allowlist, percent, on."
  }
}

variable "feature_notifications_allowlist" {
  description = "FEATURE_NOTIFICATIONS_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_notifications_percent" {
  description = "FEATURE_NOTIFICATIONS_PERCENT: 0-100, only meaningful when feature_notifications = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_notifications_percent >= 0 && var.feature_notifications_percent <= 100 && floor(var.feature_notifications_percent) == var.feature_notifications_percent
    error_message = "feature_notifications_percent must be an integer 0-100."
  }
}

variable "feature_reports" {
  description = "FEATURE_REPORTS rollout mode for ReportContent (ADR-0016): off | allowlist | percent | on. Default off; ramp deliberately."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_reports)
    error_message = "feature_reports must be one of: off, allowlist, percent, on."
  }
}

variable "feature_reports_allowlist" {
  description = "FEATURE_REPORTS_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_reports_percent" {
  description = "FEATURE_REPORTS_PERCENT: 0-100, only meaningful when feature_reports = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_reports_percent >= 0 && var.feature_reports_percent <= 100 && floor(var.feature_reports_percent) == var.feature_reports_percent
    error_message = "feature_reports_percent must be an integer 0-100."
  }
}

variable "feature_removed_ids" {
  description = "FEATURE_REMOVED_IDS rollout mode for TimelineService removed_ids (ADR-0016 D10): off | allowlist | percent | on. Default off. Suspending an account with 50+ posts resets every client's cached feeds once."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_removed_ids)
    error_message = "feature_removed_ids must be one of: off, allowlist, percent, on."
  }
}

variable "feature_removed_ids_allowlist" {
  description = "FEATURE_REMOVED_IDS_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_removed_ids_percent" {
  description = "FEATURE_REMOVED_IDS_PERCENT: 0-100, only meaningful when feature_removed_ids = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_removed_ids_percent >= 0 && var.feature_removed_ids_percent <= 100 && floor(var.feature_removed_ids_percent) == var.feature_removed_ids_percent
    error_message = "feature_removed_ids_percent must be an integer 0-100."
  }
}

variable "feature_media" {
  description = "FEATURE_MEDIA rollout mode for media uploads (P4, ADR-0005). Off keeps CreateUploadUrl/CompleteUpload closed; Vision spend only starts once on: off | allowlist | percent | on. Default off; ramp deliberately."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_media)
    error_message = "feature_media must be one of: off, allowlist, percent, on."
  }
}

variable "feature_media_allowlist" {
  description = "FEATURE_MEDIA_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_media_percent" {
  description = "FEATURE_MEDIA_PERCENT: 0-100, only meaningful when feature_media = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_media_percent >= 0 && var.feature_media_percent <= 100 && floor(var.feature_media_percent) == var.feature_media_percent
    error_message = "feature_media_percent must be an integer 0-100."
  }
}

variable "feature_engagement" {
  description = "FEATURE_ENGAGEMENT rollout mode for likes / reposts / quotes (P5): off | allowlist | percent | on. Default off; ramp deliberately."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_engagement)
    error_message = "feature_engagement must be one of: off, allowlist, percent, on."
  }
}

variable "feature_engagement_allowlist" {
  description = "FEATURE_ENGAGEMENT_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_engagement_percent" {
  description = "FEATURE_ENGAGEMENT_PERCENT: 0-100, only meaningful when feature_engagement = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_engagement_percent >= 0 && var.feature_engagement_percent <= 100 && floor(var.feature_engagement_percent) == var.feature_engagement_percent
    error_message = "feature_engagement_percent must be an integer 0-100."
  }
}

variable "feature_quotes" {
  description = "FEATURE_QUOTES rollout mode for quote CREATION (additionally requires feature_engagement): off | allowlist | percent | on. Default off; ramp deliberately."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_quotes)
    error_message = "feature_quotes must be one of: off, allowlist, percent, on."
  }
}

variable "feature_quotes_allowlist" {
  description = "FEATURE_QUOTES_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_quotes_percent" {
  description = "FEATURE_QUOTES_PERCENT: 0-100, only meaningful when feature_quotes = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_quotes_percent >= 0 && var.feature_quotes_percent <= 100 && floor(var.feature_quotes_percent) == var.feature_quotes_percent
    error_message = "feature_quotes_percent must be an integer 0-100."
  }
}

variable "feature_bookmarks" {
  description = "FEATURE_BOOKMARKS rollout mode for bookmarks (ADR-0023; AddBookmark needs it on for the caller, List and Remove only need it not off): off | allowlist | percent | on. Default off; ramp deliberately."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_bookmarks)
    error_message = "feature_bookmarks must be one of: off, allowlist, percent, on."
  }
}

variable "feature_bookmarks_allowlist" {
  description = "FEATURE_BOOKMARKS_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_bookmarks_percent" {
  description = "FEATURE_BOOKMARKS_PERCENT: 0-100, only meaningful when feature_bookmarks = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_bookmarks_percent >= 0 && var.feature_bookmarks_percent <= 100 && floor(var.feature_bookmarks_percent) == var.feature_bookmarks_percent
    error_message = "feature_bookmarks_percent must be an integer 0-100."
  }
}

variable "feature_messaging" {
  description = "FEATURE_MESSAGING rollout mode for direct messages (ADR-0027 D6; SendMessage and AcceptMessageRequest need it on for the caller, the list, read and delete RPCs only need it not off): off | allowlist | percent | on. Default off; ramp deliberately."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_messaging)
    error_message = "feature_messaging must be one of: off, allowlist, percent, on."
  }
}

variable "feature_messaging_allowlist" {
  description = "FEATURE_MESSAGING_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_messaging_percent" {
  description = "FEATURE_MESSAGING_PERCENT: 0-100, only meaningful when feature_messaging = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_messaging_percent >= 0 && var.feature_messaging_percent <= 100 && floor(var.feature_messaging_percent) == var.feature_messaging_percent
    error_message = "feature_messaging_percent must be an integer 0-100."
  }
}

variable "feature_lists" {
  description = "FEATURE_LISTS rollout mode for Lists and custom Home tabs (ADR-0030 D9; gates every ListService RPC, GetListTimeline, SetHomeTabs LIST entries and GetMe.home_tabs): off | allowlist | percent | on. Default off; ramp deliberately."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_lists)
    error_message = "feature_lists must be one of: off, allowlist, percent, on."
  }
}

variable "feature_lists_allowlist" {
  description = "FEATURE_LISTS_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_lists_percent" {
  description = "FEATURE_LISTS_PERCENT: 0-100, only meaningful when feature_lists = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_lists_percent >= 0 && var.feature_lists_percent <= 100 && floor(var.feature_lists_percent) == var.feature_lists_percent
    error_message = "feature_lists_percent must be an integer 0-100."
  }
}

variable "feature_communities" {
  description = "FEATURE_COMMUNITIES rollout mode for Communities (ADR-0031 D10; gates every CommunityService RPC, GetCommunityTimeline, CreatePost.community_id and the COMMUNITY entries of SetHomeTabs and GetMe.home_tabs): off | allowlist | percent | on. Default off; ramp deliberately, never ahead of lists."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_communities)
    error_message = "feature_communities must be one of: off, allowlist, percent, on."
  }
}

variable "feature_communities_allowlist" {
  description = "FEATURE_COMMUNITIES_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_communities_percent" {
  description = "FEATURE_COMMUNITIES_PERCENT: 0-100, only meaningful when feature_communities = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_communities_percent >= 0 && var.feature_communities_percent <= 100 && floor(var.feature_communities_percent) == var.feature_communities_percent
    error_message = "feature_communities_percent must be an integer 0-100."
  }
}

variable "feature_beacons" {
  description = "FEATURE_BEACONS rollout mode for Beacons/Plans (docs/beacons-plan.md; gates every BeaconService RPC): off | allowlist | percent | on. Default on in dev (ADR-0034 §4: Plans is never turned off); set off as the kill switch. A community-audience plan still needs FEATURE_COMMUNITIES for the caller."
  type        = string
  default     = "on"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_beacons)
    error_message = "feature_beacons must be one of: off, allowlist, percent, on."
  }
}

variable "feature_beacons_allowlist" {
  description = "FEATURE_BEACONS_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_beacons_percent" {
  description = "FEATURE_BEACONS_PERCENT: 0-100, only meaningful when feature_beacons = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_beacons_percent >= 0 && var.feature_beacons_percent <= 100 && floor(var.feature_beacons_percent) == var.feature_beacons_percent
    error_message = "feature_beacons_percent must be an integer 0-100."
  }
}

variable "community_creators" {
  description = "COMMUNITY_CREATORS: comma-separated Firebase uids allowed to call CreateCommunity (ADR-0031 D10, F1; not a secret). At most 10, each 1-128 characters of [A-Za-z0-9-]; the API refuses to start otherwise. Default empty: nobody can create a community."
  type        = string
  default     = ""

  validation {
    condition     = length(compact(split(",", var.community_creators))) <= 10
    error_message = "community_creators lists at most 10 uids."
  }
}

variable "community_creation" {
  description = "COMMUNITY_CREATION: allowlist (only COMMUNITY_CREATORS may create) or open (anyone with the communities flag, past the open-creation guards: not protected, account at least 7 days old, one create per 24 h). Dev runs open so it can be tried before prod."
  type        = string
  default     = "open"

  validation {
    condition     = contains(["allowlist", "open"], var.community_creation)
    error_message = "community_creation must be allowlist or open."
  }
}

variable "feature_profile_extras" {
  description = "FEATURE_PROFILE_EXTRAS rollout mode for profile_extras (ADR-0024 D9; gates the UpdateProfile location, website and pin fields): off | allowlist | percent | on. Default off; ramp deliberately."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_profile_extras)
    error_message = "feature_profile_extras must be one of: off, allowlist, percent, on."
  }
}

variable "feature_profile_extras_allowlist" {
  description = "FEATURE_PROFILE_EXTRAS_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_profile_extras_percent" {
  description = "FEATURE_PROFILE_EXTRAS_PERCENT: 0-100, only meaningful when feature_profile_extras = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_profile_extras_percent >= 0 && var.feature_profile_extras_percent <= 100 && floor(var.feature_profile_extras_percent) == var.feature_profile_extras_percent
    error_message = "feature_profile_extras_percent must be an integer 0-100."
  }
}

variable "feature_profile_tabs" {
  description = "FEATURE_PROFILE_TABS rollout mode for profile_tabs (ADR-0024 D9; gates GetUserTimeline tab MEDIA and REPOSTS): off | allowlist | percent | on. Default off; ramp deliberately."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_profile_tabs)
    error_message = "feature_profile_tabs must be one of: off, allowlist, percent, on."
  }
}

variable "feature_profile_tabs_allowlist" {
  description = "FEATURE_PROFILE_TABS_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_profile_tabs_percent" {
  description = "FEATURE_PROFILE_TABS_PERCENT: 0-100, only meaningful when feature_profile_tabs = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_profile_tabs_percent >= 0 && var.feature_profile_tabs_percent <= 100 && floor(var.feature_profile_tabs_percent) == var.feature_profile_tabs_percent
    error_message = "feature_profile_tabs_percent must be an integer 0-100."
  }
}

variable "feature_likes_list" {
  description = "FEATURE_LIKES_LIST rollout mode for likes_list (ADR-0024 D9; gates ListLikedPosts): off | allowlist | percent | on. Default off; ramp deliberately."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_likes_list)
    error_message = "feature_likes_list must be one of: off, allowlist, percent, on."
  }
}

variable "feature_likes_list_allowlist" {
  description = "FEATURE_LIKES_LIST_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_likes_list_percent" {
  description = "FEATURE_LIKES_LIST_PERCENT: 0-100, only meaningful when feature_likes_list = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_likes_list_percent >= 0 && var.feature_likes_list_percent <= 100 && floor(var.feature_likes_list_percent) == var.feature_likes_list_percent
    error_message = "feature_likes_list_percent must be an integer 0-100."
  }
}

variable "feature_follow_suggestions" {
  description = "FEATURE_FOLLOW_SUGGESTIONS rollout mode for follow_suggestions (ADR-0024 D9; gates ListSuggestedUsers (also needs graph)): off | allowlist | percent | on. Default off; ramp deliberately."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_follow_suggestions)
    error_message = "feature_follow_suggestions must be one of: off, allowlist, percent, on."
  }
}

variable "feature_follow_suggestions_allowlist" {
  description = "FEATURE_FOLLOW_SUGGESTIONS_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_follow_suggestions_percent" {
  description = "FEATURE_FOLLOW_SUGGESTIONS_PERCENT: 0-100, only meaningful when feature_follow_suggestions = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_follow_suggestions_percent >= 0 && var.feature_follow_suggestions_percent <= 100 && floor(var.feature_follow_suggestions_percent) == var.feature_follow_suggestions_percent
    error_message = "feature_follow_suggestions_percent must be an integer 0-100."
  }
}

variable "feature_private_accounts" {
  description = "FEATURE_PRIVATE_ACCOUNTS rollout mode for private_accounts (ADR-0025 D12; gates UpdateProfile(is_private=true) for the caller, and ListFollowRequests / RespondToFollowRequest unless the caller is protected): off | allowlist | percent | on. Default off. Ceiling in scripts/promotion/flag-ceiling.json: dev allowlist of at most 3, no prod raise."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_private_accounts)
    error_message = "feature_private_accounts must be one of: off, allowlist, percent, on."
  }
}

variable "feature_private_accounts_allowlist" {
  description = "FEATURE_PRIVATE_ACCOUNTS_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_private_accounts_percent" {
  description = "FEATURE_PRIVATE_ACCOUNTS_PERCENT: 0-100, only meaningful when feature_private_accounts = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_private_accounts_percent >= 0 && var.feature_private_accounts_percent <= 100 && floor(var.feature_private_accounts_percent) == var.feature_private_accounts_percent
    error_message = "feature_private_accounts_percent must be an integer 0-100."
  }
}

variable "suggested_user_ids" {
  description = "SUGGESTED_USER_IDS: comma-separated Firebase uids of the curated 'who to follow' fallback (ADR-0024 D8), at most 20, not a secret. Empty = no curated fallback."
  type        = string
  default     = ""

  validation {
    condition     = can(regex("^([A-Za-z0-9-]{1,128}(,[A-Za-z0-9-]{1,128})*)?$", var.suggested_user_ids))
    error_message = "suggested_user_ids must be comma-separated uids of [A-Za-z0-9-] (1-128 characters each), with no spaces."
  }

  validation {
    condition     = var.suggested_user_ids == "" || length(split(",", var.suggested_user_ids)) <= 20
    error_message = "suggested_user_ids may list at most 20 uids."
  }
}

variable "profile_media_retire" {
  description = "PROFILE_MEDIA_RETIRE (ADR-0024 Amendment 1 A4): which replaced or removed profile images the API deletes 24-48 h later. off = nothing | all (avatars, the default since the media audit of 2026-12-13: replaced avatars otherwise live forever). The legacy value banner is still accepted and means off (the profile banner was removed; it never covered avatars). Per-project retention, not a cohort flag. Set all only after the media bucket's customTime lifecycle rule (modules/media-buckets) is applied in this project (a tagged object without the rule outlives its TTL'd media document and escapes the account eraser) and after the app release that shows a placeholder for an avatar that no longer loads."
  type        = string
  default     = "all"

  validation {
    condition     = contains(["off", "banner", "all"], var.profile_media_retire)
    error_message = "profile_media_retire must be one of: off, all, or the legacy banner (= off) (backend/pkg/platform/config/modes.go)."
  }
}

variable "media_orphan_sweep" {
  description = "MEDIA_ORPHAN_SWEEP: the media orphan sweep's kill switch. off = nothing | mark = mark unattached READY images and restore held ones, never delete (soak; the default since the media audit of 2026-12-13) | delete = also delete marked images at least 12 h later. Per-project operations config, not a cohort flag. Raise to delete only after a mark-only soak in this project."
  type        = string
  default     = "mark"

  validation {
    condition     = contains(["off", "mark", "delete"], var.media_orphan_sweep)
    error_message = "media_orphan_sweep must be one of: off, mark, delete (backend/pkg/platform/config/modes.go)."
  }
}

variable "feature_shells" {
  description = "FEATURE_SHELLS rollout mode for the W8 coming-soon pages (client-only; Creator tools, Premium, Advertise, Calls and their entries): off | allowlist | percent | on. Default off; ramp deliberately."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_shells)
    error_message = "feature_shells must be one of: off, allowlist, percent, on."
  }
}

variable "feature_shells_allowlist" {
  description = "FEATURE_SHELLS_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_shells_percent" {
  description = "FEATURE_SHELLS_PERCENT: 0-100, only meaningful when feature_shells = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_shells_percent >= 0 && var.feature_shells_percent <= 100 && floor(var.feature_shells_percent) == var.feature_shells_percent
    error_message = "feature_shells_percent must be an integer 0-100."
  }
}

variable "feature_content_disclosure" {
  description = "FEATURE_CONTENT_DISCLOSURE rollout mode for setting paid_partnership / made_with_ai on CreatePost (ADR-0021 D3): off | allowlist | percent | on. Default off; leaves off only after 100% of traffic is on a revision that stores the labels (ADR-0021 L-1)."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_content_disclosure)
    error_message = "feature_content_disclosure must be one of: off, allowlist, percent, on."
  }
}

variable "feature_content_disclosure_allowlist" {
  description = "FEATURE_CONTENT_DISCLOSURE_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_content_disclosure_percent" {
  description = "FEATURE_CONTENT_DISCLOSURE_PERCENT: 0-100, only meaningful when feature_content_disclosure = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_content_disclosure_percent >= 0 && var.feature_content_disclosure_percent <= 100 && floor(var.feature_content_disclosure_percent) == var.feature_content_disclosure_percent
    error_message = "feature_content_disclosure_percent must be an integer 0-100."
  }
}

variable "feature_reply_audience" {
  description = "FEATURE_REPLY_AUDIENCE rollout mode for setting a reply_policy on CreatePost (ADR-0021 D2); enforcement of a stored policy is never gated: off | allowlist | percent | on. Default off; leaves off only after 100% of traffic is on a revision that stores and enforces the policy (ADR-0021 L-1)."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_reply_audience)
    error_message = "feature_reply_audience must be one of: off, allowlist, percent, on."
  }
}

variable "feature_reply_audience_allowlist" {
  description = "FEATURE_REPLY_AUDIENCE_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_reply_audience_percent" {
  description = "FEATURE_REPLY_AUDIENCE_PERCENT: 0-100, only meaningful when feature_reply_audience = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_reply_audience_percent >= 0 && var.feature_reply_audience_percent <= 100 && floor(var.feature_reply_audience_percent) == var.feature_reply_audience_percent
    error_message = "feature_reply_audience_percent must be an integer 0-100."
  }
}

variable "feature_scheduled_posts" {
  description = "FEATURE_SCHEDULED_POSTS rollout mode for SchedulePost, ListScheduledPosts, CancelScheduledPost and the publish sweep (ADR-0021 D4): off | allowlist | percent | on. Default off; leaves off only after 100% of traffic is on a revision that stores scheduled posts (ADR-0021 L-1)."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_scheduled_posts)
    error_message = "feature_scheduled_posts must be one of: off, allowlist, percent, on."
  }
}

variable "feature_scheduled_posts_allowlist" {
  description = "FEATURE_SCHEDULED_POSTS_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_scheduled_posts_percent" {
  description = "FEATURE_SCHEDULED_POSTS_PERCENT: 0-100, only meaningful when feature_scheduled_posts = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_scheduled_posts_percent >= 0 && var.feature_scheduled_posts_percent <= 100 && floor(var.feature_scheduled_posts_percent) == var.feature_scheduled_posts_percent
    error_message = "feature_scheduled_posts_percent must be an integer 0-100."
  }
}

variable "feature_replies" {
  description = "FEATURE_REPLIES rollout mode for replies and GetThread (P3): off | allowlist | percent | on. Default off; ramp deliberately."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_replies)
    error_message = "feature_replies must be one of: off, allowlist, percent, on."
  }
}

variable "feature_replies_allowlist" {
  description = "FEATURE_REPLIES_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_replies_percent" {
  description = "FEATURE_REPLIES_PERCENT: 0-100, only meaningful when feature_replies = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_replies_percent >= 0 && var.feature_replies_percent <= 100 && floor(var.feature_replies_percent) == var.feature_replies_percent
    error_message = "feature_replies_percent must be an integer 0-100."
  }
}

variable "feature_profile_snapshot" {
  description = "FEATURE_PROFILE_SNAPSHOT rollout mode for profile snapshot refresh job and snapshot edits: off | allowlist | percent | on. Default off; ramp deliberately."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_profile_snapshot)
    error_message = "feature_profile_snapshot must be one of: off, allowlist, percent, on."
  }
}

variable "feature_profile_snapshot_allowlist" {
  description = "FEATURE_PROFILE_SNAPSHOT_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_profile_snapshot_percent" {
  description = "FEATURE_PROFILE_SNAPSHOT_PERCENT: 0-100, only meaningful when feature_profile_snapshot = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_profile_snapshot_percent >= 0 && var.feature_profile_snapshot_percent <= 100 && floor(var.feature_profile_snapshot_percent) == var.feature_profile_snapshot_percent
    error_message = "feature_profile_snapshot_percent must be an integer 0-100."
  }
}

variable "feature_verified_ticks" {
  description = "FEATURE_VERIFIED_TICKS rollout mode for the verified ticks on accounts (brand gold, paid-subscriber teal): off | allowlist | percent | on. Default off; ramp deliberately."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_verified_ticks)
    error_message = "feature_verified_ticks must be one of: off, allowlist, percent, on."
  }
}

variable "feature_verified_ticks_allowlist" {
  description = "FEATURE_VERIFIED_TICKS_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_verified_ticks_percent" {
  description = "FEATURE_VERIFIED_TICKS_PERCENT: 0-100, only meaningful when feature_verified_ticks = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_verified_ticks_percent >= 0 && var.feature_verified_ticks_percent <= 100 && floor(var.feature_verified_ticks_percent) == var.feature_verified_ticks_percent
    error_message = "feature_verified_ticks_percent must be an integer 0-100."
  }
}

# ---- Manual cron testing in dev (security review L-5). OPT-IN: both default to "" and create nothing. Dev only:
# envs/prod has no such variable on purpose. Whether to set them is the founder's decision.

variable "cron_test_invoker" {
  description = "The one person allowed to mint an OIDC identity token for the dev pubsub-push service account, to curl a cron route by hand (ADR-0021 D1), as \"user:someone@example.com\". Empty (default) = no grant is created. Needs cron_test_invoker_expiry. Service accounts, groups, domains, allUsers and allAuthenticatedUsers are refused: a service account would hand the grant to everything that can act as it (security review L-2)."
  type        = string
  default     = ""

  validation {
    condition     = var.cron_test_invoker == "" || can(regex("^user:[^@[:space:]:]+@[^@[:space:]:]+$", var.cron_test_invoker))
    error_message = "cron_test_invoker must be empty or a single person such as \"user:someone@example.com\" (no serviceAccount:, group:, domain:, allUsers or allAuthenticatedUsers)."
  }
}

variable "cron_test_invoker_expiry" {
  description = "UTC timestamp in the exact form \"2026-11-24T00:00:00Z\" after which the cron_test_invoker grant stops working (IAM condition request.time < expiry). Required whenever cron_test_invoker is set. The resource's precondition refuses an expiry that is already past or more than 31 days after the plan (30 days is the intended maximum, one day of slack). Empty (default) = no grant."
  type        = string
  default     = ""

  validation {
    condition     = var.cron_test_invoker_expiry == "" || (can(regex("^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$", var.cron_test_invoker_expiry)) && can(timeadd(var.cron_test_invoker_expiry, "0s")))
    error_message = "cron_test_invoker_expiry must be a UTC timestamp in the form \"2026-11-24T00:00:00Z\" (no offsets, no fractions)."
  }

  validation {
    condition     = var.cron_test_invoker == "" || var.cron_test_invoker_expiry != ""
    error_message = "cron_test_invoker_expiry is required when cron_test_invoker is set: an unbounded grant is not allowed."
  }
}

variable "feature_search" {
  description = "FEATURE_SEARCH rollout mode for search (ADR-0028 D8; gates SearchPeople and SearchPosts per caller): off | allowlist | percent | on. Default off. Ceiling in scripts/promotion/flag-ceiling.json: dev allowlist of at most 6, no prod raise."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_search)
    error_message = "feature_search must be one of: off, allowlist, percent, on."
  }
}

variable "feature_search_allowlist" {
  description = "FEATURE_SEARCH_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_search_percent" {
  description = "FEATURE_SEARCH_PERCENT: 0-100, only meaningful when feature_search = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_search_percent >= 0 && var.feature_search_percent <= 100 && floor(var.feature_search_percent) == var.feature_search_percent
    error_message = "feature_search_percent must be an integer 0-100."
  }
}

variable "feature_trends" {
  description = "FEATURE_TRENDS rollout mode for trends (ADR-0028 D8; gates GetTrends per caller and the trends refresh step (never ramps ahead of search)): off | allowlist | percent | on. Default off. Ceiling in scripts/promotion/flag-ceiling.json: dev allowlist of at most 6, no prod raise."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_trends)
    error_message = "feature_trends must be one of: off, allowlist, percent, on."
  }
}

variable "feature_trends_allowlist" {
  description = "FEATURE_TRENDS_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_trends_percent" {
  description = "FEATURE_TRENDS_PERCENT: 0-100, only meaningful when feature_trends = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_trends_percent >= 0 && var.feature_trends_percent <= 100 && floor(var.feature_trends_percent) == var.feature_trends_percent
    error_message = "feature_trends_percent must be an integer 0-100."
  }
}

variable "feature_trending_media" {
  description = "FEATURE_TRENDING_MEDIA rollout mode for the Trending page's global media feed (ExploreMedia; gates it per caller, after search; never ramps ahead of search): off | allowlist | percent | on. Default off. Ceiling in scripts/promotion/flag-ceiling.json: dev allowlist of at most 6, no prod raise."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_trending_media)
    error_message = "feature_trending_media must be one of: off, allowlist, percent, on."
  }
}

variable "feature_trending_media_allowlist" {
  description = "FEATURE_TRENDING_MEDIA_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_trending_media_percent" {
  description = "FEATURE_TRENDING_MEDIA_PERCENT: 0-100, only meaningful when feature_trending_media = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_trending_media_percent >= 0 && var.feature_trending_media_percent <= 100 && floor(var.feature_trending_media_percent) == var.feature_trending_media_percent
    error_message = "feature_trending_media_percent must be an integer 0-100."
  }
}

variable "feature_trending_posts" {
  description = "FEATURE_TRENDING_POSTS rollout mode for the Trending page's global newest-posts feed (ExplorePosts; gates it per caller, after search; never ramps ahead of search): off | allowlist | percent | on. Default off. Ceiling in scripts/promotion/flag-ceiling.json: dev allowlist of at most 6, no prod raise."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_trending_posts)
    error_message = "feature_trending_posts must be one of: off, allowlist, percent, on."
  }
}

variable "feature_trending_posts_allowlist" {
  description = "FEATURE_TRENDING_POSTS_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_trending_posts_percent" {
  description = "FEATURE_TRENDING_POSTS_PERCENT: 0-100, only meaningful when feature_trending_posts = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_trending_posts_percent >= 0 && var.feature_trending_posts_percent <= 100 && floor(var.feature_trending_posts_percent) == var.feature_trending_posts_percent
    error_message = "feature_trending_posts_percent must be an integer 0-100."
  }
}

variable "feature_explore_feed" {
  description = "FEATURE_EXPLORE_FEED rollout mode for the Explore grid's personalised feed (ExploreFeed and MarkNotInterested; gates them per caller, after search; never ramps ahead of search): off | allowlist | percent | on. Default off. Ceiling in scripts/promotion/flag-ceiling.json: dev allowlist of at most 6, no prod raise."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_explore_feed)
    error_message = "feature_explore_feed must be one of: off, allowlist, percent, on."
  }
}

variable "feature_explore_feed_allowlist" {
  description = "FEATURE_EXPLORE_FEED_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_explore_feed_percent" {
  description = "FEATURE_EXPLORE_FEED_PERCENT: 0-100, only meaningful when feature_explore_feed = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_explore_feed_percent >= 0 && var.feature_explore_feed_percent <= 100 && floor(var.feature_explore_feed_percent) == var.feature_explore_feed_percent
    error_message = "feature_explore_feed_percent must be an integer 0-100."
  }
}

variable "feature_groups" {
  description = "FEATURE_GROUPS rollout mode for plaintext group chats (the MessagingService group RPCs; checked after messaging, never ramps ahead of it): off | allowlist | percent | on. Default off. Ceiling in scripts/promotion/flag-ceiling.json: dev allowlist of at most 6, no prod raise."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_groups)
    error_message = "feature_groups must be one of: off, allowlist, percent, on."
  }
}

variable "feature_groups_allowlist" {
  description = "FEATURE_GROUPS_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_groups_percent" {
  description = "FEATURE_GROUPS_PERCENT: 0-100, only meaningful when feature_groups = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_groups_percent >= 0 && var.feature_groups_percent <= 100 && floor(var.feature_groups_percent) == var.feature_groups_percent
    error_message = "feature_groups_percent must be an integer 0-100."
  }
}

variable "feature_groups_reset" {
  description = "FEATURE_GROUPS_RESET rollout mode for ResetGroupEncryption alone (an admin starts an encrypted group's encryption again; checked after, and coupled to, groups): off | allowlist | percent | on. Default off. Turn it on only once every app build in use follows a new generation (messaging P0.3). Ceiling in scripts/promotion/flag-ceiling.json: dev on."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_groups_reset)
    error_message = "feature_groups_reset must be one of: off, allowlist, percent, on."
  }
}

variable "feature_groups_reset_allowlist" {
  description = "FEATURE_GROUPS_RESET_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_groups_reset_percent" {
  description = "FEATURE_GROUPS_RESET_PERCENT: 0-100, only meaningful when feature_groups_reset = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_groups_reset_percent >= 0 && var.feature_groups_reset_percent <= 100 && floor(var.feature_groups_reset_percent) == var.feature_groups_reset_percent
    error_message = "feature_groups_reset_percent must be an integer 0-100."
  }
}

variable "feature_dm_replies" {
  description = "FEATURE_DM_REPLIES rollout mode for replies in encrypted one-to-one chats (whether the app offers to start one; no RPC checks it, coupled to messaging): off | allowlist | percent | on. Default off. A received reply is shown in every mode. Ceiling in scripts/promotion/flag-ceiling.json: dev on."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_dm_replies)
    error_message = "feature_dm_replies must be one of: off, allowlist, percent, on."
  }
}

variable "feature_dm_replies_allowlist" {
  description = "FEATURE_DM_REPLIES_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_dm_replies_percent" {
  description = "FEATURE_DM_REPLIES_PERCENT: 0-100, only meaningful when feature_dm_replies = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_dm_replies_percent >= 0 && var.feature_dm_replies_percent <= 100 && floor(var.feature_dm_replies_percent) == var.feature_dm_replies_percent
    error_message = "feature_dm_replies_percent must be an integer 0-100."
  }
}

variable "feature_key_prune" {
  description = "FEATURE_KEY_PRUNE rollout mode for deleting private key packages nobody can use any more (the app does it; ListMyKeyPackages needs it, coupled to e2ee_dm): off | allowlist | percent | on. Default off. Ceiling in scripts/promotion/flag-ceiling.json: dev on."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_key_prune)
    error_message = "feature_key_prune must be one of: off, allowlist, percent, on."
  }
}

variable "feature_key_prune_allowlist" {
  description = "FEATURE_KEY_PRUNE_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_key_prune_percent" {
  description = "FEATURE_KEY_PRUNE_PERCENT: 0-100, only meaningful when feature_key_prune = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_key_prune_percent >= 0 && var.feature_key_prune_percent <= 100 && floor(var.feature_key_prune_percent) == var.feature_key_prune_percent
    error_message = "feature_key_prune_percent must be an integer 0-100."
  }
}

variable "feature_inbox_organize" {
  description = "FEATURE_INBOX_ORGANIZE rollout mode for pinning, archiving and timed mutes in the chat list (UpdateChatSettings, coupled to messaging): off | allowlist | percent | on. Default off. Ceiling in scripts/promotion/flag-ceiling.json: dev on."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_inbox_organize)
    error_message = "feature_inbox_organize must be one of: off, allowlist, percent, on."
  }
}

variable "feature_inbox_organize_allowlist" {
  description = "FEATURE_INBOX_ORGANIZE_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_inbox_organize_percent" {
  description = "FEATURE_INBOX_ORGANIZE_PERCENT: 0-100, only meaningful when feature_inbox_organize = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_inbox_organize_percent >= 0 && var.feature_inbox_organize_percent <= 100 && floor(var.feature_inbox_organize_percent) == var.feature_inbox_organize_percent
    error_message = "feature_inbox_organize_percent must be an integer 0-100."
  }
}

variable "feature_android_push_preview" {
  description = "FEATURE_ANDROID_PUSH_PREVIEW rollout mode for the text of a one-to-one message in its Android notification (the person turns it on on their phone; coupled to messaging): off | allowlist | percent | on. Default off. Ceiling in scripts/promotion/flag-ceiling.json: dev on."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_android_push_preview)
    error_message = "feature_android_push_preview must be one of: off, allowlist, percent, on."
  }
}

variable "feature_android_push_preview_allowlist" {
  description = "FEATURE_ANDROID_PUSH_PREVIEW_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_android_push_preview_percent" {
  description = "FEATURE_ANDROID_PUSH_PREVIEW_PERCENT: 0-100, only meaningful when feature_android_push_preview = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_android_push_preview_percent >= 0 && var.feature_android_push_preview_percent <= 100 && floor(var.feature_android_push_preview_percent) == var.feature_android_push_preview_percent
    error_message = "feature_android_push_preview_percent must be an integer 0-100."
  }
}

variable "feature_chat_voice" {
  description = "FEATURE_CHAT_VOICE rollout mode for voice messages in encrypted chats (recording them; a received one always plays; coupled to messaging and chat_media): off | allowlist | percent | on. Default off. Ceiling in scripts/promotion/flag-ceiling.json: dev on."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_chat_voice)
    error_message = "feature_chat_voice must be one of: off, allowlist, percent, on."
  }
}

variable "feature_chat_voice_allowlist" {
  description = "FEATURE_CHAT_VOICE_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_chat_voice_percent" {
  description = "FEATURE_CHAT_VOICE_PERCENT: 0-100, only meaningful when feature_chat_voice = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_chat_voice_percent >= 0 && var.feature_chat_voice_percent <= 100 && floor(var.feature_chat_voice_percent) == var.feature_chat_voice_percent
    error_message = "feature_chat_voice_percent must be an integer 0-100."
  }
}

variable "feature_chat_files" {
  description = "FEATURE_CHAT_FILES rollout mode for files in encrypted chats, up to 25 MB (the server allows the larger uploads with it; coupled to messaging and chat_media): off | allowlist | percent | on. Default off. Ceiling in scripts/promotion/flag-ceiling.json: dev on."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_chat_files)
    error_message = "feature_chat_files must be one of: off, allowlist, percent, on."
  }
}

variable "feature_chat_files_allowlist" {
  description = "FEATURE_CHAT_FILES_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_chat_files_percent" {
  description = "FEATURE_CHAT_FILES_PERCENT: 0-100, only meaningful when feature_chat_files = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_chat_files_percent >= 0 && var.feature_chat_files_percent <= 100 && floor(var.feature_chat_files_percent) == var.feature_chat_files_percent
    error_message = "feature_chat_files_percent must be an integer 0-100."
  }
}

variable "feature_chat_video" {
  description = "FEATURE_CHAT_VIDEO rollout mode for videos in encrypted chats, up to 5 minutes (the server allows uploads up to 96 MiB with it; coupled to messaging and chat_media): off | allowlist | percent | on. Default off. Ceiling in scripts/promotion/flag-ceiling.json: dev on."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_chat_video)
    error_message = "feature_chat_video must be one of: off, allowlist, percent, on."
  }
}

variable "feature_chat_video_allowlist" {
  description = "FEATURE_CHAT_VIDEO_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_chat_video_percent" {
  description = "FEATURE_CHAT_VIDEO_PERCENT: 0-100, only meaningful when feature_chat_video = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_chat_video_percent >= 0 && var.feature_chat_video_percent <= 100 && floor(var.feature_chat_video_percent) == var.feature_chat_video_percent
    error_message = "feature_chat_video_percent must be an integer 0-100."
  }
}

variable "feature_local_voice_transcribe" {
  description = "FEATURE_LOCAL_VOICE_TRANSCRIBE rollout mode for turning voice messages into text on the device (nothing of it reaches the server; coupled to messaging): off | allowlist | percent | on. Default off. Ceiling in scripts/promotion/flag-ceiling.json: dev on."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_local_voice_transcribe)
    error_message = "feature_local_voice_transcribe must be one of: off, allowlist, percent, on."
  }
}

variable "feature_local_voice_transcribe_allowlist" {
  description = "FEATURE_LOCAL_VOICE_TRANSCRIBE_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_local_voice_transcribe_percent" {
  description = "FEATURE_LOCAL_VOICE_TRANSCRIBE_PERCENT: 0-100, only meaningful when feature_local_voice_transcribe = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_local_voice_transcribe_percent >= 0 && var.feature_local_voice_transcribe_percent <= 100 && floor(var.feature_local_voice_transcribe_percent) == var.feature_local_voice_transcribe_percent
    error_message = "feature_local_voice_transcribe_percent must be an integer 0-100."
  }
}

variable "feature_local_video_captions" {
  description = "FEATURE_LOCAL_VIDEO_CAPTIONS rollout mode for making video captions on the device instead of on the server: off | allowlist | percent | on. Default off. Ceiling in scripts/promotion/flag-ceiling.json: dev on."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_local_video_captions)
    error_message = "feature_local_video_captions must be one of: off, allowlist, percent, on."
  }
}

variable "feature_local_video_captions_allowlist" {
  description = "FEATURE_LOCAL_VIDEO_CAPTIONS_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_local_video_captions_percent" {
  description = "FEATURE_LOCAL_VIDEO_CAPTIONS_PERCENT: 0-100, only meaningful when feature_local_video_captions = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_local_video_captions_percent >= 0 && var.feature_local_video_captions_percent <= 100 && floor(var.feature_local_video_captions_percent) == var.feature_local_video_captions_percent
    error_message = "feature_local_video_captions_percent must be an integer 0-100."
  }
}

variable "feature_local_dictation" {
  description = "FEATURE_LOCAL_DICTATION rollout mode for speaking instead of typing, recognised on the device: off | allowlist | percent | on. Default off. Ceiling in scripts/promotion/flag-ceiling.json: dev on."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_local_dictation)
    error_message = "feature_local_dictation must be one of: off, allowlist, percent, on."
  }
}

variable "feature_local_dictation_allowlist" {
  description = "FEATURE_LOCAL_DICTATION_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_local_dictation_percent" {
  description = "FEATURE_LOCAL_DICTATION_PERCENT: 0-100, only meaningful when feature_local_dictation = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_local_dictation_percent >= 0 && var.feature_local_dictation_percent <= 100 && floor(var.feature_local_dictation_percent) == var.feature_local_dictation_percent
    error_message = "feature_local_dictation_percent must be an integer 0-100."
  }
}

variable "feature_local_translation" {
  description = "FEATURE_LOCAL_TRANSLATION rollout mode for translating what was written down on the device, with Google ML Kit: off | allowlist | percent | on. Default off. Ceiling in scripts/promotion/flag-ceiling.json: dev on."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_local_translation)
    error_message = "feature_local_translation must be one of: off, allowlist, percent, on."
  }
}

variable "feature_local_translation_allowlist" {
  description = "FEATURE_LOCAL_TRANSLATION_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_local_translation_percent" {
  description = "FEATURE_LOCAL_TRANSLATION_PERCENT: 0-100, only meaningful when feature_local_translation = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_local_translation_percent >= 0 && var.feature_local_translation_percent <= 100 && floor(var.feature_local_translation_percent) == var.feature_local_translation_percent
    error_message = "feature_local_translation_percent must be an integer 0-100."
  }
}

variable "feature_message_forward" {
  description = "FEATURE_MESSAGE_FORWARD rollout mode for forwarding messages between encrypted chats (the app offers it; a received one says it was forwarded whatever the flag says): off | allowlist | percent | on. Default off. Ceiling in scripts/promotion/flag-ceiling.json: dev on."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_message_forward)
    error_message = "feature_message_forward must be one of: off, allowlist, percent, on."
  }
}

variable "feature_message_forward_allowlist" {
  description = "FEATURE_MESSAGE_FORWARD_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_message_forward_percent" {
  description = "FEATURE_MESSAGE_FORWARD_PERCENT: 0-100, only meaningful when feature_message_forward = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_message_forward_percent >= 0 && var.feature_message_forward_percent <= 100 && floor(var.feature_message_forward_percent) == var.feature_message_forward_percent
    error_message = "feature_message_forward_percent must be an integer 0-100."
  }
}

variable "feature_message_pin" {
  description = "FEATURE_MESSAGE_PIN rollout mode for pinned messages in encrypted chats (the app offers it; what others pinned shows whatever the flag says): off | allowlist | percent | on. Default off. Ceiling in scripts/promotion/flag-ceiling.json: dev on."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_message_pin)
    error_message = "feature_message_pin must be one of: off, allowlist, percent, on."
  }
}

variable "feature_message_pin_allowlist" {
  description = "FEATURE_MESSAGE_PIN_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_message_pin_percent" {
  description = "FEATURE_MESSAGE_PIN_PERCENT: 0-100, only meaningful when feature_message_pin = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_message_pin_percent >= 0 && var.feature_message_pin_percent <= 100 && floor(var.feature_message_pin_percent) == var.feature_message_pin_percent
    error_message = "feature_message_pin_percent must be an integer 0-100."
  }
}

variable "feature_timer_choices" {
  description = "FEATURE_TIMER_CHOICES rollout mode for more disappearing-message timers in encrypted chats: 1 hour, 8 hours and 30 days (the app offers them; every app applies the ones it is sent): off | allowlist | percent | on. Default off. Ceiling in scripts/promotion/flag-ceiling.json: dev on."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_timer_choices)
    error_message = "feature_timer_choices must be one of: off, allowlist, percent, on."
  }
}

variable "feature_timer_choices_allowlist" {
  description = "FEATURE_TIMER_CHOICES_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_timer_choices_percent" {
  description = "FEATURE_TIMER_CHOICES_PERCENT: 0-100, only meaningful when feature_timer_choices = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_timer_choices_percent >= 0 && var.feature_timer_choices_percent <= 100 && floor(var.feature_timer_choices_percent) == var.feature_timer_choices_percent
    error_message = "feature_timer_choices_percent must be an integer 0-100."
  }
}

variable "feature_groups_large" {
  description = "FEATURE_GROUPS_LARGE rollout mode for group chats of up to 64 people instead of 32 (for whoever makes or grows one; its members need nothing): off | allowlist | percent | on. Default off. Ceiling in scripts/promotion/flag-ceiling.json: dev on."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_groups_large)
    error_message = "feature_groups_large must be one of: off, allowlist, percent, on."
  }
}

variable "feature_groups_large_allowlist" {
  description = "FEATURE_GROUPS_LARGE_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_groups_large_percent" {
  description = "FEATURE_GROUPS_LARGE_PERCENT: 0-100, only meaningful when feature_groups_large = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_groups_large_percent >= 0 && var.feature_groups_large_percent <= 100 && floor(var.feature_groups_large_percent) == var.feature_groups_large_percent
    error_message = "feature_groups_large_percent must be an integer 0-100."
  }
}

variable "feature_history_transfer" {
  description = "FEATURE_HISTORY_TRANSFER rollout mode for sending the message history to a new device of the same person, encrypted between the two (needs an outside security review before prod): off | allowlist | percent | on. Default off. Ceiling in scripts/promotion/flag-ceiling.json: dev on."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_history_transfer)
    error_message = "feature_history_transfer must be one of: off, allowlist, percent, on."
  }
}

variable "feature_history_transfer_allowlist" {
  description = "FEATURE_HISTORY_TRANSFER_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_history_transfer_percent" {
  description = "FEATURE_HISTORY_TRANSFER_PERCENT: 0-100, only meaningful when feature_history_transfer = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_history_transfer_percent >= 0 && var.feature_history_transfer_percent <= 100 && floor(var.feature_history_transfer_percent) == var.feature_history_transfer_percent
    error_message = "feature_history_transfer_percent must be an integer 0-100."
  }
}

variable "feature_encrypted_backup" {
  description = "FEATURE_ENCRYPTED_BACKUP rollout mode for encrypted backups of the message history under a recovery code (needs an outside security review before prod): off | allowlist | percent | on. Default off. Ceiling in scripts/promotion/flag-ceiling.json: dev on."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_encrypted_backup)
    error_message = "feature_encrypted_backup must be one of: off, allowlist, percent, on."
  }
}

variable "feature_encrypted_backup_allowlist" {
  description = "FEATURE_ENCRYPTED_BACKUP_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_encrypted_backup_percent" {
  description = "FEATURE_ENCRYPTED_BACKUP_PERCENT: 0-100, only meaningful when feature_encrypted_backup = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_encrypted_backup_percent >= 0 && var.feature_encrypted_backup_percent <= 100 && floor(var.feature_encrypted_backup_percent) == var.feature_encrypted_backup_percent
    error_message = "feature_encrypted_backup_percent must be an integer 0-100."
  }
}

variable "feature_groups_outbox" {
  description = "FEATURE_GROUPS_OUTBOX rollout mode for the app's group outbox (an encrypted group's message is stored on the device before it is sent; no RPC checks it, coupled to groups): off | allowlist | percent | on. Default off. Before an app rollback turn it off first: what is queued still goes out. Ceiling in scripts/promotion/flag-ceiling.json: dev on."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_groups_outbox)
    error_message = "feature_groups_outbox must be one of: off, allowlist, percent, on."
  }
}

variable "feature_groups_outbox_allowlist" {
  description = "FEATURE_GROUPS_OUTBOX_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_groups_outbox_percent" {
  description = "FEATURE_GROUPS_OUTBOX_PERCENT: 0-100, only meaningful when feature_groups_outbox = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_groups_outbox_percent >= 0 && var.feature_groups_outbox_percent <= 100 && floor(var.feature_groups_outbox_percent) == var.feature_groups_outbox_percent
    error_message = "feature_groups_outbox_percent must be an integer 0-100."
  }
}

variable "feature_chat_media" {
  description = "FEATURE_CHAT_MEDIA rollout mode for encrypted chat images (CreateChatMediaUpload / GetChatMediaDownload; checked after messaging): off | allowlist | percent | on. Default off. Needs the chat-media bucket (modules/media-buckets) applied first. Ceiling in scripts/promotion/flag-ceiling.json: dev allowlist of at most 6, no prod raise."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_chat_media)
    error_message = "feature_chat_media must be one of: off, allowlist, percent, on."
  }
}

variable "feature_chat_media_allowlist" {
  description = "FEATURE_CHAT_MEDIA_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_chat_media_percent" {
  description = "FEATURE_CHAT_MEDIA_PERCENT: 0-100, only meaningful when feature_chat_media = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_chat_media_percent >= 0 && var.feature_chat_media_percent <= 100 && floor(var.feature_chat_media_percent) == var.feature_chat_media_percent
    error_message = "feature_chat_media_percent must be an integer 0-100."
  }
}

variable "feature_device_hold" {
  description = "FEATURE_DEVICE_HOLD rollout mode for the new-device hold (a new encryption device of a user who already has one gets no new messages for 24 h or until another device approves it; ApproveKeyDevice): off | allowlist | percent | on. Default off. Ceiling in scripts/promotion/flag-ceiling.json: on in dev (allowlist of at most 6) and in prod (allowlist of at most 6, percent up to 100; Keys audit K-5), with a rollback floor at #1314."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_device_hold)
    error_message = "feature_device_hold must be one of: off, allowlist, percent, on."
  }
}

variable "feature_device_hold_allowlist" {
  description = "FEATURE_DEVICE_HOLD_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_device_hold_percent" {
  description = "FEATURE_DEVICE_HOLD_PERCENT: 0-100, only meaningful when feature_device_hold = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_device_hold_percent >= 0 && var.feature_device_hold_percent <= 100 && floor(var.feature_device_hold_percent) == var.feature_device_hold_percent
    error_message = "feature_device_hold_percent must be an integer 0-100."
  }
}

variable "feature_keys_signed_writes" {
  description = "FEATURE_KEYS_SIGNED_WRITES rollout mode for device-signed key writes (Keys audit K-2: UploadKeyPackages and a SIGN_OUT RemoveKeyDevice need a proof signed by one of the user's devices, X-Dz-Device-Proof): off | allowlist | percent | on. Default off. Turn on only for users whose app builds sign. Ceiling in scripts/promotion/flag-ceiling.json: dev allowlist of at most 6, no prod raise."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_keys_signed_writes)
    error_message = "feature_keys_signed_writes must be one of: off, allowlist, percent, on."
  }
}

variable "feature_keys_signed_writes_allowlist" {
  description = "FEATURE_KEYS_SIGNED_WRITES_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_keys_signed_writes_percent" {
  description = "FEATURE_KEYS_SIGNED_WRITES_PERCENT: 0-100, only meaningful when feature_keys_signed_writes = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_keys_signed_writes_percent >= 0 && var.feature_keys_signed_writes_percent <= 100 && floor(var.feature_keys_signed_writes_percent) == var.feature_keys_signed_writes_percent
    error_message = "feature_keys_signed_writes_percent must be an integer 0-100."
  }
}

variable "feature_rankings" {
  description = "FEATURE_RANKINGS rollout mode for Regional Influencer Rankings (RankingService): off | allowlist | percent | on. Default off. Ceiling in scripts/promotion/flag-ceiling.json: dev allowlist of at most 6."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_rankings)
    error_message = "feature_rankings must be one of: off, allowlist, percent, on."
  }
}

variable "feature_rankings_allowlist" {
  description = "FEATURE_RANKINGS_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_rankings_percent" {
  description = "FEATURE_RANKINGS_PERCENT: 0-100, only meaningful when feature_rankings = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_rankings_percent >= 0 && var.feature_rankings_percent <= 100 && floor(var.feature_rankings_percent) == var.feature_rankings_percent
    error_message = "feature_rankings_percent must be an integer 0-100."
  }
}

variable "feature_web_preview" {
  description = "FEATURE_WEB_PREVIEW rollout mode for server-rendered public web previews and Open Graph cards: off | allowlist | percent | on. Default off. The pages are public, so any mode other than off serves them to everyone."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_web_preview)
    error_message = "feature_web_preview must be one of: off, allowlist, percent, on."
  }
}

variable "feature_web_preview_allowlist" {
  description = "FEATURE_WEB_PREVIEW_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_web_preview_percent" {
  description = "FEATURE_WEB_PREVIEW_PERCENT: 0-100, only meaningful when feature_web_preview = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_web_preview_percent >= 0 && var.feature_web_preview_percent <= 100 && floor(var.feature_web_preview_percent) == var.feature_web_preview_percent
    error_message = "feature_web_preview_percent must be an integer 0-100."
  }
}

variable "feature_public_ids" {
  description = "FEATURE_PUBLIC_IDS rollout mode for opaque public user ids: off | allowlist | percent | on. Default off. For every caller the flag is on for, the API replaces Firebase uids with opaque public ids on the wire, in requests and responses. Any mode other than off also makes the API mint a public id for every account at signup and on its first GetMe, whether or not the flag is on for that account. Before leaving off, read the warnings on feature_public_ids_allowlist (backfill and app build) and feature_public_ids_percent (do not use percent). Ceiling in scripts/promotion/flag-ceiling.json: dev allowlist of at most 6 entries, no prod raise; the on mode needs a reviewed ceiling change first, and the deploy validators refuse it until then."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_public_ids)
    error_message = "feature_public_ids must be one of: off, allowlist, percent, on."
  }
}

variable "feature_public_ids_allowlist" {
  description = "FEATURE_PUBLIC_IDS_ALLOWLIST: comma-separated Firebase uids (not a secret), at most 6 under the dev ceiling. Applies in allowlist and percent modes. Before this is set, run `opsctl backfill-public-ids` in this environment (with --dry-run first, then for real), so that every existing account has a public id. Every allowlisted account must already be on an app build that supports public ids: an older build sends raw uids and gets validation errors."
  type        = string
  default     = ""
}

variable "feature_public_ids_percent" {
  description = "FEATURE_PUBLIC_IDS_PERCENT: 0-100, only meaningful when feature_public_ids = percent. Do not use the percent mode for this flag: profile links break between users inside and outside the cohort. Leave this at 0; the dev ceiling allows no percent either."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_public_ids_percent >= 0 && var.feature_public_ids_percent <= 100 && floor(var.feature_public_ids_percent) == var.feature_public_ids_percent
    error_message = "feature_public_ids_percent must be an integer 0-100."
  }
}

variable "trends_min_authors" {
  description = "TRENDS_MIN_AUTHORS (ADR-0028 note 2026-10-31, W4-26): the fewest distinct established authors (ACTIVE, account at least TRENDS_MIN_ACCOUNT_AGE (trends_min_account_age) old) a hashtag needs to trend. Read at every trends refresh (hourly). Default 1 is the cold-start value for a fresh environment (a tag used by one established account trends). The owner-held terraform.tfvars overrides it: a `trends_min_authors = N` line there wins, so raise it there once there are enough users, and set it to 1 there to get cold-start behaviour in an environment whose tfvars still pins a higher value."
  type        = number
  default     = 1

  validation {
    condition     = var.trends_min_authors >= 1 && floor(var.trends_min_authors) == var.trends_min_authors
    error_message = "trends_min_authors must be an integer >= 1."
  }
}

variable "trends_min_account_age" {
  description = "TRENDS_MIN_ACCOUNT_AGE: how old an author account must be before its posts count towards a trend (the \"established account\" test of the trends refresh; younger accounts are not counted as authors). A Go duration greater than zero (for example 1h or 72h). The backend default is 72h. Dev default 1h is the launch value. Lowering it weakens the spam resistance of trends: a new account can create a trending tag sooner, so a batch of fresh accounts can push a tag into Popular. A low launch value is temporary (at launch every account is new, so with 72h the Popular list stays empty for three days): raise it back toward 72h once accounts have aged. The owner-held terraform.tfvars overrides the default: a `trends_min_account_age = \"72h\"` line there wins."
  type        = string
  default     = "1h"

  validation {
    condition     = can(regex("^0*[1-9][0-9]*(s|m|h)$", var.trends_min_account_age))
    error_message = "trends_min_account_age must be a Go duration greater than zero, such as 1h or 72h."
  }
}

variable "trends_max_posts_per_author" {
  description = "TRENDS_MAX_POSTS_PER_AUTHOR: the most posts one author adds to one hashtag's count in a refresh, so one account cannot make a tag trend by repetition. Default 5 (matches the backend default)."
  type        = number
  default     = 5

  validation {
    condition     = var.trends_max_posts_per_author >= 1 && floor(var.trends_max_posts_per_author) == var.trends_max_posts_per_author
    error_message = "trends_max_posts_per_author must be an integer >= 1."
  }
}

variable "trends_min_interval" {
  description = "TRENDS_MIN_INTERVAL: the shortest time between two trends refreshes; a run within it of the last list is skipped as fresh. Default 45m, below the hourly trends-refresh Scheduler cadence so a tick is never skipped, while a Scheduler retry or the 03:00 daily-maintenance step right after a good run still is. A Go duration (for example 45m). Keep it under the job interval (1 h)."
  type        = string
  default     = "45m"

  validation {
    condition     = can(regex("^[0-9]+(s|m|h)$", var.trends_min_interval))
    error_message = "trends_min_interval must be a Go duration such as 45m."
  }
}

variable "trends_denylist" {
  description = "TRENDS_DENYLIST (ADR-0028 note 2026-10-31, W4-25): comma-separated hashtag bodies (no leading #) that never trend. GetTrends drops them at serve time (live on the new revision within the 10 min instance copy) and the sweep drops them too. Entries are matched after NFKC, lower-casing and removing U+200C, U+200D and underscores, so one entry covers its variants. Not a secret. Default empty. To remove a tag at once without a deploy use `opsctl trends hide`.3)."
  type        = string
  default     = ""
}

variable "feature_polls" {
  description = "FEATURE_POLLS rollout mode for polls (ADR-0029 D12; gates creating a poll per caller; voting needs engagement per caller and polls not globally off; never ramps ahead of engagement; leaves off only once 100 percent of traffic is on a revision that stores and enforces polls, ADR-0021 L-1): off | allowlist | percent | on. Default off. Ceiling in scripts/promotion/flag-ceiling.json: dev allowlist of at most 6, no prod raise."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_polls)
    error_message = "feature_polls must be one of: off, allowlist, percent, on."
  }
}

variable "feature_polls_allowlist" {
  description = "FEATURE_POLLS_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_polls_percent" {
  description = "FEATURE_POLLS_PERCENT: 0-100, only meaningful when feature_polls = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_polls_percent >= 0 && var.feature_polls_percent <= 100 && floor(var.feature_polls_percent) == var.feature_polls_percent
    error_message = "feature_polls_percent must be an integer 0-100."
  }
}

variable "feature_drafts" {
  description = "FEATURE_DRAFTS rollout mode for drafts (ADR-0029 D12; client only, no RPC guard, mirrored to clients through GetMe.enabled_features): off | allowlist | percent | on. Default off. Ceiling in scripts/promotion/flag-ceiling.json: dev allowlist of at most 6, no prod raise."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_drafts)
    error_message = "feature_drafts must be one of: off, allowlist, percent, on."
  }
}

variable "feature_drafts_allowlist" {
  description = "FEATURE_DRAFTS_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_drafts_percent" {
  description = "FEATURE_DRAFTS_PERCENT: 0-100, only meaningful when feature_drafts = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_drafts_percent >= 0 && var.feature_drafts_percent <= 100 && floor(var.feature_drafts_percent) == var.feature_drafts_percent
    error_message = "feature_drafts_percent must be an integer 0-100."
  }
}

variable "feature_gif" {
  description = "FEATURE_GIF rollout mode for GIF (ADR-0029 D12; gates CreateUpload with image/gif and CreatePost with a GIF media doc; never ramps ahead of media; leaves off only once 100 percent of traffic is on a revision that enforces it): off | allowlist | percent | on. Default off. Ceiling in scripts/promotion/flag-ceiling.json: dev allowlist of at most 6, no prod raise."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_gif)
    error_message = "feature_gif must be one of: off, allowlist, percent, on."
  }
}

variable "feature_gif_allowlist" {
  description = "FEATURE_GIF_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_gif_percent" {
  description = "FEATURE_GIF_PERCENT: 0-100, only meaningful when feature_gif = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_gif_percent >= 0 && var.feature_gif_percent <= 100 && floor(var.feature_gif_percent) == var.feature_gif_percent
    error_message = "feature_gif_percent must be an integer 0-100."
  }
}

variable "feature_crash_reporting" {
  description = "FEATURE_CRASH_REPORTING rollout mode for client crash reporting (client-only, ADR-0032 D11; gates the crash switch and Firebase Crashlytics collection in the Android app, no RPC): off | allowlist | percent | on. Default off."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_crash_reporting)
    error_message = "feature_crash_reporting must be one of: off, allowlist, percent, on."
  }
}

variable "feature_crash_reporting_allowlist" {
  description = "FEATURE_CRASH_REPORTING_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_crash_reporting_percent" {
  description = "FEATURE_CRASH_REPORTING_PERCENT: 0-100, only meaningful when feature_crash_reporting = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_crash_reporting_percent >= 0 && var.feature_crash_reporting_percent <= 100 && floor(var.feature_crash_reporting_percent) == var.feature_crash_reporting_percent
    error_message = "feature_crash_reporting_percent must be an integer 0-100."
  }
}

variable "feature_analytics" {
  description = "FEATURE_ANALYTICS rollout mode for client usage analytics (client-only, ADR-0032 D11; gates the usage switch and Google Analytics for Firebase collection in the Android app, no RPC): off | allowlist | percent | on. Default off."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_analytics)
    error_message = "feature_analytics must be one of: off, allowlist, percent, on."
  }
}

variable "feature_analytics_allowlist" {
  description = "FEATURE_ANALYTICS_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_analytics_percent" {
  description = "FEATURE_ANALYTICS_PERCENT: 0-100, only meaningful when feature_analytics = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_analytics_percent >= 0 && var.feature_analytics_percent <= 100 && floor(var.feature_analytics_percent) == var.feature_analytics_percent
    error_message = "feature_analytics_percent must be an integer 0-100."
  }
}

variable "feature_community_member_search" {
  description = "FEATURE_COMMUNITY_MEMBER_SEARCH rollout mode for CommunityService SearchCommunityMembers (F36), checked after FEATURE_COMMUNITIES; never ramp ahead of it: off | allowlist | percent | on. Default off in every environment; ramp deliberately."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_community_member_search)
    error_message = "feature_community_member_search must be one of: off, allowlist, percent, on."
  }
}

variable "feature_community_member_search_allowlist" {
  description = "FEATURE_COMMUNITY_MEMBER_SEARCH_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_community_member_search_percent" {
  description = "FEATURE_COMMUNITY_MEMBER_SEARCH_PERCENT: 0-100, only meaningful when feature_community_member_search = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_community_member_search_percent >= 0 && var.feature_community_member_search_percent <= 100 && floor(var.feature_community_member_search_percent) == var.feature_community_member_search_percent
    error_message = "feature_community_member_search_percent must be an integer 0-100."
  }
}

variable "feature_post_beacon_embed" {
  description = "FEATURE_POST_BEACON_EMBED rollout mode for sharing a plan on a root post (CreatePostRequest.beacon_id; Post.beacon stripped while globally off); needs FEATURE_BEACONS on for the caller: off | allowlist | percent | on. Default off in every environment; ramp deliberately."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_post_beacon_embed)
    error_message = "feature_post_beacon_embed must be one of: off, allowlist, percent, on."
  }
}

variable "feature_post_beacon_embed_allowlist" {
  description = "FEATURE_POST_BEACON_EMBED_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_post_beacon_embed_percent" {
  description = "FEATURE_POST_BEACON_EMBED_PERCENT: 0-100, only meaningful when feature_post_beacon_embed = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_post_beacon_embed_percent >= 0 && var.feature_post_beacon_embed_percent <= 100 && floor(var.feature_post_beacon_embed_percent) == var.feature_post_beacon_embed_percent
    error_message = "feature_post_beacon_embed_percent must be an integer 0-100."
  }
}

variable "feature_chat_shared_plans" {
  description = "FEATURE_CHAT_SHARED_PLANS rollout mode for BeaconService.ListSharedBeacons, the 'plans you share' strip of a chat; needs FEATURE_BEACONS not globally off: off | allowlist | percent | on. Default off in every environment; ramp deliberately."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_chat_shared_plans)
    error_message = "feature_chat_shared_plans must be one of: off, allowlist, percent, on."
  }
}

variable "feature_chat_shared_plans_allowlist" {
  description = "FEATURE_CHAT_SHARED_PLANS_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_chat_shared_plans_percent" {
  description = "FEATURE_CHAT_SHARED_PLANS_PERCENT: 0-100, only meaningful when feature_chat_shared_plans = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_chat_shared_plans_percent >= 0 && var.feature_chat_shared_plans_percent <= 100 && floor(var.feature_chat_shared_plans_percent) == var.feature_chat_shared_plans_percent
    error_message = "feature_chat_shared_plans_percent must be an integer 0-100."
  }
}

variable "feature_beacon_quick_join" {
  description = "FEATURE_BEACON_QUICK_JOIN rollout mode for the one-tap join of a beacon: RequestToJoin with an empty note only when the organiser follows the caller (else note_required), and GetBeacon's quick_join_allowed; needs FEATURE_BEACONS on for the caller: off | allowlist | percent | on. Default off in every environment; ramp deliberately."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_beacon_quick_join)
    error_message = "feature_beacon_quick_join must be one of: off, allowlist, percent, on."
  }
}

variable "feature_beacon_quick_join_allowlist" {
  description = "FEATURE_BEACON_QUICK_JOIN_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_beacon_quick_join_percent" {
  description = "FEATURE_BEACON_QUICK_JOIN_PERCENT: 0-100, only meaningful when feature_beacon_quick_join = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_beacon_quick_join_percent >= 0 && var.feature_beacon_quick_join_percent <= 100 && floor(var.feature_beacon_quick_join_percent) == var.feature_beacon_quick_join_percent
    error_message = "feature_beacon_quick_join_percent must be an integer 0-100."
  }
}

variable "feature_read_receipts" {
  description = "FEATURE_READ_RECEIPTS rollout mode for read receipts (F3): UpdateProfile.read_receipts=true, the MarkConversationRead receipt and ListMessages peer_read_at; needs messaging for any effect: off | allowlist | percent | on. Default off in every environment; ramp deliberately."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_read_receipts)
    error_message = "feature_read_receipts must be one of: off, allowlist, percent, on."
  }
}

variable "feature_read_receipts_allowlist" {
  description = "FEATURE_READ_RECEIPTS_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_read_receipts_percent" {
  description = "FEATURE_READ_RECEIPTS_PERCENT: 0-100, only meaningful when feature_read_receipts = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_read_receipts_percent >= 0 && var.feature_read_receipts_percent <= 100 && floor(var.feature_read_receipts_percent) == var.feature_read_receipts_percent
    error_message = "feature_read_receipts_percent must be an integer 0-100."
  }
}

variable "feature_dm_policy" {
  description = "FEATURE_DM_POLICY rollout mode for the 'Who can message me' setting (F9): UpdateProfile.dm_policy=FOLLOWING_ONLY and SendMessage applying it; needs messaging for any effect: off | allowlist | percent | on. Default off in every environment; ramp deliberately."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_dm_policy)
    error_message = "feature_dm_policy must be one of: off, allowlist, percent, on."
  }
}

variable "feature_dm_policy_allowlist" {
  description = "FEATURE_DM_POLICY_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_dm_policy_percent" {
  description = "FEATURE_DM_POLICY_PERCENT: 0-100, only meaningful when feature_dm_policy = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_dm_policy_percent >= 0 && var.feature_dm_policy_percent <= 100 && floor(var.feature_dm_policy_percent) == var.feature_dm_policy_percent
    error_message = "feature_dm_policy_percent must be an integer 0-100."
  }
}

variable "feature_notification_prefs" {
  description = "FEATURE_NOTIFICATION_PREFS rollout mode for GetNotificationPrefs/UpdateNotificationPrefs; needs notifications for any effect: off | allowlist | percent | on. Default off in every environment; ramp deliberately."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_notification_prefs)
    error_message = "feature_notification_prefs must be one of: off, allowlist, percent, on."
  }
}

variable "feature_notification_prefs_allowlist" {
  description = "FEATURE_NOTIFICATION_PREFS_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_notification_prefs_percent" {
  description = "FEATURE_NOTIFICATION_PREFS_PERCENT: 0-100, only meaningful when feature_notification_prefs = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_notification_prefs_percent >= 0 && var.feature_notification_prefs_percent <= 100 && floor(var.feature_notification_prefs_percent) == var.feature_notification_prefs_percent
    error_message = "feature_notification_prefs_percent must be an integer 0-100."
  }
}

variable "feature_dm_post_share" {
  description = "FEATURE_DM_POST_SHARE rollout mode for sending a post in a direct message (SendMessageRequest.shared_post_id; every Message.shared_post card is unavailable while globally off); needs FEATURE_MESSAGING and FEATURE_POSTS on for the caller: off | allowlist | percent | on. Default off in every environment; ramp deliberately."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_dm_post_share)
    error_message = "feature_dm_post_share must be one of: off, allowlist, percent, on."
  }
}

variable "feature_dm_post_share_allowlist" {
  description = "FEATURE_DM_POST_SHARE_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_dm_post_share_percent" {
  description = "FEATURE_DM_POST_SHARE_PERCENT: 0-100, only meaningful when feature_dm_post_share = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_dm_post_share_percent >= 0 && var.feature_dm_post_share_percent <= 100 && floor(var.feature_dm_post_share_percent) == var.feature_dm_post_share_percent
    error_message = "feature_dm_post_share_percent must be an integer 0-100."
  }
}

variable "feature_dm_share_check" {
  description = "FEATURE_DM_SHARE_CHECK rollout mode for MessagingService.CheckPostShare (the server's share check for a post shared into an end-to-end encrypted conversation; read-only); needs FEATURE_MESSAGING, FEATURE_POSTS and FEATURE_DM_POST_SHARE on for the caller: off | allowlist | percent | on. Default off in every environment. Ceiling in scripts/promotion/flag-ceiling.json: dev allowlist of at most 6, prod off."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_dm_share_check)
    error_message = "feature_dm_share_check must be one of: off, allowlist, percent, on."
  }
}

variable "feature_dm_share_check_allowlist" {
  description = "FEATURE_DM_SHARE_CHECK_ALLOWLIST: comma-separated Firebase uids (not a secret), at most 6 under the dev ceiling. Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_dm_share_check_percent" {
  description = "FEATURE_DM_SHARE_CHECK_PERCENT: 0-100, only meaningful when feature_dm_share_check = percent. The dev ceiling allows no percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_dm_share_check_percent >= 0 && var.feature_dm_share_check_percent <= 100 && floor(var.feature_dm_share_check_percent) == var.feature_dm_share_check_percent
    error_message = "feature_dm_share_check_percent must be an integer 0-100."
  }
}

variable "feature_e2ee_dm" {
  description = "FEATURE_E2EE_DM rollout mode for end-to-end encrypted direct messages: gates the key directory (KeyService) and the encrypted-message RPCs for the caller, and makes the app create its local vault and register this device's keys: off | allowlist | percent | on. Default off in every environment. Any mode other than off also lets every caller use the read-only sync RPCs that are gated on the flag being not globally off. Ceiling in scripts/promotion/flag-ceiling.json: dev allowlist of at most 6, prod off. Signing out of an allowlisted account deletes that device's encrypted messages."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_e2ee_dm)
    error_message = "feature_e2ee_dm must be one of: off, allowlist, percent, on."
  }
}

variable "feature_e2ee_dm_allowlist" {
  description = "FEATURE_E2EE_DM_ALLOWLIST: comma-separated Firebase uids (not a secret), at most 6 under the dev ceiling. Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_e2ee_dm_percent" {
  description = "FEATURE_E2EE_DM_PERCENT: 0-100, only meaningful when feature_e2ee_dm = percent. The dev ceiling allows no percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_e2ee_dm_percent >= 0 && var.feature_e2ee_dm_percent <= 100 && floor(var.feature_e2ee_dm_percent) == var.feature_e2ee_dm_percent
    error_message = "feature_e2ee_dm_percent must be an integer 0-100."
  }
}

variable "feature_device_sign_out" {
  description = "FEATURE_DEVICE_SIGN_OUT rollout mode for the session cut (security audit H2): on for the remover, removing another device with reason REMOTE signs out every other session of the account; any mode other than off makes every RPC of every user check the account's stored cut (off = the emergency lever, nothing checked): off | allowlist | percent | on. Default off in every environment. Ceiling in scripts/promotion/flag-ceiling.json: dev allowlist of at most 6, prod off. Rollback floor: the image must be at or after the PR that added this flag while it is not off."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_device_sign_out)
    error_message = "feature_device_sign_out must be one of: off, allowlist, percent, on."
  }
}

variable "feature_device_sign_out_allowlist" {
  description = "FEATURE_DEVICE_SIGN_OUT_ALLOWLIST: comma-separated Firebase uids (not a secret), at most 6 under the dev ceiling. Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_device_sign_out_percent" {
  description = "FEATURE_DEVICE_SIGN_OUT_PERCENT: 0-100, only meaningful when feature_device_sign_out = percent. The dev ceiling allows no percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_device_sign_out_percent >= 0 && var.feature_device_sign_out_percent <= 100 && floor(var.feature_device_sign_out_percent) == var.feature_device_sign_out_percent
    error_message = "feature_device_sign_out_percent must be an integer 0-100."
  }
}

variable "feature_e2ee_required" {
  description = "FEATURE_E2EE_REQUIRED rollout mode (wire name e2ee_required, E2EE Plan 6 section 1.1): refuses every plaintext SendMessage (ENCRYPTION_REQUIRED) when it is effective for the sender or the recipient, into a conversation that is not encrypted yet: off | allowlist | percent | on. Default off in every environment. Effective = this flag && FEATURE_MESSAGING; it is NOT gated by FEATURE_E2EE_DM and fails closed, so a required user outside the e2ee_dm cohort can send nothing (startup logs a WARN). Switching this flag off is the one lever that reopens plaintext; nothing stored changes. Ceiling in scripts/promotion/flag-ceiling.json: dev off (allowlist cap 6, percent 0), prod off; staging any mode other than off in dev first needs a dev ceiling raise to allowlist (an owner gate-file change). Promotion rules (validate-revision.sh section 2b): FEATURE_DM_SHARE_CHECK must cover this cohort (fails), and this flag must cover FEATURE_MESSAGING (prod fails, dev warns)."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_e2ee_required)
    error_message = "feature_e2ee_required must be one of: off, allowlist, percent, on."
  }
}

variable "feature_e2ee_required_allowlist" {
  description = "FEATURE_E2EE_REQUIRED_ALLOWLIST: comma-separated Firebase uids (not a secret), at most 6 under the dev ceiling. Applies in allowlist and percent modes. Every uid must also be in feature_dm_share_check_allowlist (or the share check on), and should hold every feature_messaging_allowlist uid."
  type        = string
  default     = ""
}

variable "feature_e2ee_required_percent" {
  description = "FEATURE_E2EE_REQUIRED_PERCENT: 0-100, only meaningful when feature_e2ee_required = percent. The dev ceiling allows no percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_e2ee_required_percent >= 0 && var.feature_e2ee_required_percent <= 100 && floor(var.feature_e2ee_required_percent) == var.feature_e2ee_required_percent
    error_message = "feature_e2ee_required_percent must be an integer 0-100."
  }
}

variable "feature_e2ee_claim" {
  description = "FEATURE_E2EE_CLAIM rollout mode (wire name claim_live, E2EE Plan 6 section 4.7): tells the app the public claim \"We cannot read your messages.\" is live, so the owner turns the headline on and off without a release. No RPC reads it; it only appears in GetMe.enabled_features: off | allowlist | percent | on. Default off in every environment. Couplings: effective = this flag && effective e2ee_required (itself needs FEATURE_MESSAGING) && FEATURE_DEVICE_SIGN_OUT, so the server never reports it where plaintext is still accepted or a removed device does not sign the others out; switching either parent off withdraws it at once (a client sees that at its next GetMe). Ceiling in scripts/promotion/flag-ceiling.json: dev off (allowlist cap 6, percent 0), prod off; staging any mode other than off in dev first needs a dev ceiling raise to allowlist (an owner gate-file change). Promotion rules (validate-revision.sh section 2b, all fail closed): FEATURE_E2EE_REQUIRED, FEATURE_DEVICE_SIGN_OUT and FEATURE_MESSAGING must each cover this cohort; those sit on top of FEATURE_DM_SHARE_CHECK covering FEATURE_E2EE_REQUIRED and FEATURE_E2EE_REQUIRED covering FEATURE_MESSAGING (prod fails, dev warns)."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_e2ee_claim)
    error_message = "feature_e2ee_claim must be one of: off, allowlist, percent, on."
  }
}

variable "feature_e2ee_claim_allowlist" {
  description = "FEATURE_E2EE_CLAIM_ALLOWLIST: comma-separated Firebase uids (not a secret), at most 6 under the dev ceiling. Applies in allowlist and percent modes. Every uid must also be in the feature_e2ee_required, feature_device_sign_out and feature_messaging allowlists (or those flags on)."
  type        = string
  default     = ""
}

variable "feature_e2ee_claim_percent" {
  description = "FEATURE_E2EE_CLAIM_PERCENT: 0-100, only meaningful when feature_e2ee_claim = percent. The dev ceiling allows no percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_e2ee_claim_percent >= 0 && var.feature_e2ee_claim_percent <= 100 && floor(var.feature_e2ee_claim_percent) == var.feature_e2ee_claim_percent
    error_message = "feature_e2ee_claim_percent must be an integer 0-100."
  }
}

variable "client_floor_android" {
  description = "CLIENT_FLOOR_ANDROID (E2EE Plan 6 section 3.1): the lowest app capability level (the x-dz-client header, app/lib/core/app_build.dart kClientLevel) an Android build must send to use direct messages and the key directory. Below it, GetMe hides the messaging family and lists messaging in features_needing_update, and every MessagingService and KeyService RPC answers FEATURE_DISABLED with update_required. Applies to every user, not a flag cohort; a request with no header or an unknown platform is held to the highest of the three floors. Not a feature flag (no ceiling entry). Integer 0..1000 (config.go fails startup outside it); default 0 = no floor."
  type        = number
  default     = 0

  validation {
    condition     = var.client_floor_android >= 0 && var.client_floor_android <= 1000 && floor(var.client_floor_android) == var.client_floor_android
    error_message = "client_floor_android must be an integer 0-1000."
  }
}

variable "client_floor_web" {
  description = "CLIENT_FLOOR_WEB (E2EE Plan 6 section 3.1): the lowest app capability level a web build must send in x-dz-client to use direct messages and the key directory; same effect and scope as client_floor_android. Integer 0..1000; default 0 = no floor."
  type        = number
  default     = 0

  validation {
    condition     = var.client_floor_web >= 0 && var.client_floor_web <= 1000 && floor(var.client_floor_web) == var.client_floor_web
    error_message = "client_floor_web must be an integer 0-1000."
  }
}

variable "client_floor_ios" {
  description = "CLIENT_FLOOR_IOS (E2EE Plan 6 section 3.1): the lowest app capability level an iOS build must send in x-dz-client to use direct messages and the key directory; same effect and scope as client_floor_android. iOS builds report level 0 today (no crypto engine), so any value above 0 takes messaging away from every iOS user. Integer 0..1000; default 0 = no floor."
  type        = number
  default     = 0

  validation {
    condition     = var.client_floor_ios >= 0 && var.client_floor_ios <= 1000 && floor(var.client_floor_ios) == var.client_floor_ios
    error_message = "client_floor_ios must be an integer 0-1000."
  }
}

variable "feature_share_count" {
  description = "FEATURE_SHARE_COUNT rollout mode for EngagementService.RecordPostShare (on for the caller) and the direct-message share record of Post.share_count (while not globally off); clients show the count only when it is on for the viewer: off | allowlist | percent | on. Default off in every environment; ramp deliberately."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_share_count)
    error_message = "feature_share_count must be one of: off, allowlist, percent, on."
  }
}

variable "feature_share_count_allowlist" {
  description = "FEATURE_SHARE_COUNT_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_share_count_percent" {
  description = "FEATURE_SHARE_COUNT_PERCENT: 0-100, only meaningful when feature_share_count = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_share_count_percent >= 0 && var.feature_share_count_percent <= 100 && floor(var.feature_share_count_percent) == var.feature_share_count_percent
    error_message = "feature_share_count_percent must be an integer 0-100."
  }
}

variable "feature_handle_suggestions" {
  description = "FEATURE_HANDLE_SUGGESTIONS rollout mode for free handle suggestions when a chosen handle is taken: off | allowlist | percent | on. Default off in every environment; ramp deliberately."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_handle_suggestions)
    error_message = "feature_handle_suggestions must be one of: off, allowlist, percent, on."
  }
}

variable "feature_handle_suggestions_allowlist" {
  description = "FEATURE_HANDLE_SUGGESTIONS_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_handle_suggestions_percent" {
  description = "FEATURE_HANDLE_SUGGESTIONS_PERCENT: integer 0-100, the share of users enabled in percent mode."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_handle_suggestions_percent >= 0 && var.feature_handle_suggestions_percent <= 100 && floor(var.feature_handle_suggestions_percent) == var.feature_handle_suggestions_percent
    error_message = "feature_handle_suggestions_percent must be an integer 0-100."
  }
}

variable "feature_list_follows" {
  description = "FEATURE_LIST_FOLLOWS rollout mode for following a public List, its follower count and Discover lists: off | allowlist | percent | on. Default off in every environment; ramp deliberately."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_list_follows)
    error_message = "feature_list_follows must be one of: off, allowlist, percent, on."
  }
}

variable "feature_list_follows_allowlist" {
  description = "FEATURE_LIST_FOLLOWS_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_list_follows_percent" {
  description = "FEATURE_LIST_FOLLOWS_PERCENT: integer 0-100, the share of users enabled in percent mode."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_list_follows_percent >= 0 && var.feature_list_follows_percent <= 100 && floor(var.feature_list_follows_percent) == var.feature_list_follows_percent
    error_message = "feature_list_follows_percent must be an integer 0-100."
  }
}

variable "feature_list_suggestions" {
  description = "FEATURE_LIST_SUGGESTIONS rollout mode for suggested members on a List the caller owns: off | allowlist | percent | on. Default off in every environment; ramp deliberately."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_list_suggestions)
    error_message = "feature_list_suggestions must be one of: off, allowlist, percent, on."
  }
}

variable "feature_list_suggestions_allowlist" {
  description = "FEATURE_LIST_SUGGESTIONS_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_list_suggestions_percent" {
  description = "FEATURE_LIST_SUGGESTIONS_PERCENT: integer 0-100, the share of users enabled in percent mode."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_list_suggestions_percent >= 0 && var.feature_list_suggestions_percent <= 100 && floor(var.feature_list_suggestions_percent) == var.feature_list_suggestions_percent
    error_message = "feature_list_suggestions_percent must be an integer 0-100."
  }
}

variable "feature_bookmark_history" {
  description = "FEATURE_BOOKMARK_HISTORY rollout mode for the Bookmarks History tab (recently opened posts): off | allowlist | percent | on. Default off in every environment; ramp deliberately."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_bookmark_history)
    error_message = "feature_bookmark_history must be one of: off, allowlist, percent, on."
  }
}

variable "feature_bookmark_history_allowlist" {
  description = "FEATURE_BOOKMARK_HISTORY_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_bookmark_history_percent" {
  description = "FEATURE_BOOKMARK_HISTORY_PERCENT: integer 0-100, the share of users enabled in percent mode."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_bookmark_history_percent >= 0 && var.feature_bookmark_history_percent <= 100 && floor(var.feature_bookmark_history_percent) == var.feature_bookmark_history_percent
    error_message = "feature_bookmark_history_percent must be an integer 0-100."
  }
}

variable "feature_full_story" {
  description = "FEATURE_FULL_STORY rollout mode for Full Story (story timelines, community notes, scam link warnings): off | allowlist | percent | on. Default off in every environment; ramp deliberately."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_full_story)
    error_message = "feature_full_story must be one of: off, allowlist, percent, on."
  }
}

variable "feature_full_story_allowlist" {
  description = "FEATURE_FULL_STORY_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_full_story_percent" {
  description = "FEATURE_FULL_STORY_PERCENT: integer 0-100, the share of users enabled in percent mode."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_full_story_percent >= 0 && var.feature_full_story_percent <= 100 && floor(var.feature_full_story_percent) == var.feature_full_story_percent
    error_message = "feature_full_story_percent must be an integer 0-100."
  }
}

variable "feature_story_rewards" {
  description = "FEATURE_STORY_REWARDS rollout mode for Full Story contributor recognition (context points, tiers, impact card, milestones; needs FEATURE_FULL_STORY): off | allowlist | percent | on. Default off in every environment; ramp deliberately."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_story_rewards)
    error_message = "feature_story_rewards must be one of: off, allowlist, percent, on."
  }
}

variable "feature_story_rewards_allowlist" {
  description = "FEATURE_STORY_REWARDS_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_story_rewards_percent" {
  description = "FEATURE_STORY_REWARDS_PERCENT: integer 0-100, the share of users enabled in percent mode."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_story_rewards_percent >= 0 && var.feature_story_rewards_percent <= 100 && floor(var.feature_story_rewards_percent) == var.feature_story_rewards_percent
    error_message = "feature_story_rewards_percent must be an integer 0-100."
  }
}

variable "feature_plus_sales" {
  description = "FEATURE_PLUS_SALES rollout mode for who may buy Dzeroth Plus (needs the store configuration too): off | allowlist | percent | on. Default off. Off closes the checkout only: anyone who already pays keeps Plus."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_plus_sales)
    error_message = "feature_plus_sales must be one of: off, allowlist, percent, on."
  }
}

variable "feature_plus_sales_allowlist" {
  description = "FEATURE_PLUS_SALES_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_plus_sales_percent" {
  description = "FEATURE_PLUS_SALES_PERCENT: 0-100, only meaningful when feature_plus_sales = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_plus_sales_percent >= 0 && var.feature_plus_sales_percent <= 100 && floor(var.feature_plus_sales_percent) == var.feature_plus_sales_percent
    error_message = "feature_plus_sales_percent must be an integer 0-100."
  }
}

variable "feature_article_images" {
  description = "FEATURE_ARTICLE_IMAGES rollout mode for image blocks inside articles: off | allowlist | percent | on. Default off in every environment; ramp deliberately."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_article_images)
    error_message = "feature_article_images must be one of: off, allowlist, percent, on."
  }
}

variable "feature_article_images_allowlist" {
  description = "FEATURE_ARTICLE_IMAGES_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_article_images_percent" {
  description = "FEATURE_ARTICLE_IMAGES_PERCENT: integer 0-100, the share of users enabled in percent mode."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_article_images_percent >= 0 && var.feature_article_images_percent <= 100 && floor(var.feature_article_images_percent) == var.feature_article_images_percent
    error_message = "feature_article_images_percent must be an integer 0-100."
  }
}

variable "feature_export_zip" {
  description = "FEATURE_EXPORT_ZIP rollout mode for data export delivered as one ZIP archive: off | allowlist | percent | on. Default off in every environment; ramp deliberately."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_export_zip)
    error_message = "feature_export_zip must be one of: off, allowlist, percent, on."
  }
}

variable "feature_export_zip_allowlist" {
  description = "FEATURE_EXPORT_ZIP_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_export_zip_percent" {
  description = "FEATURE_EXPORT_ZIP_PERCENT: integer 0-100, the share of users enabled in percent mode."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_export_zip_percent >= 0 && var.feature_export_zip_percent <= 100 && floor(var.feature_export_zip_percent) == var.feature_export_zip_percent
    error_message = "feature_export_zip_percent must be an integer 0-100."
  }
}

variable "feature_message_search" {
  description = "FEATURE_MESSAGE_SEARCH rollout mode for searching the caller's own direct messages: off | allowlist | percent | on. Default off in every environment; ramp deliberately."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_message_search)
    error_message = "feature_message_search must be one of: off, allowlist, percent, on."
  }
}

variable "feature_message_search_allowlist" {
  description = "FEATURE_MESSAGE_SEARCH_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_message_search_percent" {
  description = "FEATURE_MESSAGE_SEARCH_PERCENT: integer 0-100, the share of users enabled in percent mode."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_message_search_percent >= 0 && var.feature_message_search_percent <= 100 && floor(var.feature_message_search_percent) == var.feature_message_search_percent
    error_message = "feature_message_search_percent must be an integer 0-100."
  }
}

variable "feature_search_lists" {
  description = "FEATURE_SEARCH_LISTS rollout mode for searching public lists and communities by name: off | allowlist | percent | on. Default off in every environment; ramp deliberately."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_search_lists)
    error_message = "feature_search_lists must be one of: off, allowlist, percent, on."
  }
}

variable "feature_search_lists_allowlist" {
  description = "FEATURE_SEARCH_LISTS_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_search_lists_percent" {
  description = "FEATURE_SEARCH_LISTS_PERCENT: integer 0-100, the share of users enabled in percent mode."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_search_lists_percent >= 0 && var.feature_search_lists_percent <= 100 && floor(var.feature_search_lists_percent) == var.feature_search_lists_percent
    error_message = "feature_search_lists_percent must be an integer 0-100."
  }
}

variable "feature_search_filters" {
  description = "FEATURE_SEARCH_FILTERS rollout mode for the search \"People you follow\" filter on SearchPosts: off | allowlist | percent | on. Default off in every environment; ramp deliberately."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_search_filters)
    error_message = "feature_search_filters must be one of: off, allowlist, percent, on."
  }
}

variable "feature_search_filters_allowlist" {
  description = "FEATURE_SEARCH_FILTERS_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_search_filters_percent" {
  description = "FEATURE_SEARCH_FILTERS_PERCENT: integer 0-100, the share of users enabled in percent mode."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_search_filters_percent >= 0 && var.feature_search_filters_percent <= 100 && floor(var.feature_search_filters_percent) == var.feature_search_filters_percent
    error_message = "feature_search_filters_percent must be an integer 0-100."
  }
}

variable "feature_dm_suggestions" {
  description = "FEATURE_DM_SUGGESTIONS rollout mode for message recipient suggestions on the new-message screen: off | allowlist | percent | on. Default off in every environment; ramp deliberately."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_dm_suggestions)
    error_message = "feature_dm_suggestions must be one of: off, allowlist, percent, on."
  }
}

variable "feature_dm_suggestions_allowlist" {
  description = "FEATURE_DM_SUGGESTIONS_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_dm_suggestions_percent" {
  description = "FEATURE_DM_SUGGESTIONS_PERCENT: integer 0-100, the share of users enabled in percent mode."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_dm_suggestions_percent >= 0 && var.feature_dm_suggestions_percent <= 100 && floor(var.feature_dm_suggestions_percent) == var.feature_dm_suggestions_percent
    error_message = "feature_dm_suggestions_percent must be an integer 0-100."
  }
}

variable "feature_location" {
  description = "FEATURE_LOCATION rollout mode for the chosen area (LocationService: SetArea on for the caller, ListAreas not globally off; GetLocationSettings and ClearArea work in every mode so a user can always withdraw): off | allowlist | percent | on. Default off in every environment. Ceiling in scripts/promotion/flag-ceiling.json: dev allowlist of at most 6, prod off."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_location)
    error_message = "feature_location must be one of: off, allowlist, percent, on."
  }
}

variable "feature_location_allowlist" {
  description = "FEATURE_LOCATION_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_location_percent" {
  description = "FEATURE_LOCATION_PERCENT: integer 0-100, the share of users enabled in percent mode."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_location_percent >= 0 && var.feature_location_percent <= 100 && floor(var.feature_location_percent) == var.feature_location_percent
    error_message = "feature_location_percent must be an integer 0-100."
  }
}

variable "feature_post_views" {
  description = "FEATURE_POST_VIEWS rollout mode for F1 post view counts (EngagementService.RecordImpressions on for the caller; Post.view_count on every read while not globally off): off | allowlist | percent | on. Default off in every environment. Ceiling in scripts/promotion/flag-ceiling.json: dev allowlist of at most 6, prod off. Ramp ahead of FEATURE_CREATOR_INSIGHTS."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_post_views)
    error_message = "feature_post_views must be one of: off, allowlist, percent, on."
  }
}

variable "feature_post_views_allowlist" {
  description = "FEATURE_POST_VIEWS_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_post_views_percent" {
  description = "FEATURE_POST_VIEWS_PERCENT: integer 0-100, the share of users enabled in percent mode."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_post_views_percent >= 0 && var.feature_post_views_percent <= 100 && floor(var.feature_post_views_percent) == var.feature_post_views_percent
    error_message = "feature_post_views_percent must be an integer 0-100."
  }
}

variable "feature_creator_insights" {
  description = "FEATURE_CREATOR_INSIGHTS rollout mode for F2 Creator Studio insights (IdentityService.GetCreatorInsights on for the caller; the users/{uid}/dailyStats writes while not globally off): off | allowlist | percent | on. Default off in every environment. Ceiling in scripts/promotion/flag-ceiling.json: dev allowlist of at most 6, prod off. Needs FEATURE_POST_VIEWS on for impressions, and the dailyStats TTL policy (modules/firestore) applied first."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_creator_insights)
    error_message = "feature_creator_insights must be one of: off, allowlist, percent, on."
  }
}

variable "feature_creator_insights_allowlist" {
  description = "FEATURE_CREATOR_INSIGHTS_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_creator_insights_percent" {
  description = "FEATURE_CREATOR_INSIGHTS_PERCENT: integer 0-100, the share of users enabled in percent mode."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_creator_insights_percent >= 0 && var.feature_creator_insights_percent <= 100 && floor(var.feature_creator_insights_percent) == var.feature_creator_insights_percent
    error_message = "feature_creator_insights_percent must be an integer 0-100."
  }
}

variable "creator_insights_stats_since" {
  description = "CREATOR_INSIGHTS_STATS_SINCE: the IST day (yyyymmdd) from which users/{uid}/dailyStats is complete, that is the day FEATURE_CREATOR_INSIGHTS left off (or last left off again after being globally off). GetCreatorInsights answers no % change while the previous window starts before it. Empty = not configured. Set it in the same apply that moves the flag off \"off\"."
  type        = string
  default     = ""

  validation {
    condition     = can(regex("^([0-9]{8})?$", var.creator_insights_stats_since))
    error_message = "creator_insights_stats_since must be empty or a yyyymmdd day."
  }
}

variable "feature_sign_in_methods" {
  description = "FEATURE_SIGN_IN_METHODS rollout mode (wire name sign_in_methods, #1150): gates ListSignInMethods, ConfirmSignInMethods, RemoveSignInMethod and GetMe.sign_in_methods_need_review: off | allowlist | percent | on. Default off in every environment. Ceiling in scripts/promotion/flag-ceiling.json: dev allowlist of at most 6, prod off. Run opsctl identity auth-baseline backfill first."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_sign_in_methods)
    error_message = "feature_sign_in_methods must be one of: off, allowlist, percent, on."
  }
}

variable "feature_sign_in_methods_allowlist" {
  description = "FEATURE_SIGN_IN_METHODS_ALLOWLIST: comma-separated Firebase uids (not a secret), at most 6 under the dev ceiling. Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_sign_in_methods_percent" {
  description = "FEATURE_SIGN_IN_METHODS_PERCENT: 0-100, only meaningful when feature_sign_in_methods = percent. The dev ceiling allows no percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_sign_in_methods_percent >= 0 && var.feature_sign_in_methods_percent <= 100 && floor(var.feature_sign_in_methods_percent) == var.feature_sign_in_methods_percent
    error_message = "feature_sign_in_methods_percent must be an integer 0-100."
  }
}

variable "feature_sign_in_quarantine" {
  description = "FEATURE_SIGN_IN_QUARANTINE rollout mode (wire name sign_in_quarantine, #1153): gates identity.SignInMethodInterceptor and unconfirmed-caller refusal on REMOTE device removal: off | allowlist | percent | on. Default off in every environment. Ceiling in scripts/promotion/flag-ceiling.json: dev allowlist of at most 6, prod off. Run opsctl identity auth-baseline backfill first."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_sign_in_quarantine)
    error_message = "feature_sign_in_quarantine must be one of: off, allowlist, percent, on."
  }
}

variable "feature_sign_in_quarantine_allowlist" {
  description = "FEATURE_SIGN_IN_QUARANTINE_ALLOWLIST: comma-separated Firebase uids (not a secret), at most 6 under the dev ceiling. Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_sign_in_quarantine_percent" {
  description = "FEATURE_SIGN_IN_QUARANTINE_PERCENT: 0-100, only meaningful when feature_sign_in_quarantine = percent. The dev ceiling allows no percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_sign_in_quarantine_percent >= 0 && var.feature_sign_in_quarantine_percent <= 100 && floor(var.feature_sign_in_quarantine_percent) == var.feature_sign_in_quarantine_percent
    error_message = "feature_sign_in_quarantine_percent must be an integer 0-100."
  }
}

variable "sign_in_quarantine_mode" {
  description = "SIGN_IN_QUARANTINE_MODE (#1153): monitor (log WARN and allow) | enforce (log WARN and refuse with FAILED_PRECONDITION). Default monitor."
  type        = string
  default     = "monitor"

  validation {
    condition     = contains(["monitor", "enforce"], var.sign_in_quarantine_mode)
    error_message = "sign_in_quarantine_mode must be one of: monitor, enforce."
  }
}

variable "billing_dev_plus_uids" {
  description = "BILLING_DEV_PLUS_UIDS: comma-separated Firebase uids (not public ids, not a secret), at most 50, that the API treats as verified Plus without RevenueCat (long posts, article publishing). Dev only: the API refuses it outside ENV=dev/local."
  type        = string
  default     = ""
}

variable "media_screen_mode" {
  description = "MEDIA_SCREEN_MODE: where GIF and video contact sheets are built. local = in the API | remote = the private media-screen Cloud Run service (the default since the media audit of 2026-12-13, so ffmpeg never takes the API's CPU or memory). The deploy pipeline (scripts/promotion/deploy-media-screen.sh) deploys the service's own image before the API; if it is not serving, FinalizeUpload answers MEDIA_NOT_READY and the app retries, so nothing is rejected. local is no fallback for video in a deployed API: its image is built without ffmpeg (-tags=localffmpeg, backend/cmd/api), so every video screen fails there and only GIFs work. To recover, roll media-screen back to its previous revision."
  type        = string
  default     = "remote"

  validation {
    condition     = contains(["local", "remote"], var.media_screen_mode)
    error_message = "media_screen_mode must be one of: local, remote (backend/pkg/platform/config/modes.go)."
  }
}

variable "feature_report_integrity" {
  description = "FEATURE_REPORT_INTEGRITY rollout mode for anti-brigading report integrity (reliability weights, velocity limits, clusters, lockdown): off | allowlist | percent | on. Default off."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_report_integrity)
    error_message = "feature_report_integrity must be one of: off, allowlist, percent, on."
  }
}

variable "feature_report_integrity_allowlist" {
  description = "FEATURE_REPORT_INTEGRITY_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_report_integrity_percent" {
  description = "FEATURE_REPORT_INTEGRITY_PERCENT: 0-100, only meaningful when feature_report_integrity = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_report_integrity_percent >= 0 && var.feature_report_integrity_percent <= 100 && floor(var.feature_report_integrity_percent) == var.feature_report_integrity_percent
    error_message = "feature_report_integrity_percent must be an integer 0-100."
  }
}

variable "feature_account_risk" {
  description = "FEATURE_ACCOUNT_RISK rollout mode for verification tiers, risk scoring, cluster rate limiting, and high-risk flagging: off | allowlist | percent | on. Default off."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_account_risk)
    error_message = "feature_account_risk must be one of: off, allowlist, percent, on."
  }
}

variable "feature_account_risk_allowlist" {
  description = "FEATURE_ACCOUNT_RISK_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_account_risk_percent" {
  description = "FEATURE_ACCOUNT_RISK_PERCENT: 0-100, only meaningful when feature_account_risk = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_account_risk_percent >= 0 && var.feature_account_risk_percent <= 100 && floor(var.feature_account_risk_percent) == var.feature_account_risk_percent
    error_message = "feature_account_risk_percent must be an integer 0-100."
  }
}

variable "feature_content_challenges" {
  description = "FEATURE_CONTENT_CHALLENGES rollout mode for classification challenges and per-post open moderation log: off | allowlist | percent | on. Default off."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_content_challenges)
    error_message = "feature_content_challenges must be one of: off, allowlist, percent, on."
  }
}

variable "feature_content_challenges_allowlist" {
  description = "FEATURE_CONTENT_CHALLENGES_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_content_challenges_percent" {
  description = "FEATURE_CONTENT_CHALLENGES_PERCENT: 0-100, only meaningful when feature_content_challenges = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_content_challenges_percent >= 0 && var.feature_content_challenges_percent <= 100 && floor(var.feature_content_challenges_percent) == var.feature_content_challenges_percent
    error_message = "feature_content_challenges_percent must be an integer 0-100."
  }
}

variable "feature_ethical_engagement" {
  description = "FEATURE_ETHICAL_ENGAGEMENT rollout mode for opt-in calm digests, useful-action streaks, and recurring community beacons: off | allowlist | percent | on. Default off."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_ethical_engagement)
    error_message = "feature_ethical_engagement must be one of: off, allowlist, percent, on."
  }
}

variable "feature_ethical_engagement_allowlist" {
  description = "FEATURE_ETHICAL_ENGAGEMENT_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_ethical_engagement_percent" {
  description = "FEATURE_ETHICAL_ENGAGEMENT_PERCENT: 0-100, only meaningful when feature_ethical_engagement = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_ethical_engagement_percent >= 0 && var.feature_ethical_engagement_percent <= 100 && floor(var.feature_ethical_engagement_percent) == var.feature_ethical_engagement_percent
    error_message = "feature_ethical_engagement_percent must be an integer 0-100."
  }
}

variable "feature_content_labels" {
  description = "FEATURE_CONTENT_LABELS rollout mode for setting ContentLabel on CreatePost and SchedulePost: off | allowlist | percent | on. Default off."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_content_labels)
    error_message = "feature_content_labels must be one of: off, allowlist, percent, on."
  }
}

variable "feature_content_labels_allowlist" {
  description = "FEATURE_CONTENT_LABELS_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_content_labels_percent" {
  description = "FEATURE_CONTENT_LABELS_PERCENT: 0-100, only meaningful when feature_content_labels = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_content_labels_percent >= 0 && var.feature_content_labels_percent <= 100 && floor(var.feature_content_labels_percent) == var.feature_content_labels_percent
    error_message = "feature_content_labels_percent must be an integer 0-100."
  }
}

variable "feature_feed_explainer" {
  description = "FEATURE_FEED_EXPLAINER rollout mode for PostView.feed_reason on timeline and explore feeds: off | allowlist | percent | on. Default off."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_feed_explainer)
    error_message = "feature_feed_explainer must be one of: off, allowlist, percent, on."
  }
}

variable "feature_feed_explainer_allowlist" {
  description = "FEATURE_FEED_EXPLAINER_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_feed_explainer_percent" {
  description = "FEATURE_FEED_EXPLAINER_PERCENT: 0-100, only meaningful when feature_feed_explainer = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_feed_explainer_percent >= 0 && var.feature_feed_explainer_percent <= 100 && floor(var.feature_feed_explainer_percent) == var.feature_feed_explainer_percent
    error_message = "feature_feed_explainer_percent must be an integer 0-100."
  }
}

variable "feature_transparent_replies" {
  description = "FEATURE_TRANSPARENT_REPLIES rollout mode for SetReplyHidden, PostView.hidden_by_author, and Profile.limits_replies / default_reply_policy: off | allowlist | percent | on. Default off."
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "allowlist", "percent", "on"], var.feature_transparent_replies)
    error_message = "feature_transparent_replies must be one of: off, allowlist, percent, on."
  }
}

variable "feature_transparent_replies_allowlist" {
  description = "FEATURE_TRANSPARENT_REPLIES_ALLOWLIST: comma-separated Firebase uids (not a secret). Applies in allowlist and percent modes."
  type        = string
  default     = ""
}

variable "feature_transparent_replies_percent" {
  description = "FEATURE_TRANSPARENT_REPLIES_PERCENT: 0-100, only meaningful when feature_transparent_replies = percent."
  type        = number
  default     = 0

  validation {
    condition     = var.feature_transparent_replies_percent >= 0 && var.feature_transparent_replies_percent <= 100 && floor(var.feature_transparent_replies_percent) == var.feature_transparent_replies_percent
    error_message = "feature_transparent_replies_percent must be an integer 0-100."
  }
}
