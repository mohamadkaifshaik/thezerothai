import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import '../../domain/handle_rules.dart' show HandleCheckStatus;

part 'onboarding_state.freezed.dart';

enum OnboardingStatus {
  /// No signed-in user yet, or we haven't asked `GetMe` yet.
  unknown,
  loading,

  /// `GetMe` returned `ERROR_REASON_PROFILE_REQUIRED` — show create-profile.
  profileRequired,

  /// `CreateProfile` returned `ERROR_REASON_EMAIL_NOT_VERIFIED` — the client
  /// thought the address was verified (it gated the form on `AuthBloc`'s
  /// cached Firebase user), but the ID token the server checked was stale.
  /// `CreateProfileScreen` shows `VerifyEmailView` in place so the user can
  /// force a fresh token, then go back and retry.
  emailVerificationRequired,

  /// The caller has a profile. Onboarding is done.
  ready,
  error,
}

@freezed
abstract class OnboardingState with _$OnboardingState {
  const factory OnboardingState({
    @Default(OnboardingStatus.unknown) OnboardingStatus status,
    identity.Profile? profile,
    @Default('') String handle,
    @Default('') String displayName,
    // CreateProfile has no field for it: it is saved right after.
    @Default('') String bio,
    @Default(HandleCheckStatus.idle) HandleCheckStatus handleCheckStatus,
    @Default('') String handleCheckMessage,
    // Free handles near a taken one (SuggestHandles), at most 5; empty while
    // none were asked for, the flag is off or the server had none.
    @Default(<String>[]) List<String> handleSuggestions,
    @Default(false) bool isSubmitting,
    AppException? error,
    // Server feature flags enabled for the caller, e.g.
    // "graph". Populated from `GetMe.enabled_features`, which costs 0 extra
    // Firestore reads. A cached-profile render (before `GetMe` resolves)
    // keeps whatever was known from the previous fetch this session; a name
    // this set doesn't contain is treated as off.
    @Default(<String>{}) Set<String> enabledFeatures,
    // `GetMe.features_needing_update`: features this build is too old to use
    // (today only "messaging"). Each is also missing from [enabledFeatures].
    // Empty while no server floor is raised, and for a server that predates
    // the field.
    @Default(<String>{}) Set<String> featuresNeedingUpdate,
    // `GetMe.unread_notification_count` (capped server-side at 100), seeded
    // into the unread badge on every fresh GetMe; 0 extra reads.
    @Default(0) int unreadNotificationCount,
    // `GetMe.unread_conversation_count` (0 unless `messaging` is on for the caller, capped at 100 server-side),
    // seeded into
    // the Messages badge on every fresh GetMe; 0 extra reads.
    @Default(0) int unreadConversationCount,
    // `GetMe.pending_follow_request_count`: set for a protected caller
    // only, capped at 1,000 and cached 30 s server-side. Drives the drawer
    // badge; an answered request lowers it locally (no GetMe refetch).
    @Default(0) int pendingFollowRequestCount,
    // The caller's account is suspended or being deleted: nearly every RPC
    // answers ACCOUNT_RESTRICTED, including GetMe (AccountRestrictedView).
    // Cleared by the next successful GetMe.
    @Default(false) bool accountRestricted,
    // `GetMe.sign_in_methods_need_review`: true when this session's token
    // shows a sign-in method that the account has not confirmed yet (always
    // false with `sign_in_methods` off). Drives the Settings review banner.
    @Default(false) bool signInMethodsNeedReview,
    // The account has a session cut and this session signed in with a method
    // the account has not confirmed (`ERROR_REASON_SIGN_IN_METHOD_UNCONFIRMED`).
    // AuthGate shows `SignInMethodUnconfirmedView` (no auto-sign-out loop).
    // Cleared by the next successful GetMe or sign-out.
    @Default(false) bool signInMethodUnconfirmed,
    // The last GetMe failed while a cached profile kept the app usable: the
    // shell shows a non-blocking "couldn't refresh" banner with Retry. The
    // flags stay whatever this session loaded (none on a cold start; flags
    // are never persisted). Cleared by the next successful GetMe.
    @Default(false) bool refreshFailed,
    // A Retry of that failed refresh is in flight: the banner shows progress
    // and ignores taps. Only set while `refreshFailed` is.
    @Default(false) bool refreshing,
    // A cached profile is showing (status ready) but this session's first
    // GetMe has not answered, so `enabledFeatures` is not known yet: the shell
    // keeps the splash instead of drawing the flags-off placeholder.
    // Cleared by any GetMe outcome.
    @Default(false) bool flagsPending,
    // This session's CreateProfile just succeeded and `media` is on, or the
    // app restarted before the photo step was finished or skipped
    // (`OnboardingStepStore`): the optional "Add a profile photo" step shows
    // before Home. Cleared by finishing or skipping the step and by sign-out.
    @Default(false) bool photoStepPending,
    // The app restarted before the area step was finished or skipped, and
    // `location` is on (`OnboardingStepStore`): the router opens the area
    // step on this start. Right after this session's CreateProfile the
    // router reaches the area step on its own, so this stays false then.
    // Cleared by finishing or skipping the step and by sign-out.
    @Default(false) bool areaStepPending,
    // This session's CreateProfile just succeeded and `communities` is on, or
    // the app restarted before the communities step was finished or skipped
    // (`OnboardingStepStore`): the optional "Make Home yours" step shows
    // before Home. Cleared by finishing or skipping the step and by sign-out.
    @Default(false) bool communitiesStepPending,
    // `OnboardingBloc.flagsGeneration` at the last successful GetMe this
    // state carries (0: none since sign-out). Part of equality on purpose: a
    // GetMe that answers exactly what the state already holds must still
    // emit (bloc drops a state equal to the last one), or listeners that
    // reset on a fresh answer (remembered FEATURE_DISABLED in the service
    // gates, the claim clock) never hear of it. Only a successful GetMe moves
    // it; a failed one keeps it (fail closed). Listeners compare the bloc's
    // getter, which never goes back on sign-out.
    @Default(0) int flagsGeneration,
  }) = _OnboardingState;

  const OnboardingState._();

  /// The caller is signed in but the server's flag set is not known yet (no
  /// answer from `GetMe`, cached or otherwise), so no flagged UI may draw.
  bool get featuresPending =>
      !accountRestricted &&
      !signInMethodUnconfirmed &&
      (flagsPending ||
          status == OnboardingStatus.unknown ||
          status == OnboardingStatus.loading);

  bool get canSubmit =>
      !isSubmitting &&
      (handleCheckStatus == HandleCheckStatus.available ||
          handleCheckStatus == HandleCheckStatus.unknown) &&
      displayName.trim().isNotEmpty;
}
