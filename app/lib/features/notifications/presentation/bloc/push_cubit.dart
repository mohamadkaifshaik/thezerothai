import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../gen/dzeroth/notifications/v1/notifications.pbenum.dart'
    show DevicePlatform;
import '../../data/local_message_notifier.dart';
import '../../data/notifications_repository.dart';
import '../../data/push_messaging.dart';
import '../../domain/notification_location.dart';

/// What the push prompt and the notifications screen render.
@immutable
class PushState {
  const PushState({
    this.supported = false,
    this.permission = PushPermission.notDetermined,
    this.permissionKnown = false,
    this.requesting = false,
    this.received = 0,
    this.registered = false,
    this.messagePushes = 0,
    this.lastMessageConversationId = '',
    this.groupPushes = 0,
    this.lastGroupId = '',
  });

  /// iOS/Android with the flag on. False on web: no prompt, no token.
  final bool supported;
  final PushPermission permission;

  /// [permission] was read from the OS (by `start` or `enable`). Before that
  /// it is only the default, so a user who already granted push would look
  /// like "not asked yet"; the opt-in card waits for this.
  final bool permissionKnown;

  final bool requesting;

  /// Foreground messages received this session (the screen refreshes when it
  /// grows: an FCM nudge, never polling).
  final int received;

  /// This device's registration reached the server (RegisterDevice answered)
  /// in this session. False before that, after sign-out and while the flag is
  /// off.
  final bool registered;

  /// Foreground direct-message pushes received this session, counted
  /// apart from [received]: they never refresh the notifications list. The
  /// open inbox or conversation reacts when it grows (an FCM nudge, never
  /// polling); [lastMessageConversationId] says which conversation.
  final int messagePushes;
  final String lastMessageConversationId;

  /// Foreground group chat pushes and sync nudges received this session,
  /// counted apart from [messagePushes] (group ids have the conversation id
  /// shape, so the direct-message pipeline must never see them);
  /// [lastGroupId] says which group.
  final int groupPushes;
  final String lastGroupId;

  /// Offer the in-app "Turn on notifications" prompt.
  bool get canPrompt =>
      supported && permission == PushPermission.notDetermined && !requesting;

  PushState copyWith({
    bool? supported,
    PushPermission? permission,
    bool? permissionKnown,
    bool? requesting,
    int? received,
    bool? registered,
    int? messagePushes,
    String? lastMessageConversationId,
    int? groupPushes,
    String? lastGroupId,
  }) {
    return PushState(
      supported: supported ?? this.supported,
      permission: permission ?? this.permission,
      permissionKnown: permissionKnown ?? this.permissionKnown,
      requesting: requesting ?? this.requesting,
      received: received ?? this.received,
      registered: registered ?? this.registered,
      messagePushes: messagePushes ?? this.messagePushes,
      lastMessageConversationId:
          lastMessageConversationId ?? this.lastMessageConversationId,
      groupPushes: groupPushes ?? this.groupPushes,
      lastGroupId: lastGroupId ?? this.lastGroupId,
    );
  }
}

/// Push registration and message handling.
///
/// - Never asks for permission by itself: [start] only reads the current
///   status; [enable] is called from the in-app prompt (an explicit tap).
/// - With permission granted, the token is registered once per [start], and
///   again on every token refresh and new sign-in ([registerAgain]).
///   `device_id` is a random per-install id kept in drift, never the token.
/// - A tap on a push (background or cold start) is handed to [onOpen] as an
///   app location; a foreground message is handed to [onForeground] (the
///   badge) and bumps [PushState.received]. A direct-message push
///   (`type=message`) is different: it goes to [onMessagePush] and bumps
///   [PushState.messagePushes] only, so it never reaches [onForeground] (the
///   notifications badge) or [PushState.received] (the notifications list).
/// - [openLaunch] opens the notification that launched the app as soon as
///   the router exists, before GetMe answers (audit P1-4); [start] then never
///   opens it a second time.
/// - [resume] (app back in the foreground) opens a tapped message
///   notification, hands queued Mark-as-read and Inline-reply actions to
///   [onNotificationActions] (audit P0-2), and re-reads the OS permission: a
///   revoked permission unregisters this device server-side, a granted one
///   registers it (audit P1-11).
/// - A `badge_sync` push (the inbox was seen on another device) clears the
///   posted activity notifications and calls [onBadgeSync] (audit P1-6).
/// - [unregister] is best effort and never throws: sign-out must not wait on
///   it for long.
/// - Registration failures are never user-facing; push is a convenience
///   layer over the in-app list.
class PushCubit extends Cubit<PushState> {
  PushCubit({
    required PushMessaging messaging,
    required NotificationsRepository repository,
    this.onOpen,
    this.onForeground,
    this.onMessagePush,
    this.onUnexpectedError,
    LocalMessageNotifier? notifier,
    Uuid? uuid,
  }) : _messaging = messaging,
       _repository = repository,
       _notifier = notifier,
       _uuid = uuid ?? const Uuid(),
       super(PushState(supported: messaging.supported));

  final PushMessaging _messaging;
  final NotificationsRepository _repository;

  /// The native message notifications (Android); null where there are none.
  final LocalMessageNotifier? _notifier;
  final Uuid _uuid;

  /// Opens an app location (`/post/:id`, `/u/:id`) for a tapped push. Set by
  /// `AppWidget` once the router exists (the cubit is built in bootstrap, so
  /// the sign-out hook can reach it).
  void Function(String location)? onOpen;

  /// Called for a foreground message (the badge). Set by `AppWidget`, which
  /// knows whether the notifications list is already open.
  VoidCallback? onForeground;

  /// Called with the foreground social [PushMessage] so `AppWidget` can show
  /// an in-app activity banner with deep-link navigation.
  void Function(PushMessage message)? onSocialPush;

  /// Called with the conversation id for a foreground direct-message push (the
  /// Messages badge). Set by `AppWidget`.
  void Function(String conversationId)? onMessagePush;
  final void Function(Object error, StackTrace stack)? onUnexpectedError;

  Object? _routing;

  /// Each root owns only its binding, even when the next root mounts first.
  VoidCallback bindRouting({
    required void Function(String) open,
    required VoidCallback foreground,
    required void Function(PushMessage) social,
    required void Function(String) message,
  }) {
    final token = _routing = Object();
    bool live() => !isClosed && identical(_routing, token);
    onOpen = (location) {
      if (live()) open(location);
    };
    onForeground = () {
      if (live()) foreground();
    };
    onSocialPush = (push) {
      if (live()) social(push);
    };
    onMessagePush = (id) {
      if (live()) message(id);
    };
    return () {
      if (!identical(_routing, token)) return;
      _routing = null;
      onOpen = null;
      onForeground = null;
      onSocialPush = null;
      onMessagePush = null;
    };
  }

  /// The inbox was marked seen on another device: clear the badge. Set by
  /// `AppWidget`.
  VoidCallback? onBadgeSync;

  /// Runs queued notification actions (Mark as read, Inline reply) taken while
  /// the app was not running them. Set by `AppWidget`, which owns messaging.
  Future<void> Function(List<PendingNotificationAction> actions)?
  onNotificationActions;

  /// The launch notification was already opened by [openLaunch].
  bool _launchHandled = false;

  /// Any registered platform (Android, iOS, Web): the server pushes each
  /// message at high priority, so a visible thread may poll at the slower hot
  /// interval while relying on instant FCM nudges.
  bool get pushCoversThreads =>
      state.registered &&
      (_messaging.platform == DevicePlatform.DEVICE_PLATFORM_ANDROID ||
          _messaging.platform == DevicePlatform.DEVICE_PLATFORM_IOS ||
          _messaging.platform == DevicePlatform.DEVICE_PLATFORM_WEB);

  final List<StreamSubscription<Object?>> _subs = [];
  bool _started = false;

  // Token reads can create a token. Order them and the server mutations
  // with cleanup, even if the sign-out caller stopped waiting. Only the
  // queue tail swallows errors so a failed operation cannot block a restart.
  late Future<void> _tokenOps = Future<void>.value();

  Future<T> _enqueue<T>(Future<T> Function() operation) {
    final result = _tokenOps.then((_) => operation());
    _tokenOps = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  /// Bumped by [start] and [stop]/[unregister]: every await in a run checks
  /// that its session is still current, so a start that raced a stop never
  /// leaves listeners behind or registers a device after sign-out.
  int _session = 0;

  /// Stops and sign-out block registration until the next [start].
  bool _unregistered = false;

  /// Starts listening (once per session) and, when permission is already
  /// granted, registers this device. No-op on web and with the flag off.
  Future<void> start() => _start();

  // A failed sign-out can arrive before unregister finishes. Retire the
  // invalidated listeners behind that work without deleting another token,
  // resetting foreground counters or replaying the launch notification.
  Future<void> recoverAfterFailedSignOut({required bool Function() isCurrent}) {
    if (isClosed || !_started || !_unregistered || !isCurrent()) {
      return Future<void>.value();
    }
    _started = false;
    unawaited(_retireListeners(invalidateToken: false));
    return _start(recovery: isCurrent);
  }

  bool Function()? _recoveryOwner;

  bool get _accessAllowed {
    final owner = _recoveryOwner;
    return _repository.enabled && (owner == null || owner());
  }

  Future<void> _start({bool Function()? recovery}) async {
    if (_started || isClosed) return;
    if (!_messaging.supported || !_repository.enabled) return;
    _started = true;
    _recoveryOwner = recovery;
    _unregistered = false;
    final session = ++_session;
    bool stale() => isClosed || session != _session || !_accessAllowed;
    try {
      await _tokenOps;
      if (stale()) return;
      final revision = _permissionRevision;
      var permission = await _messaging.permission();
      if (stale()) return;
      // A prompt from a previous session may have settled during this read.
      if (revision != _permissionRevision && !state.requesting) {
        permission = await _messaging.permission();
        if (stale()) return;
      }
      emit(
        state.copyWith(
          permission: permission,
          permissionKnown: true,
          requesting: recovery == null ? state.requesting : false,
        ),
      );
      // A refresh during the cold-start lookup already supplies the token.
      final registration = _registration;
      _subs
        ..add(
          _messaging.onTokenRefresh.listen((token) {
            if (!stale() && state.permission == PushPermission.granted) {
              _onTokenRefresh(token);
            }
          }),
        )
        ..add(
          _messaging.onForegroundMessage.listen((message) {
            if (!stale()) _onForegroundMessage(message);
          }),
        )
        ..add(
          _messaging.onOpenedApp.listen((message) {
            if (!stale()) _open(message);
          }),
        );
      if (!_launchHandled && recovery == null) {
        _launchHandled = true;
        final launch = await _messaging.initialMessage();
        if (stale()) return;
        if (launch != null) _open(launch);
      }
      if (!stale() &&
          permission == PushPermission.granted &&
          registration == _registration) {
        await _register();
      }
      if (stale()) return;
      await _drainNative();
    } catch (error, stack) {
      if (!stale()) onUnexpectedError?.call(error, stack);
    }
  }

  int _permissionRevision = 0;

  /// A prompt outlived its owner. Only an active session that has finished
  /// startup and still needs an answer may read the device setting again.
  Future<void> _recheckPermission() async {
    final session = _session;
    final revision = _permissionRevision;
    bool eligible() =>
        !isClosed &&
        session == _session &&
        revision == _permissionRevision &&
        _started &&
        !_unregistered &&
        _accessAllowed &&
        state.permissionKnown &&
        state.canPrompt;
    if (!eligible()) return;
    try {
      final permission = await _messaging.permission();
      if (!eligible() || permission == state.permission) return;
      emit(state.copyWith(permission: permission));
      if (permission == PushPermission.granted) await _register();
    } catch (error, stack) {
      if (eligible()) onUnexpectedError?.call(error, stack);
    }
  }

  /// Refused in the system settings, where only the person can undo it: that
  /// page can be opened. The answer is read when the app comes back ([resume]).
  bool get canOpenSettings =>
      state.supported &&
      state.permission == PushPermission.denied &&
      _messaging.canOpenSettings;

  Future<void> openSettings() async {
    try {
      await _messaging.openSettings();
    } catch (error, stack) {
      onUnexpectedError?.call(error, stack);
    }
  }

  /// The in-app prompt's action: asks the OS, then registers on grant.
  Future<void> enable() async {
    if (isClosed || _unregistered || !state.canPrompt || !_accessAllowed) {
      return;
    }
    final session = _session;
    bool stale() => isClosed || session != _session;
    final registration = _registration;
    emit(state.copyWith(requesting: true));
    try {
      final permission = await _messaging.requestPermission();
      _permissionRevision++;
      if (stale()) {
        await _recheckPermission();
        return;
      }
      if (!_accessAllowed) {
        emit(state.copyWith(requesting: false));
        return;
      }
      emit(
        state.copyWith(
          permission: permission,
          permissionKnown: true,
          requesting: false,
        ),
      );
      if (!stale() &&
          permission == PushPermission.granted &&
          registration == _registration) {
        await _register();
      }
    } catch (error, stack) {
      if (stale()) return;
      if (_accessAllowed) onUnexpectedError?.call(error, stack);
      emit(state.copyWith(requesting: false));
    }
  }

  /// A refreshed FCM token: the server still holds the old one until the new
  /// one is answered, so this device is not known to be reachable meanwhile
  /// (threads poll at the faster interval) and, if the call fails, not
  /// afterwards either. `registered` is true again only on success.
  void _onTokenRefresh(String token) {
    if (isClosed) return;
    if (state.registered) emit(state.copyWith(registered: false));
    unawaited(_register(token));
  }

  /// Registers this device again, for a sign-in that replaced the one it is
  /// registered under (the person confirmed it is them, or changed their
  /// password): ending the older sign-in on the server drops what is still
  /// registered under it. A failure is tried again by [resume]. Never throws.
  Future<void> registerAgain() async {
    if (isClosed ||
        !_started ||
        _unregistered ||
        state.permission != PushPermission.granted) {
      return;
    }
    if (state.registered) emit(state.copyWith(registered: false));
    await _register();
  }

  void _onForegroundMessage(PushMessage message) {
    if (isClosed) return;
    if (message.isBadgeSync) {
      // Seen on another device: no list refresh, no badge bump.
      unawaited(_notifier?.cancelSocial());
      onBadgeSync?.call();
      return;
    }
    if (message.isGroupNudge) {
      // A group push or sync nudge: its own counter. A malformed id names
      // nothing; drop it.
      if (message.location == null) return;
      emit(
        state.copyWith(
          groupPushes: state.groupPushes + 1,
          lastGroupId: message.conversationId,
        ),
      );
      return;
    }
    if (message.isMessagingNudge) {
      // A direct message or silent sync/read nudge: its own nudge stream. A
      // push without a well-formed conversation id names nothing; drop it.
      if (message.location == null) return;
      // Only a real new message bumps the Messages unread badge; silent
      // commit/welcome/read nudges wake the thread/MLS sync without touching
      // the badge.
      if (message.isMessage) {
        onMessagePush?.call(message.conversationId);
      }
      emit(
        state.copyWith(
          messagePushes: state.messagePushes + 1,
          lastMessageConversationId: message.conversationId,
        ),
      );
      return;
    }
    onForeground?.call();
    onSocialPush?.call(message);
    emit(state.copyWith(received: state.received + 1));
  }

  void _open(PushMessage message) {
    final location = message.location;
    if (location == null) return;
    if (message.isMessage) {
      // The conversation is about to show: its notification is done.
      unawaited(_notifier?.cancelConversation(message.conversationId));
    }
    onOpen?.call(location);
  }

  /// Opens the notification that launched the app (an FCM notification or one
  /// of the app's own message notifications), once, without waiting for GetMe
  /// or the notifications flag: the tap is the user's intent and the router
  /// guards the route. Call once [onOpen] is set. Never throws.
  Future<void> openLaunch() async {
    if (_launchHandled || isClosed || !_messaging.supported) return;
    _launchHandled = true;
    try {
      final launch = await _messaging.initialMessage();
      if (isClosed) return;
      if (launch != null) {
        _open(launch);
        return;
      }
      await _openTappedConversation();
    } catch (error, stack) {
      onUnexpectedError?.call(error, stack);
    }
  }

  /// The app is in the foreground again. See the class comment. No-op before
  /// [start] (flag off or signed out). Never throws.
  Future<void> resume() async {
    if (!_started || isClosed) return;
    final session = _session;
    bool stale() => isClosed || session != _session;
    try {
      final before = state.permission;
      final permission = await _messaging.permission();
      if (stale()) return;
      if (permission != before) {
        emit(state.copyWith(permission: permission, permissionKnown: true));
      }
      if (permission == PushPermission.granted &&
          !state.registered &&
          (permission != before || _registerDue())) {
        await _register();
      } else if (permission != PushPermission.granted &&
          before == PushPermission.granted) {
        await _forgetDevice();
      }
      if (stale()) return;
      await _drainNative();
    } catch (error, stack) {
      onUnexpectedError?.call(error, stack);
    }
  }

  /// Clears this device's posted activity notifications (the inbox was seen
  /// here). Best effort.
  Future<void> clearActivityNotifications() async {
    await _notifier?.cancelSocial();
  }

  Future<void> _openTappedConversation() async {
    final id = await _notifier?.takeOpenedConversation();
    if (isClosed || id == null) return;
    _open(PushMessage(type: kNotificationTypeMessage, conversationId: id));
  }

  /// A tapped message notification, then the queued notification actions.
  Future<void> _drainNative() async {
    final notifier = _notifier;
    if (notifier == null) return;
    await _openTappedConversation();
    final run = onNotificationActions;
    if (run == null || isClosed) return;
    final actions = await notifier.takePendingActions();
    if (actions.isNotEmpty && !isClosed) await run(actions);
  }

  /// The OS permission was revoked: the server stops pushing this device. The
  /// FCM token is kept, so turning the permission back on registers it again
  /// on the next [resume].
  Future<void> _forgetDevice() async {
    if (!isClosed && state.registered) emit(state.copyWith(registered: false));
    try {
      final deviceId = await _repository.existingDeviceId();
      if (deviceId.isEmpty) return;
      await _repository.unregisterDevice(
        idempotencyKey: _uuid.v4(),
        deviceId: deviceId,
      );
    } catch (_) {
      // Best effort: the server prunes a token FCM stops accepting.
    }
  }

  /// When [_register] last ran; [resume] retries a failed registration at
  /// most every [_registerRetry], so a resume loop never becomes an RPC loop.
  DateTime? _lastRegister;
  static const _registerRetry = Duration(minutes: 10);

  bool _registerDue() {
    final last = _lastRegister;
    return last == null || DateTime.now().difference(last) >= _registerRetry;
  }

  // Newer token refreshes supersede pending reads and older RPC answers.
  int _registration = 0;

  Future<void> _register([String? knownToken]) async {
    _lastRegister = DateTime.now();
    final session = _session;
    final attempt = ++_registration;
    bool stale() =>
        isClosed ||
        session != _session ||
        _unregistered ||
        attempt != _registration ||
        !_accessAllowed;
    if (stale()) return;
    try {
      final token =
          knownToken ??
          await _enqueue<String?>(() async {
            if (stale()) return null;
            return _messaging.token();
          });
      if (stale() || token == null || token.isEmpty) return;
      final deviceId = await _repository.deviceId(
        () => _uuid.v4().replaceAll('-', ''),
      );
      // Sign-out may have happened while the id was read: never register a
      // device after its unregister.
      if (stale()) return;
      await _enqueue(() async {
        if (stale()) return;
        await _repository.registerDevice(
          idempotencyKey: _uuid.v4(),
          deviceId: deviceId,
          fcmToken: token,
          platform: _messaging.platform,
        );
      });
      // Answered: the server pushes this device (threads may poll at
      // the slower hot interval). Not after a sign-out that raced the call.
      if (!stale() && !state.registered) {
        emit(state.copyWith(registered: true));
      }
    } on UnknownApiException catch (error, stack) {
      onUnexpectedError?.call(error, stack);
    } on AppException {
      // Quota, rate limit, degraded mode, flag off: push is optional.
    } catch (error, stack) {
      onUnexpectedError?.call(error, stack);
    }
  }

  /// Removes this device server-side, then invalidates the FCM token. Call
  /// before the ID token is dropped (sign-out). Never throws; callers bound
  /// it with a timeout. Registrations are blocked from the first line, so a
  /// token refresh or a slow start cannot re-register the device afterwards.
  Future<void> unregister() {
    _unregistered = true;
    final session = ++_session;
    if (!isClosed && state.registered) emit(state.copyWith(registered: false));
    return _enqueue(() async {
      if (!_messaging.supported) return;
      try {
        if (session == _session && _repository.enabled) {
          final deviceId = await _repository.existingDeviceId();
          if (session == _session && deviceId.isNotEmpty) {
            await _repository.unregisterDevice(
              idempotencyKey: _uuid.v4(),
              deviceId: deviceId,
            );
          }
        }
      } catch (_) {
        // The server also prunes invalid tokens.
      }
      await _deleteToken();
    });
  }

  Future<void> _deleteToken() async {
    try {
      await _messaging.deleteToken();
    } catch (_) {
      // Best effort. A later registration can move the token to its owner.
    }
  }

  /// Retire listeners and state synchronously. A later start waits for
  /// cancellation and deletion, without blocking the account reset itself.
  Future<void> stop({bool invalidateToken = true}) {
    _started = false;
    _unregistered = true;
    _session++;
    _recoveryOwner = null;
    if (!isClosed) emit(PushState(supported: _messaging.supported));
    return _retireListeners(invalidateToken: invalidateToken);
  }

  Future<void> _retireListeners({required bool invalidateToken}) {
    final subs = List.of(_subs);
    _subs.clear();
    return _enqueue(() async {
      for (final sub in subs) {
        try {
          await sub.cancel();
        } catch (error, stack) {
          onUnexpectedError?.call(error, stack);
        }
      }
      if (invalidateToken && _messaging.supported) await _deleteToken();
    });
  }

  @override
  Future<void> close() async {
    _session++;
    for (final sub in _subs) {
      await sub.cancel();
    }
    _subs.clear();
    return super.close();
  }
}
