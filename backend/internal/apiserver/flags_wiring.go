// flags_wiring.go builds the feature-flag registry Build hands to every module: one line per FEATURE_* spec config.Load
// parsed. A spec left out here is loaded, listed in the promotion ceiling and still off for everyone, which is why
// flags_wiring_test.go pins the newest entries.
package apiserver

import (
	"log/slog"

	"github.com/dzeroth/dzeroth/backend/internal/keys"
	"github.com/dzeroth/dzeroth/backend/internal/messaging"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/config"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
)

// reasonRequiredFailsClosed is the startup warning for e2ee_required not off while e2ee_dm is off or narrower: the users
// in that gap can exchange no DM at all (plaintext is refused, mls_init needs e2ee_dm). It is the intended fail-closed
// state, and operators must see it.
const reasonRequiredFailsClosed = "required_without_e2ee_dm"

// featureRegistry is the registry over every cfg.Feature* spec, coupled by coupleE2EE. It is a function of cfg alone so
// a test can check exactly what Build wires.
func featureRegistry(cfg config.Config) *flags.Registry {
	return coupleE2EE(flags.NewRegistry(cfg.FeatureGraph, cfg.FeaturePosts, cfg.FeatureAccountLifecycle, cfg.FeatureReplies, cfg.FeatureProfileSnapshot, cfg.FeatureMedia, cfg.FeatureNotifications, cfg.FeatureReports, cfg.FeatureReportIntegrity, cfg.FeatureAccountRisk, cfg.FeatureContentChallenges, cfg.FeatureEthicalEngagement, cfg.FeatureEngagement, cfg.FeatureQuotes, cfg.FeatureContentDisclosure, cfg.FeatureContentLabels, cfg.FeatureFeedExplainer, cfg.FeatureTransparentReplies, cfg.FeatureReplyAudience, cfg.FeatureScheduledPosts, cfg.FeatureBookmarks, cfg.FeatureMessaging, cfg.FeatureLists, cfg.FeatureCommunities, cfg.FeatureProfileExtras, cfg.FeatureProfileTabs, cfg.FeatureLikesList, cfg.FeatureFollowSuggestions, cfg.FeaturePrivateAccounts, cfg.FeatureShells, cfg.FeatureCrashReporting, cfg.FeatureAnalytics, cfg.FeatureRemovedIDs, cfg.FeatureSearch, cfg.FeatureTrends, cfg.FeatureRankings, cfg.FeatureWebPreview, cfg.FeaturePolls, cfg.FeatureDrafts, cfg.FeatureGif, cfg.FeatureBeacons, cfg.FeatureNotificationPrefs, cfg.FeatureDMPolicy, cfg.FeatureReadReceipts, cfg.FeatureChatSharedPlans, cfg.FeatureBeaconQuickJoin, cfg.FeaturePostBeaconEmbed, cfg.FeatureCommunityMemberSearch, cfg.FeatureDMPostShare, cfg.FeatureDMShareCheck, cfg.FeatureShareCount, cfg.FeatureHandleSuggestions, cfg.FeatureListFollows, cfg.FeatureListSuggestions, cfg.FeatureBookmarkHistory, cfg.FeatureArticleImages, cfg.FeatureExportZip, cfg.FeatureMessageSearch, cfg.FeatureSearchLists, cfg.FeatureSearchFilters, cfg.FeatureDMSuggestions, cfg.FeaturePostViews, cfg.FeatureCreatorInsights, cfg.FeatureLocation, cfg.FeatureTrendingMedia, cfg.FeatureTrendingPosts, cfg.FeaturePublicIDs, cfg.FeatureE2EEDM, cfg.FeatureDeviceSignOut, cfg.FeatureSignInMethods, cfg.FeatureSignInQuarantine, cfg.FeatureE2EERequired, cfg.FeatureE2EEClaim, cfg.FeatureVerifiedTicks, cfg.FeatureExploreFeed, cfg.FeatureGroups, cfg.FeatureGroupsReset, cfg.FeatureGroupsOutbox, cfg.FeatureDMReplies, cfg.FeatureKeyPrune, cfg.FeatureInboxOrganize, cfg.FeatureAndroidPushPreview, cfg.FeatureChatVoice, cfg.FeatureChatFiles, cfg.FeatureChatVideo, cfg.FeatureMessageForward, cfg.FeatureMessagePin, cfg.FeatureTimerChoices, cfg.FeatureGroupsLarge, cfg.FeatureHistoryTransfer, cfg.FeatureEncryptedBackup, cfg.FeatureChatMedia, cfg.FeatureDeviceHold, cfg.FeatureKeysSignedWrites, cfg.FeatureFullStory, cfg.FeatureStoryRewards, cfg.FeaturePlusSales, cfg.FeatureLocalVoiceTranscribe, cfg.FeatureLocalVideoCaptions, cfg.FeatureLocalDictation, cfg.FeatureLocalTranslation))
}

// coupleE2EE is the end-to-end-encryption coupling (E2EE Plan 6 §1.3, as ruled in the 6-1 security review):
//   - effective e2ee_dm = e2ee_dm && messaging. Percent buckets are salted per flag name, so two percent ramps overlap
//     only on a fraction of users; with the coupling E2EE_DM can be on globally while MESSAGING alone ramps, and no
//     client without messaging creates a vault, a device and its key packages.
//   - effective e2ee_required = e2ee_required && messaging, and deliberately NOT && e2ee_dm. The product promise is that
//     no readable DM is stored for a required user. Killing or narrowing e2ee_dm must not reopen plaintext for them: they
//     then can exchange nothing (plaintext refused, mls_init refused by e2ee_dm), visibly, and the startup warning says
//     so. The one lever that reopens plaintext is E2EE_REQUIRED itself.
//   - effective claim_live = claim_live && effective e2ee_required && device_sign_out (P6 §4.1 items 1 and 5, §7.2 c;
//     6-6 security review L1): the headline "We cannot read your messages." is never reported where plaintext is still
//     accepted, nor where removing a lost device does not sign the others out (the "If a device is lost or stolen"
//     wording the claim links to). It fails closed rather than warning. Switching E2EE_REQUIRED, MESSAGING (through the
//     chain) or DEVICE_SIGN_OUT off withdraws it on the server at once: Enabled and every later GetMe answer without
//     it. A client keeps what it last read until its next GetMe, so the headline it shows can lag by that long (the
//     app bounds the lag with its own refresh). Requiring device_sign_out changes nothing for device_sign_out itself.
//   - effective groups_reset = groups_reset && groups && messaging: the app offers the reset only where it can work.
//   - effective groups_outbox = groups_outbox && groups && messaging: a device keeps what it queued while it is off.
//   - effective dm_replies = dm_replies && messaging: the app offers a reply only where it can send one.
//   - effective key_prune = key_prune && e2ee_dm && messaging: only a device that has key packages cleans them up.
//   - effective inbox_organize = inbox_organize && messaging: only someone with a chat list organizes it.
//   - effective android_push_preview = android_push_preview && messaging: the text of a message in its notification.
//   - effective chat_voice = chat_voice && messaging && chat_media: recording voice messages in encrypted chats.
//   - effective chat_files = chat_files && messaging && chat_media: files in encrypted chats.
//   - effective chat_video = chat_video && messaging && chat_media: videos in encrypted chats.
//   - effective message_forward requires dm (forwarding is between chats)
//   - effective message_pin requires dm (a pin belongs to a chat)
//   - effective timer_choices requires dm (a timer belongs to a chat)
//   - effective groups_large requires groups and dm (it changes the size of a group)
//   - effective history_transfer requires dm and e2ee_dm (it moves encrypted messages between devices)
//   - effective encrypted_backup requires dm and e2ee_dm (it backs up encrypted messages)
//
// Enabled (every module's gate) and EnabledFeatures (GetMe.enabled_features) report the effective values; GloballyOff
// (the kill switch K1 and RemoveKeyDevice read) keeps reading each raw flag.
func coupleE2EE(reg *flags.Registry) *flags.Registry {
	return reg.Require(keys.FlagName, messaging.FlagName).Require(messaging.E2EERequiredFlag, messaging.FlagName).
		Require(messaging.E2EEClaimFlag, messaging.E2EERequiredFlag, keys.DeviceSignOutFlag).
		Require(messaging.GroupsResetFlagName, messaging.GroupsFlagName, messaging.FlagName).
		Require(messaging.GroupsOutboxFlagName, messaging.GroupsFlagName, messaging.FlagName).
		Require(messaging.RepliesFlagName, messaging.FlagName).
		Require(keys.PruneFlagName, keys.FlagName, messaging.FlagName).
		Require(messaging.InboxOrganizeFlagName, messaging.FlagName).
		Require(messaging.PushPreviewFlagName, messaging.FlagName).
		Require(messaging.ChatVoiceFlagName, messaging.FlagName, messaging.ChatMediaFlagName).
		Require(messaging.ChatFilesFlagName, messaging.FlagName, messaging.ChatMediaFlagName).
		Require(messaging.ChatVideoFlagName, messaging.FlagName, messaging.ChatMediaFlagName).
		Require(messaging.LocalVoiceTranscribeFlagName, messaging.FlagName).
		Require(messaging.ForwardFlagName, messaging.FlagName).
		Require(messaging.PinFlagName, messaging.FlagName).
		Require(messaging.TimerChoicesFlagName, messaging.FlagName).
		Require(messaging.LargeGroupsFlagName, messaging.GroupsFlagName, messaging.FlagName).
		Require(messaging.HistoryTransferFlagName, messaging.FlagName, keys.FlagName).
		Require(messaging.EncryptedBackupFlagName, messaging.FlagName, keys.FlagName)
}

// reasonMessagingWithoutRequired is the startup warning for messaging reaching users e2ee_required does not cover: their
// DMs can be stored readable, which breaks the promise the required cohort is built for.
const reasonMessagingWithoutRequired = "messaging_without_required"

// featureCouplingWarnings is what Build logs at startup as feature_flag_coupling lines (flag names, modes, a reason and
// an uncovered count; never a uid), in this order: every coupled flag whose parent does not cover it, every rejected
// requirement cycle and unknown parent (flags.Registry.CouplingWarnings); e2ee_required reaching users e2ee_dm does not
// (reasonRequiredFailsClosed); messaging reaching users e2ee_required does not (reasonMessagingWithoutRequired). Each
// uses flags.Registry.Narrower: by mode, and by the count of allowlist entries the other flag's own spec does not
// enable. couplingLevel picks the level.
func featureCouplingWarnings(reg *flags.Registry) []flags.CouplingWarning {
	out := reg.CouplingWarnings()
	for _, pair := range []struct{ flag, by, reason string }{
		{messaging.E2EERequiredFlag, keys.FlagName, reasonRequiredFailsClosed},
		{messaging.FlagName, messaging.E2EERequiredFlag, reasonMessagingWithoutRequired},
	} {
		if w, ok := reg.Narrower(pair.flag, pair.by); ok {
			w.Reason = pair.reason
			out = append(out, w)
		}
	}
	return out
}

// couplingLevel is a feature_flag_coupling line's level: INFO for a parent_narrower finding under messaging with nothing
// uncovered (e2ee_dm or e2ee_required on while MESSAGING alone ramps: the planned rollout, which must not WARN on every
// start); WARN for everything else (required_without_e2ee_dm, messaging_without_required, a cycle, an unknown parent, a
// parent other than messaging such as claim_live under e2ee_required or device_sign_out, and any uncovered count above
// 0). One event name, so an alert keys on level and reason.
func couplingLevel(w flags.CouplingWarning) slog.Level {
	if w.Reason == flags.ReasonParentNarrower && w.Parent == messaging.FlagName && w.Uncovered == 0 {
		return slog.LevelInfo
	}
	return slog.LevelWarn
}
