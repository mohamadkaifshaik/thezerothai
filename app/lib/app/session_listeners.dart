part of 'app_widget.dart';

/// A root owns one generation of stream and notifier callbacks. Revoke
/// them synchronously before cancellation or router disposal can re-enter.
class _SessionListeners {
  final _detach = <VoidCallback>[];
  Object? _generation = Object();
  bool get active => _generation != null;

  void own(VoidCallback detach) => _detach.add(detach);

  void listen<T>(Stream<T>? source, void Function(T) callback) {
    if (source == null) return;
    final generation = _generation;
    final subscription = source.listen((event) {
      if (active && generation == _generation) callback(event);
    });
    own(() => unawaited(subscription.cancel()));
  }

  void watch(Listenable? source, VoidCallback callback) {
    if (source == null) return;
    final generation = _generation;
    void guarded() {
      if (active && generation == _generation) callback();
    }

    source.addListener(guarded);
    own(() => source.removeListener(guarded));
  }

  void dispose() {
    _generation = null;
    for (final detach in _detach.reversed) {
      detach();
    }
    _detach.clear();
  }
}

extension _RootBindings on _AppWidgetState {
  void _attachSessionListeners() {
    _listeners.listen(widget.authBloc.stream, (state) {
      // One path for a sign-out and a direct A to B switch (the auth stream
      // goes A to B with no unauthenticated state in between).
      final previousUid = _accountUid;
      _accountUid = state.user?.uid;
      if (previousUid != _accountUid) _accountGeneration++;
      // Only a real change ends the session. Every other signed-out emit (a
      // failure shown, then dismissed, on the sign-in/up screen) must not
      // run the reset: it clears the snackbars and hid the error itself.
      if (previousUid != null && _accountUid != previousUid) {
        _endAccountSession();
      }
      final uid = _accountUid;
      if (uid != null && state.failure == AuthBloc.signOutFailure) {
        final generation = _accountGeneration;
        _messengerKey.currentState?.showSnackBar(
          SnackBar(
            content: Text(AuthBloc.signOutFailure.message),
            action: SnackBarAction(
              label: 'Retry',
              onPressed: () {
                if (_listeners.active &&
                    mounted &&
                    generation == _accountGeneration &&
                    !widget.authBloc.state.isSigningOut) {
                  widget.authBloc.add(AuthSignOutRequested(uid: uid));
                }
              },
            ),
          ),
        );
      }
      _loadAccountCache();
    });
    _listeners.watch(widget.cacheAccess, _cacheAccessChanged);
    _loadAccountCache();
    if (widget.onUsableRoute != null) {
      WidgetsBinding.instance.addPostFrameCallback(_checkFirstRoute);
    }
    _screenViews = ScreenViewTracker(_appRouter.router, widget.usage);
    _listeners.own(
      widget.pushCubit.bindRouting(
        open: (location) {
          if (!widget.authBloc.state.isSigningOut) {
            _appRouter.router.push(location);
          }
        },
        foreground: _onForegroundPush,
        social: _onSocialPush,
        message: _onMessagePush,
      ),
    );
    widget.pushCubit.onBadgeSync = widget.unreadBadgeCubit.clear;
    widget.pushCubit.onNotificationActions = notificationActionRunner(
      encrypted: widget.encryptedMessaging,
      messaging: widget.messagingRepository,
    ).run;
    _listeners.own(() {
      widget.pushCubit.onBadgeSync = null;
      widget.pushCubit.onNotificationActions = null;
    });
    // A badge cleared here (the list was seen) clears this device's posted
    // activity notifications too (audit P1-6).
    _listeners.listen(widget.unreadBadgeCubit.stream, (count) {
      if (count == 0) unawaited(widget.pushCubit.clearActivityNotifications());
    });
    // Cold start from a notification: open it now, not after GetMe (P1-4).
    unawaited(widget.pushCubit.openLaunch());
    // Every fresh GetMe (a new flag-set instance) seeds the badge, and
    // starts push once the notifications flag is on. Never a GetMe of its
    // own: the badge costs 0 extra reads.
    _listeners.listen(widget.onboardingBloc.stream, _onOnboarding);
    // Before the first setAccount (in _onOnboarding below), so the first
    // answer is seen. The subscription session is the signed-in account's.
    final tickRefresh = switch (_subscription) {
      final subscription? => SubscriptionProfileRefresh(
        states: subscription.stream,
        refresh: (uid) {
          if (_listeners.active && uid == _accountUid) {
            widget.onboardingBloc.add(const OnboardingRefreshRequested());
          }
        },
      ),
      null => null,
    };
    if (tickRefresh != null) {
      _listeners.own(() => unawaited(tickRefresh.dispose()));
    }
    _listeners.listen(
      widget.publicIdTransition?.wiped,
      (_) => _onPublicIdsFlipped(),
    );
    widget.notificationsRepository.addSessionResetListener(_hiddenActors.clear);
    _listeners.listen(relationshipChangesOf(widget.graphRepository), (change) {
      final relationship = change.relationship;
      if (relationship.blocking) {
        _rankings?.hideUser(change.userId);
      } else {
        _rankings?.showUser(change.userId);
      }
      _conversations.peerRelationshipChanged(
        change.userId,
        blocking: relationship.blocking,
        muting: relationship.muting,
      );
      // The server hides a notification whose shown actor is blocked or
      // muted; rows already loaded go at once.
      if (relationship.blocking || relationship.muting) {
        _hiddenActors.hide(change.userId);
      } else {
        _hiddenActors.show(change.userId);
      }
      if (relationship.muting || relationship.blocking) {
        // The open Home hides them in memory; their stored rows must go
        // too, or a restart shows them again until the next refresh.
        try {
          unawaited(widget.timelineRepository.forgetAuthor(change.userId));
        } on UnimplementedError {
          // A test fake without a timeline.
        }
      }
      if (change.followDelta != 0) {
        widget.onboardingBloc.add(
          OnboardingFollowingCountAdjusted(change.followDelta),
        );
        // Home is built from who you follow. Its stored since_token would
        // only bring posts newer than the last refresh, never the older
        // posts of someone just followed, so the feed starts again from
        // page one (as a List does when its members change). The open
        // Home asks again itself (TimelineCubit), a later one on load.
        try {
          unawaited(widget.timelineRepository.forgetFeed(const FeedKey.home()));
        } on UnimplementedError {
          // A test fake without a timeline.
        }
      }
    });
    try {
      _listeners.listen(
        widget.postsRepository.repliedPostIds,
        (parentPostId) => _engagement.adjustReplyCount(parentPostId, 1),
      );
    } on UnimplementedError {
      // Optional stream absent in a test repository.
    }
    try {
      _listeners.listen(
        widget.postsRepository.deletedReplyParentIds,
        (parentPostId) => _engagement.adjustReplyCount(parentPostId, -1),
      );
    } on UnimplementedError {
      // Optional stream absent in a test repository.
    }
    _onOnboarding(widget.onboardingBloc.state);
    // Plan 5b Task 14: only with a device (a tree without the wiring has
    // nothing to refresh and subscribes to nothing).
    if (widget.encryptionDevice case final device?) {
      _lastEnabledFeatures = {...widget.onboardingBloc.state.enabledFeatures};
      _listeners.listen(widget.onboardingBloc.stream, _onE2eeFlagStream);
      _listeners.watch(device.vaultStatus, _onVaultStatus);
      _listeners.watch(widget.e2eeFlagApplied, _encryptionAccessMayHaveChanged);
    }
    // The probe answering, or messaging turning out to be globally off.
    _listeners.watch(widget.messagingRepository.gate, _onMessagingAccess);
  }
}
