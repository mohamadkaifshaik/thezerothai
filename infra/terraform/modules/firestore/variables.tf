variable "project_id" {
  description = "GCP project ID."
  type        = string
}

variable "location" {
  description = <<-EOT
    Firestore location ID (e.g. "asia-south1"). PERMANENT once the database
    is created — there is no in-place migration. Confirm with the human
    before the first `terraform apply`.
  EOT
  type        = string
}

variable "ttl_fields" {
  description = "Map of TTL policies to enable, e.g. { notifications_expire = { collection = \"notifications\", field = \"expireAt\" } }."
  type = map(object({
    collection = string
    field      = string
  }))
  default = {
    # A handle released by a rename or an account deletion (handles/{handle}); expireAt = the rename or deletion + 14 days
    # (identity.HandleReleaseHold, identity.DeletedHandleHold).
    # Live handles never carry the field. The API treats a hold past expireAt as free, so the sweep is clean-up only.
    handles_expire_at = {
      collection = "handles"
      field      = "expireAt"
    }
    # A device or network risk counter (riskSignals/{hash}, identity.RecordRiskSignal, FEATURE_ACCOUNT_RISK); expireAt = the
    # last signal + 7 days. It keeps up to 10 uids, so it must not outlive its purpose. The code never reads expireAt.
    risk_signals_expire_at = {
      collection = "riskSignals"
      field      = "expireAt"
    }
    idempotency_expire_at = {
      collection = "idempotency"
      field      = "expireAt"
    }
    media_expire_at = {
      collection = "media"
      field      = "expireAt"
    }
    notifications_expire_at = {
      # Collection group ID — actual docs live at users/{uid}/notifications/{id}.
      # TTL field config is keyed by collection group, not path.
      collection = "notifications"
      field      = "expireAt"
    }
    exports_expire_at = {
      collection = "exports"
      field      = "expireAt"
    }
    # Set when a report is resolved (resolvedAt + 90 days); absent while OPEN, so open reports never expire.
    reports_expire_at = {
      collection = "reports"
      field      = "expireAt"
    }
    # An ended enforcement (enforcements/{id}): expireAt = when it stopped restricting (expiry, lift, or issue for a
    # warning) + 365 days; absent on an active ban and while an appeal is pending.
    enforcements_expire_at = {
      collection = "enforcements"
      field      = "expireAt"
    }
    # A closed moderation case (moderationCases/{caseId}); expireAt = resolvedAt + 90 days, absent while the case
    # is open (a new report reopens it and removes the field), so open cases never expire.
    moderation_cases_expire_at = {
      collection = "moderationCases"
      field      = "expireAt"
    }
    # The copied text of a MESSAGE report at reports/{id}/evidence/message; expireAt =
    # filing + 180 days, shortened to resolvedAt + 90 days when the report is resolved. Collection-group key; the report stays.
    report_evidence_expire_at = {
      collection = "evidence"
      field      = "expireAt"
    }
    # The moderation removal log (postRemovals/{postId}); expireAt = createdAt + 32 days
    # (posts.RemovalRetention), set against the 30-day timeline since token. Edited only, not applied.
    post_removals_expire_at = {
      collection = "postRemovals"
      field      = "expireAt"
    }
    # Finished scheduled posts (PUBLISHED / CANCELLED / FAILED) at users/{uid}/scheduled/{id}; expireAt is
    # set when the item leaves PENDING (+7 days), absent while PENDING so pending items never expire. Collection-group key.
    scheduled_expire_at = {
      collection = "scheduled"
      field      = "expireAt"
    }
    # A poll vote (pollVotes/{postId}_{uid}); expireAt = the poll's closesAt + 30 days
    # (POLL_VOTE_TTL_AFTER_CLOSE), so the votes on a deleted poll post expire by TTL. Edited only, not applied: apply
    # it before FEATURE_POLLS leaves off in a project (otherwise vote docs simply stay).
    poll_votes_expire_at = {
      collection = "pollVotes"
      field      = "expireAt"
    }
    # A beacon (beacons/{beaconId}); expireAt = startAt + 30 days (beacons.ExpireAfterStart), so finished plans
    # leave on their own. Edited only, not applied: apply it before FEATURE_BEACONS leaves off in a project.
    beacons_expire_at = {
      collection = "beacons"
      field      = "expireAt"
    }
    # A beacon's participant rows (beacons/{beaconId}/beaconParticipants/{uid}); expireAt is the beacon's, because a
    # parent's TTL does not cascade to its subcollection. Collection-group key. Edited only, not applied.
    beacon_participants_expire_at = {
      collection = "beaconParticipants"
      field      = "expireAt"
    }
    # A user's beacon membership rows (users/{uid}/beaconMemberships/{beaconId}); expireAt is the beacon's, so a row
    # leaves together with its beacon instead of dangling and costing reads in My plans. Rows written before the field
    # existed get it from `opsctl beacon backfill-membership-ttl`. Collection-group key. Edited only, not applied.
    beacon_memberships_expire_at = {
      collection = "beaconMemberships"
      field      = "expireAt"
    }
    # A durable work item (outbox/{kind}:{key}, backend/pkg/platform/outbox); expireAt = createdAt + 30 days. The
    # sweep deletes delivered items; the TTL only removes one no sweep ever delivered. Edited only, not applied.
    outbox_expire_at = {
      collection = "outbox"
      field      = "expireAt"
    }
    # A view dedupe record (users/{uid}/impressions/{postId}_{yyyymmdd}, F1 post views); expireAt = createdAt + 48 h.
    # Collection-group key. The account erasure deletes them outright; the TTL only keeps the subcollection small.
    # Edited only, not applied: apply it before FEATURE_POST_VIEWS leaves off in a project.
    impressions_expire_at = {
      collection = "impressions"
      field      = "expireAt"
    }
    # A Not-interested record (users/{uid}/exploreHidden/{postId}, Explore feed); expireAt = createdAt + 90 days.
    # Collection-group key. The account erasure deletes them outright; the TTL bounds retention.
    # Edited only, not applied: apply it before the explore_feed flag turns on in a project.
    explore_hidden_expire_at = {
      collection = "exploreHidden"
      field      = "expireAt"
    }
    # A creator's daily stats (users/{uid}/dailyStats/{yyyymmdd IST}, F2 Creator Studio insights); expireAt = the IST
    # day's start + 400 days. Collection-group key. The account erasure deletes them outright; the TTL bounds retention.
    # Edited only, not applied: apply it before FEATURE_CREATOR_INSIGHTS leaves off in a project. The envs'
    # creator_insights_ttl_guard fails the plan if the flag leaves off while this entry is missing.
    daily_stats_expire_at = {
      collection = "dailyStats"
      field      = "expireAt"
    }
    # A pair's follow / unfollow churn counter for one IST day (followChurn/{follower}_{followee}_{yyyymmdd}, graph's
    # follow_churn cap); expireAt = the write + 48 hours. Collection-group key. The code never reads expireAt: the day is in
    # the doc id, so a lagging TTL only keeps a counter that no longer matters. Edited only, not applied.
    follow_churn_expire_at = {
      collection = "followChurn"
      field      = "expireAt"
    }
    # A shared daily rate-limit counter (sharedDailyCaps/{limit}_{yyyy-mm-dd IST}_{sha256(key)[:32]}, ratelimit.FirestoreCounter,
    # RATE_LIMIT_SHARED_DAILY_CAPS); expireAt = the write + 48 hours. The code never reads expireAt: the day is in the doc
    # id, so a lagging TTL only keeps a counter that no longer matters. Edited only, not applied: apply it before
    # RATE_LIMIT_SHARED_DAILY_CAPS turns on in a project.
    shared_daily_caps_expire_at = {
      collection = "sharedDailyCaps"
      field      = "expireAt"
    }
    # A removed device mark (users/{uid}/keyDeviceRemovals/{deviceId}, E2EE key directory, security audit H1);
    # expireAt = removedAt + 90 days (keys.RemovalMarkTTL, owner-approved 2026-11-23). Collection-group key. The code
    # never reads expireAt: a mark refuses its device id until the TTL deletes it, so a lagging TTL only keeps it longer.
    # The account erasure deletes marks outright. Edited only, not applied: apply it before FEATURE_E2EE_DM leaves off
    # in a project (otherwise marks simply stay).
    key_device_removals_expire_at = {
      collection = "keyDeviceRemovals"
      field      = "expireAt"
    }
    # A Full Story vote-dedup claim (storyVoteClaims/{d_|s_}{hash}, keyed hashes of a device or network on one node);
    # expireAt = the claim's first write + 90 days (stories.ClaimTTL). The code never reads expireAt: an expired claim only
    # lets that device or network count again on a node that has long settled. The account erasure deletes an
    # account's claims outright. Edited only, not applied: apply it before the full_story flag turns on in a project.
    story_vote_claims_expire_at = {
      collection = "storyVoteClaims"
      field      = "expireAt"
    }
    rankings_events_expire_at = {
      collection = "rankingsEvents"
      field      = "expireAt"
    }
    rankings_daily_expire_at = {
      collection = "rankingsDaily"
      field      = "expireAt"
    }
    rankings_user_ranks_expire_at = {
      collection = "rankingsUserRanks"
      field      = "expireAt"
    }
    # MLS handshake retention (messaging.CommitRetention / WelcomeRetention = createdAt + 30 days, global constraints
    # "Retention"). 1:1: conversations/{id}/commits and users/{uid}/dmWelcomes. Groups: groups/{gid}/groupCommits,
    # groups/{gid}/groupWelcomeData and users/{uid}/groupWelcomes. The code never reads expireAt: a device offline past
    # the window finds its commit gone and takes the existing repair path (1:1 reset, group rejoin). Message ciphertext
    # (ctExpireAt) is NOT a TTL: the retention sweep blanks it in place. Edited only, not applied: apply before
    # FEATURE_E2EE_DM or FEATURE_GROUPS leaves off in a project (envs/*/main.tf mls_ttl_guard).
    mls_commits_expire_at = {
      collection = "commits"
      field      = "expireAt"
    }
    mls_dm_welcomes_expire_at = {
      collection = "dmWelcomes"
      field      = "expireAt"
    }
    mls_group_commits_expire_at = {
      collection = "groupCommits"
      field      = "expireAt"
    }
    mls_group_welcome_data_expire_at = {
      collection = "groupWelcomeData"
      field      = "expireAt"
    }
    mls_group_welcomes_expire_at = {
      collection = "groupWelcomes"
      field      = "expireAt"
    }
    # Offers of message archives (messaging.ArchiveRetention, 7 days). The code does not hand out one past its time, so
    # this only cleans up.
    message_archives_expire_at = {
      collection = "messageArchives"
      field      = "expireAt"
    }
  }
}

variable "point_in_time_recovery_enablement" {
  description = "Firestore Point-in-Time Recovery (PITR) setting: POINT_IN_TIME_RECOVERY_DISABLED (dev) or POINT_IN_TIME_RECOVERY_ENABLED (prod)."
  type        = string
  default     = "POINT_IN_TIME_RECOVERY_DISABLED"

  validation {
    condition     = contains(["POINT_IN_TIME_RECOVERY_DISABLED", "POINT_IN_TIME_RECOVERY_ENABLED"], var.point_in_time_recovery_enablement)
    error_message = "point_in_time_recovery_enablement must be POINT_IN_TIME_RECOVERY_DISABLED or POINT_IN_TIME_RECOVERY_ENABLED."
  }
}

variable "weekly_backup_enabled" {
  description = "Weekly scheduled backup of (default). Billed on backup storage only (cents at < 1 GiB). Founder-approved for prod in ADR-0007."
  type        = bool
  default     = false
}

variable "backup_retention" {
  description = "How long each weekly backup is kept, as a duration string."
  type        = string
  default     = "1209600s" # 14 days
}
