import 'dart:async' show unawaited;

import 'package:fixnum/fixnum.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:stream_transform/stream_transform.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../core/storage/after_server.dart';
import '../../../../gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import '../../data/identity_repository.dart';
import '../../data/onboarding_step_store.dart';
import '../../../communities/domain/communities_feature_flag.dart'
    show kFeatureCommunities;
import '../../../location/domain/location_feature_flag.dart'
    show kFeatureLocation;
import '../../../media/domain/media_feature_flag.dart' show kFeatureMedia;
import '../../../media/domain/processed_image.dart';
import '../../../profile/domain/profile_extras_rules.dart'
    show kMaxDisplayNameLength;
import '../../domain/handle_rules.dart';
import '../../domain/onboarding_steps.dart';
import 'onboarding_event.dart';
import 'onboarding_state.dart';

const kPhotoNotSavedMessage =
    "Your photo wasn't saved. You can add it in Edit profile.";

/// How long the first step waits for the photo before it goes on without it.
const kPhotoSaveTimeout = Duration(seconds: 30);

/// Uploads a photo and puts it on the caller's profile, which it returns.
typedef ProfilePhotoSaver = Future<identity.Profile> Function(
  ProcessedImage photo,
);

class OnboardingBloc extends Bloc<OnboardingEvent, OnboardingState> {
  OnboardingBloc({
    required IdentityRepository identityRepository,
    OnboardingStepStore stepStore = const NoOnboardingStepStore(),
    ProfilePhotoSaver? savePhoto,
    Uuid? uuid,
  }) : _identityRepository = identityRepository,
       _stepStore = stepStore,
       _savePhotoTo = savePhoto,
       _uuid = uuid ?? const Uuid(),
       super(const OnboardingState()) {
    on<OnboardingUserAuthenticated>(_onUserAuthenticated);
    on<OnboardingUserSignedOut>((event, emit) {
      // Ends the in-flight GetMe of the signed-out user (see _loadMe).
      _session++;
      _uid = null;
      _idempotencyKey = null;
      _flagsLoaded = false;
      _profileCreated = false;
      _resumeSteps = const {};
      _forgetForm();
      emit(const OnboardingState());
    });
    // A burst (several FEATURE_DISABLED answers, repeated Retry taps) collapses
    // into the one GetMe in flight: events arriving meanwhile are dropped. No
    // cool-down after it settles, so a Retry after a failure always runs.
    on<OnboardingRefreshRequested>(_onUserRefreshRequested);
    // The field's value lands in state at once, so Submit can never send a
    // handle the user has already typed past (onboarding audit P1-2); only
    // the server check waits for typing to pause.
    on<OnboardingHandleChanged>((event, emit) {
      final handle = event.handle.trim().toLowerCase();
      // An emptied field takes the next name again.
      if (handle != state.handle) _handleFollowsName = handle.isEmpty;
      _setHandle(handle, emit);
    });
    on<OnboardingHandleCheckRequested>(
      _onHandleCheckRequested,
      // Capture ownership before the debounce timer starts.
      transformer: (events, mapper) => events
          .map((event) => (_session, event))
          .debounce(kHandleCheckDebounce)
          .where((entry) => entry.$1 == _session)
          .switchMap((entry) => mapper(entry.$2)),
    );
    on<OnboardingPhotoChanged>(
      (event, emit) => emit(state.copyWith(photo: event.photo)),
    );
    on<OnboardingDisplayNameChanged>((event, emit) {
      emit(state.copyWith(displayName: event.displayName));
      if (_handleFollowsName) {
        final handle = handleFromName(event.displayName);
        // A free one near it may already stand in for a taken one.
        if (handle != _handleOfName) {
          _handleOfName = handle;
          _setHandle(handle, emit);
        }
      }
    });
    on<OnboardingProfileSubmitted>(_onProfileSubmitted);
    on<OnboardingAreaStepFinished>((event, emit) async {
      if (state.areaStepPending) emit(state.copyWith(areaStepPending: false));
      await _forgetStep(OnboardingStep.area);
    });
    on<OnboardingCommunitiesStepFinished>((event, emit) async {
      if (state.communitiesStepPending) {
        emit(state.copyWith(communitiesStepPending: false));
      }
      await _forgetStep(OnboardingStep.communities);
    });
    // Edit profile / change handle: the server's updated profile replaces
    // the one in state so every screen that reads it sees the new name.
    on<OnboardingProfileUpdated>((event, emit) {
      if (event.profile.userId != state.profile?.userId) return;
      emit(state.copyWith(profile: event.profile));
    });
    // A follow request was answered: lower the drawer badge now; the
    // next GetMe (cached 30 s on the server) reconciles it.
    on<OnboardingFollowRequestAnswered>((event, emit) {
      final next = state.pendingFollowRequestCount - 1;
      emit(state.copyWith(pendingFollowRequestCount: next < 0 ? 0 : next));
    });
    on<OnboardingSignInMethodsNeedReviewChanged>((event, emit) {
      if (state.signInMethodsNeedReview == event.needReview) return;
      emit(state.copyWith(signInMethodsNeedReview: event.needReview));
    });
    on<OnboardingFollowingCountAdjusted>((event, emit) {
      final profile = state.profile;
      if (profile == null || event.delta == 0) return;
      final next = profile.followingCount + Int64(event.delta);
      emit(
        state.copyWith(
          profile: profile.copyWith(
            (p) => p.followingCount = next < Int64.ZERO ? Int64.ZERO : next,
          ),
        ),
      );
    });
    on<OnboardingEmailVerificationDismissed>((event, emit) {
      emit(
        state.copyWith(status: OnboardingStatus.profileRequired, error: null),
      );
    });
  }

  final IdentityRepository _identityRepository;
  final OnboardingStepStore _stepStore;
  final ProfilePhotoSaver? _savePhotoTo;
  final Uuid _uuid;

  /// The optional steps the device remembered for [_uid] at this session's
  /// start (read before the first GetMe, applied by [_emitMe] once the flags
  /// say which of them still show).
  Set<OnboardingStep> _resumeSteps = const {};

  /// The handle is made from the name until the person writes their own.
  bool _handleFollowsName = true;

  /// The last handle made from a name.
  String _handleOfName = '';

  /// The name the sign-in provider knows, to start the form with.
  String _accountName = '';

  void _forgetForm() {
    _handleFollowsName = true;
    _handleOfName = '';
    _accountName = '';
  }

  String? _idempotencyKey;
  String? _uid;
  int _session = 0;
  int? _refreshSession;

  /// The user each emitted state belongs to, captured AT EMISSION
  /// ([onChange] runs synchronously inside `emit`, before the stream
  /// delivers the state). A listener reads it later, when [_uid] may
  /// already be another user's.
  final _owners = Expando<(String?, int)>('onboardingOwner');

  /// The user [state] was emitted for (null: signed out, or a state this
  /// bloc did not emit). Every state is emitted for [_uid] at that moment (a
  /// result for an earlier user is dropped), so a flag listener learns whose
  /// flags those are, which can differ from the auth bloc's user, or from
  /// this bloc's current user, after a switch.
  /// A previous session of the current UID cannot authorize a flag update.
  String? uidOf(OnboardingState state) {
    final owner = _owners[state];
    if (owner == null || (owner.$1 == _uid && owner.$2 != _session)) {
      return null;
    }
    return owner.$1;
  }

  /// The user this bloc serves now (null: signed out). A state whose
  /// [uidOf] differs from it is another user's (Plan 6 Task 1.B,
  /// `e2eeRequiredOf` fails closed then).
  String? get currentUid => _uid;

  /// How many `GetMe` answers this bloc has applied (bumped right before the
  /// state that carries one is emitted). Listeners that must react to a fresh
  /// flag set, and only to that, compare it: the state's `enabledFeatures`
  /// cannot tell (the freezed getter wraps the set on every read, so it is
  /// never identical twice), and an equal set from a new GetMe still counts.
  /// Monotonic for the bloc's life (sign-out does not reset it). The state
  /// carries a copy ([OnboardingState.flagsGeneration]) only so an answer
  /// equal to the current state is still emitted; listeners read this
  /// getter. Plan 6 Task 1.B, security L-new-1; PR 6-2 follow-up.
  int get flagsGeneration => _flagsGeneration;
  int _flagsGeneration = 0;

  @override
  void onChange(Change<OnboardingState> change) {
    super.onChange(change);
    // Overwritten for a (const) state emitted again by another user.
    _owners[change.nextState] = (_uid, _session);
  }

  /// Whether a `GetMe` answered for [_uid] this session, so
  /// `state.enabledFeatures` is the server's flag set rather than the empty
  /// default. The local cache holds the profile only, never the flags.
  bool _flagsLoaded = false;

  /// Whether this session's CreateProfile succeeded for [_uid]. Until a GetMe
  /// confirms it, a PROFILE_REQUIRED (a server instance whose negative
  /// profile cache has not seen the create yet) is a retryable error, never
  /// the form again: a second submit would only collide with the handle the
  /// create already took.
  bool _profileCreated = false;

  Future<void> _onUserAuthenticated(
    OnboardingUserAuthenticated event,
    Emitter<OnboardingState> emit,
  ) async {
    if (_uid != event.user.uid) {
      _flagsLoaded = false;
      _profileCreated = false;
      _forgetForm();
      // A direct account switch (no sign-out between): the previous user's
      // failed refresh and sign-in-method state are not this user's.
      if (state.refreshFailed ||
          state.refreshing ||
          state.signInMethodsNeedReview ||
          state.signInMethodUnconfirmed) {
        emit(
          state.copyWith(
            refreshFailed: false,
            refreshing: false,
            signInMethodsNeedReview: false,
            signInMethodUnconfirmed: false,
          ),
        );
      }
    }
    _session++;
    _uid = event.user.uid;
    _accountName = String.fromCharCodes(
      (event.user.displayName ?? '').trim().runes.take(kMaxDisplayNameLength),
    );
    await _loadMe(emit);
  }

  Future<void> _onUserRefreshRequested(
    OnboardingRefreshRequested event,
    Emitter<OnboardingState> emit,
  ) async {
    // Signed out (e.g. a FEATURE_DISABLED answer arriving after sign-out): no
    // session-less GetMe and nothing emitted into the signed-out state.
    final session = _session;
    if (_uid == null || _refreshSession == session) return;
    _refreshSession = session;
    // The banner's Retry shows its in-flight indicator from this flag.
    if (state.refreshFailed) emit(state.copyWith(refreshing: true));
    try {
      await _loadMe(emit);
    } finally {
      if (_refreshSession == session) _refreshSession = null;
      if (!emit.isDone && _session == session && state.refreshing) {
        emit(state.copyWith(refreshing: false));
      }
    }
  }

  /// Cache-first: render the locally cached profile instantly (if any) while
  /// `GetMe` refreshes it in the background — the client is our cheapest
  /// cache (the cost-first directive), so a warm start never blocks on the
  /// network.
  Future<void> _loadMe(Emitter<OnboardingState> emit) async {
    final session = _session;
    final uid = _uid;
    final cached = uid == null
        ? null
        : await _identityRepository.cachedOwnProfile(uid);
    // Handlers run concurrently: a sign-out (or another user's sign-in) while
    // an await below was pending must not be overwritten by this user's data.
    bool stale() => emit.isDone || _session != session;
    if (stale()) return;
    // Without a cached profile, or right after this session's CreateProfile
    // before any GetMe answered, a failed GetMe has nothing usable to show:
    // the full-screen error (the router's /session-error). Otherwise a
    // failure keeps the cached profile ready behind a non-blocking banner.
    final blocking = cached == null || (_profileCreated && !_flagsLoaded);
    // A Retry from that error state must not render the cached profile as
    // ready first (the router would open Home with every flag off): it shows
    // loading, the error page's spinner, until GetMe answers.
    final retryFromError =
        state.status == OnboardingStatus.error && !_flagsLoaded;
    if (cached != null && !retryFromError) {
      emit(
        state.copyWith(
          status: OnboardingStatus.ready,
          profile: _identityRepository.profileFromCache(cached),
          flagsPending: !_flagsLoaded,
        ),
      );
    } else {
      emit(state.copyWith(status: OnboardingStatus.loading, error: null));
    }

    // The first GetMe of a session that did not create the profile: a sign-up
    // the app was closed in the middle of picks up its optional steps again.
    if (uid != null && !_flagsLoaded && !_profileCreated) {
      _resumeSteps = await _stepStore.read(uid);
      if (stale()) return;
    }

    try {
      var response = await _identityRepository.getMe();
      if (stale()) return;
      response = await _withPhoto(response, emit, stale);
      if (stale()) return;
      _emitMe(emit, response);
    } on AccountRestrictedException {
      if (stale()) return;
      // Suspended (or pending deletion): a cached profile must not keep the
      // app looking normal. AuthGate shows the account-restricted view.
      emit(state.copyWith(accountRestricted: true, flagsPending: false));
    } on SignInMethodUnconfirmedException {
      if (stale()) return;
      // Session cut + unconfirmed sign-in method: a cached profile must not
      // keep the app looking normal. AuthGate shows SignInMethodUnconfirmedView
      // without auto-signing-out in a loop.
      emit(state.copyWith(signInMethodUnconfirmed: true, flagsPending: false));
    } on ProfileRequiredException catch (e) {
      if (stale()) return;
      if (_profileCreated) {
        emit(
          state.copyWith(
            status: OnboardingStatus.error,
            error: e,
            flagsPending: false,
          ),
        );
      } else {
        final name = state.displayName.isEmpty
            ? _accountName
            : state.displayName;
        // Before the status: the form opens with them.
        if (name != state.displayName) {
          emit(state.copyWith(displayName: name));
          if (_handleFollowsName) {
            _setHandle(_handleOfName = handleFromName(name), emit);
          }
        }
        emit(
          state.copyWith(
            status: OnboardingStatus.profileRequired,
            flagsPending: false,
          ),
        );
      }
    } on EmailNotVerifiedException catch (e) {
      if (stale()) return;
      // Provider/verification gate answered on an exempt
      // RPC: same verify-your-email state as CreateProfile.
      emit(
        state.copyWith(
          status: OnboardingStatus.emailVerificationRequired,
          error: e,
          flagsPending: false,
        ),
      );
    } on AppException catch (e) {
      if (stale()) return;
      if (blocking) {
        emit(
          state.copyWith(
            status: OnboardingStatus.error,
            error: e,
            flagsPending: false,
          ),
        );
      } else {
        // A cached profile keeps the app usable (offline warm start): stay
        // ready with whatever flags this session loaded and let the shell
        // offer Retry.
        emit(
          state.copyWith(
            status: OnboardingStatus.ready,
            refreshFailed: true,
            refreshing: false,
            flagsPending: false,
          ),
        );
      }
    }
  }

  /// A successful `GetMe`: the profile and the server's flag set, in one emit.
  void _emitMe(
    Emitter<OnboardingState> emit,
    identity.GetMeResponse response, {
    bool? isSubmitting,
  }) {
    // The first GetMe after this session's CreateProfile (the create flow or
    // the Retry after it): the optional steps whose flag is on.
    final afterCreate = _profileCreated && !_flagsLoaded;
    final location = response.enabledFeatures.contains(kFeatureLocation);
    final communities = response.enabledFeatures.contains(kFeatureCommunities);
    // Steps remembered from a sign-up the app was closed in: only the ones
    // whose flag is still on show; the device forgets the others.
    final resume = afterCreate ? const <OnboardingStep>{} : _resumeSteps;
    _resumeSteps = const {};
    final resumeArea = location && resume.contains(OnboardingStep.area);
    final resumeCommunities =
        communities && resume.contains(OnboardingStep.communities);
    final uid = _uid;
    if (uid != null &&
        resume.isNotEmpty &&
        (resumeArea != resume.contains(OnboardingStep.area) ||
            resumeCommunities != resume.contains(OnboardingStep.communities))) {
      unawaited(
        _storeSteps(uid, {
          if (resumeArea) OnboardingStep.area,
          if (resumeCommunities) OnboardingStep.communities,
        }),
      );
    }
    _flagsLoaded = true;
    _flagsGeneration++;
    emit(
      state.copyWith(
        status: OnboardingStatus.ready,
        areaStepPending:
            state.areaStepPending || (afterCreate && location) || resumeArea,
        communitiesStepPending:
            state.communitiesStepPending ||
            (afterCreate && communities) ||
            resumeCommunities,
        profile: response.profile,
        enabledFeatures: response.enabledFeatures.toSet(),
        featuresNeedingUpdate: response.featuresNeedingUpdate.toSet(),
        unreadNotificationCount: response.unreadNotificationCount.toInt(),
        unreadConversationCount: response.unreadConversationCount.toInt(),
        pendingFollowRequestCount: response.pendingFollowRequestCount.toInt(),
        accountRestricted: false,
        signInMethodsNeedReview: response.signInMethodsNeedReview,
        signInMethodUnconfirmed: false,
        refreshFailed: false,
        refreshing: false,
        flagsPending: false,
        isSubmitting: isSubmitting ?? state.isSubmitting,
        error: null,
        // Makes this state differ from the last even when the answer is the
        // same, so it is emitted and the generation listeners run.
        flagsGeneration: _flagsGeneration,
      ),
    );
  }

  void _setHandle(String handle, Emitter<OnboardingState> emit) {
    if (handle == state.handle &&
        state.handleCheckStatus != HandleCheckStatus.idle) {
      return; // Same text again (a formatter echo): its check stands.
    }
    if (handle.isEmpty) {
      emit(
        state.copyWith(
          handle: handle,
          handleCheckStatus: HandleCheckStatus.idle,
          handleCheckMessage: '',
          handleSuggestions: const [],
        ),
      );
      return;
    }
    final issue = localHandleIssue(handle);
    if (issue != null) {
      emit(
        state.copyWith(
          handle: handle,
          handleCheckStatus: HandleCheckStatus.unavailable,
          handleCheckMessage: issue,
          handleSuggestions: const [],
        ),
      );
      return;
    }
    // `checking` turns Continue off until this exact handle has an answer.
    emit(
      state.copyWith(
        handle: handle,
        handleCheckStatus: HandleCheckStatus.checking,
        handleCheckMessage: '',
        handleSuggestions: const [],
      ),
    );
    add(OnboardingHandleCheckRequested(handle));
  }

  Future<void> _onHandleCheckRequested(
    OnboardingHandleCheckRequested event,
    Emitter<OnboardingState> emit,
  ) async {
    final handle = event.handle;
    // The field moved on (or a submit already settled it): no RPC.
    if (state.handle != handle ||
        state.handleCheckStatus != HandleCheckStatus.checking) {
      return;
    }
    final uid = _uid;
    bool stale() => emit.isDone || _uid != uid;
    try {
      final response = await _identityRepository.checkHandleAvailability(
        handle,
      );
      if (stale() || state.handle != handle) return; // or a newer keystroke
      final check = handleCheckFromAnswer(response);
      emit(
        state.copyWith(
          handleCheckStatus: check.status,
          handleCheckMessage: check.message,
        ),
      );
      if (isHandleTakenAnswer(response)) await _suggest(handle, emit, stale);
    } on EmailNotVerifiedException catch (e) {
      // Not "handle unavailable": the account itself must verify first
      // (A2/A10 gate). CreateProfileScreen renders VerifyEmailView.
      if (stale() || state.handle != handle) return;
      emit(
        state.copyWith(
          handleCheckStatus: HandleCheckStatus.idle,
          handleCheckMessage: '',
          status: OnboardingStatus.emailVerificationRequired,
          error: e,
        ),
      );
    } on AppException catch (e) {
      // N1: a rate-limited (or otherwise failed) probe says nothing about the
      // handle. `unknown` keeps submit enabled; CreateProfile validates again.
      if (stale() || state.handle != handle) return;
      final check = handleCheckFromError(e, saveVerb: 'continue');
      emit(
        state.copyWith(
          handleCheckStatus: check.status,
          handleCheckMessage: check.message,
        ),
      );
    }
  }

  /// Free handles near the taken [handle] (a SuggestHandles call, only after
  /// a TAKEN answer, never for a format or reserved one). The repository
  /// answers nothing while the server has the feature off.
  Future<void> _suggest(
    String handle,
    Emitter<OnboardingState> emit,
    bool Function() stale,
  ) async {
    final handles = await _identityRepository.suggestHandles(handle);
    if (stale() || state.handle != handle || handles.isEmpty) return;
    if (!_handleFollowsName) {
      emit(state.copyWith(handleSuggestions: handles));
      return;
    }
    // Nobody asked for the taken one: a free one takes its place.
    emit(
      state.copyWith(
        handle: handles.first,
        handleCheckStatus: HandleCheckStatus.available,
        handleCheckMessage: '',
        handleSuggestions: handles.sublist(1),
      ),
    );
  }

  /// [response] with the chosen photo on its profile, after this session's
  /// CreateProfile. The profile exists by now, so a photo that does not make it
  /// never holds the steps up: the form says so and Edit profile has the field.
  Future<identity.GetMeResponse> _withPhoto(
    identity.GetMeResponse response,
    Emitter<OnboardingState> emit,
    bool Function() stale,
  ) async {
    final photo = state.photo;
    if (photo == null || !_profileCreated) return response;
    final save = _savePhotoTo;
    try {
      if (save == null || !response.enabledFeatures.contains(kFeatureMedia)) {
        throw const UnknownApiException(kPhotoNotSavedMessage);
      }
      final profile = await save(photo).timeout(kPhotoSaveTimeout);
      if (!stale()) emit(state.copyWith(photo: null));
      return response.deepCopy()..profile = profile;
    } catch (_) {
      if (!stale()) {
        emit(
          state.copyWith(
            photo: null,
            error: const UnknownApiException(kPhotoNotSavedMessage),
          ),
        );
      }
      return response;
    }
  }

  Future<void> _onProfileSubmitted(
    OnboardingProfileSubmitted event,
    Emitter<OnboardingState> emit,
  ) async {
    if (!state.canSubmit) return;
    // Stable per attempt so a retried request after a dropped response is
    // deduplicated server-side instead of creating a second profile
    // (the idempotency rule).
    _idempotencyKey ??= _uuid.v4();
    final session = _session;
    bool stale() => emit.isDone || _session != session;
    emit(state.copyWith(isSubmitting: true, error: null));
    try {
      final profile = await _identityRepository.createProfile(
        handle: state.handle,
        displayName: state.displayName.trim(),
        idempotencyKey: _idempotencyKey!,
      );
      if (stale()) return;
      _idempotencyKey = null;
      _profileCreated = true;
      await _rememberSteps(_uid);
      if (stale()) return;
      await _loadMeAfterCreate(emit, profile, stale);
    } on HandleTakenException catch (e) {
      if (stale()) return;
      emit(
        state.copyWith(
          isSubmitting: false,
          handleCheckStatus: HandleCheckStatus.unavailable,
          handleCheckMessage: e.message,
        ),
      );
      await _suggest(state.handle, emit, stale);
    } on EmailNotVerifiedException catch (e) {
      if (stale()) return;
      // The client gated the form on AuthBloc's cached Firebase user, but the
      // ID token the server checked was stale (e.g. the force-refresh after
      // "I opened the link" failed — see AuthBloc._onVerificationCheckRequested).
      // Send the user back through verification instead of a bare error
      // snackbar: CreateProfileScreen renders VerifyEmailView in place for
      // this status, and its "I opened the link" button forces a fresh token.
      emit(
        state.copyWith(
          isSubmitting: false,
          status: OnboardingStatus.emailVerificationRequired,
          error: e,
        ),
      );
    } on AppException catch (e) {
      if (stale()) return;
      // A lost answer says nothing about whether the create committed. The
      // server replays a create by uid and keeps the first handle, so handing
      // the form back now would let the user edit the handle and silently get
      // the old one on Retry (onboarding audit P2-1). GetMe settles it first.
      if (_outcomeUnknown(e) && await _recoverCommittedCreate(emit, stale)) {
        return;
      }
      if (stale()) return;
      emit(state.copyWith(isSubmitting: false, error: e));
    }
  }

  /// A transport failure or an unrecognised answer: the request may have
  /// committed. Every other error is a definite refusal.
  static bool _outcomeUnknown(AppException e) =>
      e is NetworkException || e is UnknownApiException;

  /// After a CreateProfile whose outcome is unknown: true when GetMe shows the
  /// profile exists (the create committed; the app carries on as created, the
  /// photo included) or the attempt went stale; false when GetMe failed
  /// too or says there is no profile, so the caller shows the create's error.
  Future<bool> _recoverCommittedCreate(
    Emitter<OnboardingState> emit,
    bool Function() stale,
  ) async {
    identity.GetMeResponse response;
    try {
      response = await _identityRepository.getMe();
    } on AppException {
      return false;
    }
    if (stale()) return true;
    _idempotencyKey = null;
    _profileCreated = true;
    unawaited(_rememberSteps(_uid));
    response = await _withPhoto(response, emit, stale);
    if (stale()) return true;
    _emitMe(emit, response, isSubmitting: false);
    return true;
  }

  /// The steps only bring an optional page back after a restart: a device that
  /// cannot store them (a full disk) must not hold the sign-up up.
  Future<void> _storeSteps(String uid, Set<OnboardingStep> steps) =>
      storeAfterServer(() => _stepStore.write(uid, steps));

  /// The profile was just created: until the optional steps are finished or
  /// skipped, a restart shows them again. Which of them apply is settled by
  /// the flags of the next GetMe that reads them back.
  Future<void> _rememberSteps(String? uid) async {
    if (uid == null) return;
    await _storeSteps(uid, const {
      OnboardingStep.area,
      OnboardingStep.communities,
    });
  }

  /// [step] was finished or skipped: a restart no longer shows it.
  Future<void> _forgetStep(OnboardingStep step) async {
    final uid = _uid;
    if (uid == null) return;
    final steps = await _stepStore.read(uid);
    if (!steps.contains(step) || _uid != uid) return;
    await _storeSteps(uid, {...steps}..remove(step));
  }

  /// The profile exists now; `GetMe` brings the caller's flags. Until it
  /// answers the form stays submitting, so the app never opens with an
  /// empty flag set ("coming soon" everywhere). A failure is the recoverable
  /// error state (Retry runs `GetMe` again), never the form: the create is
  /// done and a second one would only replay it.
  Future<void> _loadMeAfterCreate(
    Emitter<OnboardingState> emit,
    identity.Profile created,
    bool Function() stale,
  ) async {
    try {
      var response = await _identityRepository.getMe();
      if (stale()) return;
      response = await _withPhoto(response, emit, stale);
      if (stale()) return;
      _emitMe(emit, response, isSubmitting: false);
    } on AccountRestrictedException {
      if (stale()) return;
      emit(
        state.copyWith(
          isSubmitting: false,
          profile: created,
          accountRestricted: true,
        ),
      );
    } on SignInMethodUnconfirmedException {
      if (stale()) return;
      emit(
        state.copyWith(
          isSubmitting: false,
          profile: created,
          signInMethodUnconfirmed: true,
        ),
      );
    } on AppException catch (e) {
      if (stale()) return;
      // Includes a PROFILE_REQUIRED from a server instance whose negative
      // profile cache has not seen the create yet: retry, not the form.
      emit(
        state.copyWith(
          isSubmitting: false,
          status: OnboardingStatus.error,
          profile: created,
          error: e,
        ),
      );
    }
  }
}
