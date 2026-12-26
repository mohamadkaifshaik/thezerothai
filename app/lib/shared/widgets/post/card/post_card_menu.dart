part of 'post_card.dart';

enum _MenuAction {
  delete,
  block,
  mute,
  report,
  log,
  pin,
  communityPin,
  hide,
  addContext,
  rateContext,
}

/// Closes [cubit] now, or once its in-flight Block/Mute settles, so the
/// awaiting `_run` still sees the real outcome (never an optimistic state).
void _closeWhenSettled(RelationshipCubit cubit) {
  if (cubit.isClosed) return;
  if (cubit.state.isUpdating) {
    cubit.stream
        .firstWhere((s) => !s.isUpdating)
        .then((_) => cubit.close(), onError: (_) => cubit.close());
  } else {
    cubit.close();
  }
}

/// Whether a post of this [kind] can be pinned: the server accepts the
/// caller's own POST, QUOTE or REPLY, never a REPOST.
bool _isPinnable(PostKind kind) =>
    kind == PostKind.POST_KIND_POST ||
    kind == PostKind.POST_KIND_QUOTE ||
    kind == PostKind.POST_KIND_REPLY;

/// Who Report / Block / Mute act on (see [PostCard._menuTarget]).
class _MenuTarget {
  const _MenuTarget({
    required this.userId,
    required this.handle,
    required this.postId,
    required this.isOwn,
    required this.reportLabel,
    required this.subject,
    required this.labelled,
  });

  final String userId;
  final String handle;
  final String postId;

  /// The viewer is this target's author (no Report / Block / Mute).
  final bool isOwn;
  final String reportLabel;
  final String subject;

  /// The author gave it a label, so it has a log.
  final bool labelled;
}

/// What the card's long press needs from the [_PostMenu] inside it: its
/// controller, the anchor's key (to place the menu at the press) and whether
/// the menu has any row to offer (it renders nothing otherwise).
class _PostMenuHandle extends ChangeNotifier {
  final MenuController controller = MenuController();
  final GlobalKey anchorKey = GlobalKey();
  bool _available = false;
  bool _disposed = false;

  bool get available => _available;

  /// A no-op once disposed: the menu reports from a post-frame callback, and
  /// a card scrolled out of a lazy list can dispose the handle before it runs.
  void setAvailable(bool value) {
    if (_disposed || _available == value) return;
    _available = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class _PostMenuScope extends InheritedWidget {
  const _PostMenuScope({required this.handle, required super.child});

  final _PostMenuHandle handle;

  static _PostMenuHandle? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_PostMenuScope>()?.handle;

  @override
  bool updateShouldNotify(_PostMenuScope oldWidget) =>
      handle != oldWidget.handle;
}

/// Long press on the card opens the same overflow menu as the "..." button,
/// anchored at the press, with a medium haptic tap on mobile. It also exposes
/// the menu as a "More options" custom action for screen readers.
class _PostLongPressMenu extends StatefulWidget {
  const _PostLongPressMenu({required this.child});

  final Widget child;

  @override
  State<_PostLongPressMenu> createState() => _PostLongPressMenuState();
}

class _PostLongPressMenuState extends State<_PostLongPressMenu> {
  final _PostMenuHandle _handle = _PostMenuHandle();

  @override
  void dispose() {
    _handle.dispose();
    super.dispose();
  }

  void _openAtButton() {
    if (_handle.available) _handle.controller.open();
  }

  void _onLongPress(LongPressStartDetails details) {
    if (!_handle.available) return;
    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS)) {
      unawaited(HapticFeedback.mediumImpact().catchError((_) {}));
    }
    final anchor = _handle.anchorKey.currentContext?.findRenderObject();
    if (anchor is RenderBox && anchor.attached) {
      _handle.controller.open(
        position: anchor.globalToLocal(details.globalPosition),
      );
    } else {
      _handle.controller.open();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _handle,
      builder: (context, child) => Semantics(
        customSemanticsActions: _handle.available
            ? {
                const CustomSemanticsAction(label: 'More options'):
                    _openAtButton,
              }
            : null,
        child: child,
      ),
      // A RawGestureDetector with no semantics delegate: GestureDetector
      // adds a long-press semantics node that merges the card's
      // descendant labels into one.
      child: RawGestureDetector(
        excludeFromSemantics: true,
        gestures: <Type, GestureRecognizerFactory>{
          LongPressGestureRecognizer:
              GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
                LongPressGestureRecognizer.new,
                (instance) => instance.onLongPressStart = _onLongPress,
              ),
        },
        child: _PostMenuScope(handle: _handle, child: widget.child),
      ),
    );
  }
}

/// The overflow menu. For another author it holds ONE [RelationshipCubit]
/// for the card's lifetime (created on first open), so a retry after a
/// failed Block/Mute reuses the same idempotency key (the idempotency rule).
class _PostMenu extends StatefulWidget {
  const _PostMenu({
    required this.post,
    required this.isOwn,
    required this.target,
    required this.graphActionsEnabled,
    required this.reportsEnabled,
    required this.onDelete,
    required this.onRelationshipChanged,
    this.pinControl,
    this.moderationControl,
    this.onAddContext,
    this.onRateContext,
    this.compact = false,
    this.longPressOnly = false,
    this.showFollow = false,
  });

  final bool compact;
  final bool longPressOnly;
  final bool showFollow;

  /// The row's own post: Delete acts on it (a repost's id for a repost).
  final pb.Post post;

  /// The viewer authored [post] (gates Delete).
  final bool isOwn;
  final _MenuTarget target;
  final bool graphActionsEnabled;
  final bool reportsEnabled;
  final Future<void> Function(String postId)? onDelete;
  final ValueChanged<graph.Relationship>? onRelationshipChanged;

  /// Pin / Unpin rows for [post], or null for none.
  final PostPinControl? pinControl;

  /// "Remove from Community" for a moderator, or null for none.
  final PostModerationControl? moderationControl;

  /// "Add Missing Context" (Full Story), or null for none.
  final VoidCallback? onAddContext;

  /// "Rate Full Story context", or null for none.
  final VoidCallback? onRateContext;

  @override
  State<_PostMenu> createState() => _PostMenuState();
}

class _PostMenuState extends State<_PostMenu> {
  RelationshipCubit? _cubit;
  Future<graph.Relationship>? _following;
  String? _followingId;
  final MenuController _menu = MenuController();

  RelationshipCubit _cubitFor(BuildContext context) {
    final existing = _cubit;
    if (existing != null && existing.userId == widget.target.userId) {
      return existing;
    }
    if (existing != null) _closeWhenSettled(existing);
    final repository = context.read<GraphRepository>();
    final userId = widget.target.userId;
    return _cubit = RelationshipCubit(
      graphRepository: repository,
      userId: userId,
      initial: repository.cached(userId) ?? graph.Relationship(userId: userId),
    );
  }

  @override
  void dispose() {
    // A Block/Mute still in flight keeps its cubit until it settles, so
    // `_run` can still report the result (the server applied it).
    final cubit = _cubit;
    if (cubit != null) _closeWhenSettled(cubit);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final target = widget.target;
    final handle = target.handle;
    final scope = _PostMenuScope.maybeOf(context);
    final canDelete = widget.isOwn && widget.onDelete != null;
    // Nothing to follow, block or mute on an account that is gone.
    final canGraph =
        !target.isOwn &&
        widget.graphActionsEnabled &&
        target.userId.isNotEmpty &&
        !isUnavailableUserId(target.userId);
    final canReport =
        !target.isOwn &&
        widget.reportsEnabled &&
        target.userId.isNotEmpty &&
        target.postId.isNotEmpty;
    final showLog =
        target.labelled &&
        target.postId.isNotEmpty &&
        isFeatureEnabled(context, kFeatureContentChallenges);
    final pin = widget.pinControl;
    // Unpin is a clear, so it is on offer on the pinned post whatever the
    // flag; Pin is a set and follows [PostPinControl.canPin].
    final showPin =
        pin != null &&
        widget.isOwn &&
        _isPinnable(widget.post.kind) &&
        pin.offersRowFor(widget.post.postId);
    final mod = widget.moderationControl;
    final showHide = mod != null && mod.offersRowFor(widget.post);
    final showCommunityPin = mod != null && mod.offersPinRowFor(widget.post);
    final addContext = widget.onAddContext;
    final rateContext = widget.onRateContext;
    final hasRows =
        canDelete ||
        canGraph ||
        canReport ||
        showLog ||
        showPin ||
        showHide ||
        showCommunityPin ||
        addContext != null ||
        rateContext != null;
    if (scope != null) {
      // Not while building: the card's wrapper listens to this flag.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) scope.setAvailable(hasRows);
      });
    }
    if (!hasRows) return const SizedBox.shrink();

    // A MenuAnchor, not a PopupMenuButton: the popup is a modal route whose
    // barrier swallows drags, so an open menu froze the feed under it. This
    // one is an overlay entry with no barrier: a drag on the feed scrolls it,
    // and the anchor closes the menu on that scroll (and on an outside tap).
    final anchor = MenuAnchor(
      controller: scope?.controller ?? _menu,
      crossAxisUnconstrained: false,
      // Never wider than the screen: long labels wrap (large text) instead of
      // running off its edge, as the popup's own width cap did.
      style: MenuStyle(
        maximumSize: WidgetStatePropertyAll(
          Size(
            MediaQuery.sizeOf(context).width - AppSpacing.md * 2,
            double.infinity,
          ),
        ),
      ),
      menuChildren: [
        if (canDelete)
          _item(
            context,
            _MenuAction.delete,
            DzIcons.trash,
            'Delete',
            destructive: true,
          ),
        if (showPin)
          _item(
            context,
            _MenuAction.pin,
            DzIcons.pin,
            pin.isPinned(widget.post.postId)
                ? 'Unpin from profile'
                : 'Pin to your profile',
          ),
        if (showCommunityPin)
          _item(
            context,
            _MenuAction.communityPin,
            DzIcons.pin,
            mod.isPinned(widget.post.postId)
                ? 'Unpin from community'
                : 'Pin to community',
          ),
        if (showHide)
          _item(
            context,
            _MenuAction.hide,
            DzIcons.eyeOff,
            'Remove from community',
            destructive: true,
          ),
        if (rateContext != null)
          _item(
            context,
            _MenuAction.rateContext,
            DzIcons.check,
            'Rate Full Story context',
          ),
        if (addContext != null)
          _item(
            context,
            _MenuAction.addContext,
            DzIcons.reply,
            'Add Missing Context',
          ),
        if (showLog)
          _item(context, _MenuAction.log, DzIcons.clock, kPostLogTitle),
        if (canReport)
          _item(context, _MenuAction.report, DzIcons.flag, target.reportLabel),
        // Built when the menu opens (the overlay builds lazily), so the
        // relationship cubit is still only created on first open.
        if (canGraph)
          Builder(
            builder: (menuContext) {
              final relationship = _cubitFor(context).state.relationship;
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _item(
                    context,
                    _MenuAction.block,
                    relationship.blocking ? DzIcons.unlock : DzIcons.ban,
                    relationship.blocking
                        ? 'Unblock @$handle'
                        : 'Block @$handle',
                  ),
                  _item(
                    context,
                    _MenuAction.mute,
                    relationship.muting ? DzIcons.sound : DzIcons.mute,
                    relationship.muting ? 'Unmute @$handle' : 'Mute @$handle',
                  ),
                ],
              );
            },
          ),
      ],
      builder: (context, controller, _) {
        if (widget.longPressOnly) return const SizedBox.shrink();
        final button = IconButton(
          tooltip: 'More options',
          icon: DzIcon(
            DzIcons.more,
            size: widget.compact ? 18 : AppIconSize.lg,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          style: widget.compact
              ? IconButton.styleFrom(
                  fixedSize: const Size.square(40),
                  minimumSize: const Size.square(40),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                )
              : null,
          padding: EdgeInsets.all(
            widget.compact ? 0 : AppSpacing.md - AppSpacing.xs,
          ),
          onPressed: () =>
              controller.isOpen ? controller.close() : controller.open(),
        );
        return widget.compact ? AppTapArea(child: button) : button;
      },
    );
    // Keyed so the card's long press can place the menu at the press.
    final menu = scope == null
        ? anchor
        : KeyedSubtree(key: scope.anchorKey, child: anchor);
    if (!widget.showFollow || !canGraph) return menu;
    final repository = context.read<GraphRepository?>();
    if (repository == null) return menu;
    if (_followingId != target.userId) {
      _followingId = target.userId;
      _following = repository.relationshipFor(target.userId);
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        FutureBuilder<graph.Relationship>(
          key: ValueKey(target.userId),
          future: _following,
          initialData: repository.cached(target.userId),
          builder: (context, snapshot) {
            if (!snapshot.hasData) return const SizedBox.shrink();
            return BlocProvider.value(
              value: _cubitFor(context),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.sizeOf(context).width * .46,
                ),
                child: const Padding(
                  padding: EdgeInsetsDirectional.only(end: 12),
                  child: FollowButton(),
                ),
              ),
            );
          },
        ),
        menu,
      ],
    );
  }

  MenuItemButton _item(
    BuildContext context,
    _MenuAction action,
    DzIconData icon,
    String label, {
    bool destructive = false,
  }) => MenuItemButton(
    onPressed: () => unawaited(_onSelected(context, action)),
    child: AppMenuItemRow(icon: icon, label: label, destructive: destructive),
  );

  Future<void> _onSelected(BuildContext context, _MenuAction action) async {
    switch (action) {
      case _MenuAction.delete:
        await _delete(context);
      case _MenuAction.block:
        await _blockFlow(context);
      case _MenuAction.report:
        await _report(context);
      case _MenuAction.log:
        await showPostLogSheet(context, postId: widget.target.postId);
      case _MenuAction.pin:
        await _pin(context);
      case _MenuAction.communityPin:
        await _communityPin(context);
      case _MenuAction.hide:
        await _hide(context);
      case _MenuAction.addContext:
        widget.onAddContext?.call();
      case _MenuAction.rateContext:
        widget.onRateContext?.call();
      case _MenuAction.mute:
        final cubit = _cubitFor(context);
        if (cubit.state.relationship.muting) {
          await _run(context, cubit.unmute, 'Unmuted');
        } else {
          await _run(context, cubit.mute, 'Muted');
        }
    }
  }

  Future<void> _blockFlow(BuildContext context) async {
    final cubit = _cubitFor(context);
    if (cubit.state.relationship.blocking) {
      await _run(context, cubit.unblock, 'Unblocked');
    } else {
      final confirmed = await showBlockConfirmationDialog(context);
      if (confirmed && context.mounted) {
        await _run(context, cubit.block, 'Blocked');
      }
    }
  }

  /// Report sheet; after a successful report it can hand over to the same
  /// block flow as the menu's Block item (confirmation included).
  Future<void> _report(BuildContext context) async {
    final target = widget.target;
    final handle = target.handle;
    final canBlock =
        widget.graphActionsEnabled &&
        !_cubitFor(context).state.relationship.blocking;
    final outcome = await showReportSheet(
      context,
      targetType: ReportTargetType.REPORT_TARGET_TYPE_POST,
      targetId: target.postId,
      subject: target.subject,
      blockLabel: canBlock ? 'Block @$handle' : null,
    );
    if (outcome == ReportOutcome.blockRequested && context.mounted) {
      await _blockFlow(context);
    }
  }

  Future<void> _run(
    BuildContext context,
    Future<void> Function() action,
    String done,
  ) async {
    final cubit = _cubit!;
    final messenger = ScaffoldMessenger.of(context);
    // Captured now: the card may be disposed while the request is in flight.
    final onChanged = widget.onRelationshipChanged;
    final handle = widget.target.handle;
    await action();
    final error = cubit.state.error;
    // The snackbar only makes sense while the card is still on screen; the
    // callback fires either way because the server applied the change.
    void say(String text) {
      if (!mounted) return;
      messenger.showAppSnack(text);
    }

    if (error != null) {
      say(relationshipErrorMessage(error));
      return;
    }
    say('$done @$handle.');
    onChanged?.call(cubit.state.relationship);
  }

  /// Pin / Unpin the row's own post through [PostPinControl]. Replacing an
  /// existing pin asks first. A failure is a typed snackbar (Retry reuses the
  /// control's idempotency key, so it is the same intent). The snackbars go
  /// through the messenger captured now: pinning moves the card out of the
  /// feed, so this widget may be gone when the answer arrives.
  Future<void> _pin(BuildContext context) async {
    final control = widget.pinControl!;
    final messenger = ScaffoldMessenger.of(context);
    final postId = widget.post.postId;
    if (control.isPinned(postId)) {
      await _runPin(messenger, control.onUnpin, 'Unpinned from your profile.');
      return;
    }
    if (control.pinnedPostId.isNotEmpty) {
      final replace = await showAppAlertConfirm(
        context,
        title: 'Replace your pinned post?',
        message: 'This post will be pinned instead of the one pinned now.',
        confirmLabel: 'Replace',
      );
      if (!replace) return;
    }
    await _runPin(
      messenger,
      () => control.onPin(postId),
      'Pinned to your profile.',
    );
  }

  Future<void> _runPin(
    ScaffoldMessengerState messenger,
    Future<void> Function() action,
    String done,
  ) async {
    void say(String text, {VoidCallback? retry}) {
      messenger.showAppSnack(
        text,
        action: retry == null
            ? null
            : SnackBarAction(label: 'Retry', onPressed: retry),
      );
    }

    try {
      await action();
      say(done);
    } on AppException catch (error) {
      say(
        pinErrorMessage(error),
        retry: pinErrorCanRetry(error)
            ? () => unawaited(_runPin(messenger, action, done))
            : null,
      );
    } catch (_) {
      say(
        "Couldn't update your pinned post. Please try again.",
        retry: () => unawaited(_runPin(messenger, action, done)),
      );
    }
  }

  /// "Remove from Community": asks first, then the control hides the
  /// post at once and rolls it back on a failure. The snackbars go through the
  /// messenger captured now: the hide removes this card from the feed.
  Future<void> _hide(BuildContext context) async {
    final control = widget.moderationControl!;
    final messenger = ScaffoldMessenger.of(context);
    final postId = widget.post.postId;
    final reason = await askModerationReason(
      context,
      title:
          'Remove this ${control.repliesOnly ? 'reply' : 'post'} from '
          '${control.communityName}?',
      message: control.repliesOnly
          ? "It leaves this community's conversation for everyone but "
                'its author. The reply stays on their profile. You can '
                'restore it from the moderation log.'
          : 'It leaves the community feed for everyone. The post stays '
                "on its author's profile. You can restore it from the "
                'moderation log.',
      confirmLabel: 'Remove',
      rules: control.rules,
    );
    if (reason == null) return;
    await _runHide(messenger, control, postId, reason);
  }

  Future<void> _runHide(
    ScaffoldMessengerState messenger,
    PostModerationControl control,
    String postId,
    String reason,
  ) async {
    void say(String text, {String? action, VoidCallback? onAction}) {
      messenger.showAppSnack(
        text,
        action: action == null
            ? null
            : SnackBarAction(label: action, onPressed: onAction!),
      );
    }

    try {
      await control.onHide(postId, reason);
      say(
        'Removed from ${control.communityName}.',
        action: 'Undo',
        onAction: () => unawaited(_runRestore(messenger, control, postId)),
      );
    } on AppException catch (error) {
      say(
        _errorText(control, error),
        action: 'Retry',
        onAction: () => unawaited(_runHide(messenger, control, postId, reason)),
      );
    } catch (_) {
      say(
        "Couldn't remove the post. Please try again.",
        action: 'Retry',
        onAction: () => unawaited(_runHide(messenger, control, postId, reason)),
      );
    }
  }

  /// The failure text of a hide or restore. A reply's NOT_FOUND is the post (or
  /// the platform removed it), not the community; `not_owner` explains F16.
  /// "Pin to community" / "Unpin from community" through the moderation
  /// control. The control moves the post between the pinned section and the
  /// feed, so the snackbars go through the messenger captured now.
  Future<void> _communityPin(BuildContext context) async {
    final control = widget.moderationControl!;
    final messenger = ScaffoldMessenger.of(context);
    final postId = widget.post.postId;
    final pin = !control.isPinned(postId);
    Future<void> run() async {
      void say(String text, {VoidCallback? retry}) {
        messenger.showAppSnack(
          text,
          action: retry == null
              ? null
              : SnackBarAction(label: 'Retry', onPressed: retry),
        );
      }

      try {
        await control.onSetPin!(postId, pin);
        say(
          pin ? 'Pinned to the top of ${control.communityName}.' : 'Unpinned.',
        );
      } on AppException catch (error) {
        say(
          error is NotFoundException
              ? "This post can't be pinned any more."
              : communitiesErrorMessage(error),
          retry: error is LimitReachedException || error is NotFoundException
              ? null
              : () => unawaited(run()),
        );
      } catch (_) {
        say(
          "Couldn't update the pinned posts. Please try again.",
          retry: () => unawaited(run()),
        );
      }
    }

    await run();
  }

  String _errorText(PostModerationControl control, AppException error) {
    if (control.repliesOnly) {
      if (error is NotFoundException) {
        return "This reply isn't available any more.";
      }
      if (error is CommunityForbiddenException &&
          error.reason == CommunityForbiddenReason.notOwner) {
        return "Only the community owner can remove a reply by the owner or "
            'another moderator.';
      }
    }
    return communitiesErrorMessage(error);
  }

  Future<void> _runRestore(
    ScaffoldMessengerState messenger,
    PostModerationControl control,
    String postId,
  ) async {
    String text = 'Restored to ${control.communityName}.';
    try {
      await control.onRestore(postId);
    } on AppException catch (error) {
      text = _errorText(control, error);
    } catch (_) {
      text = "Couldn't restore the post. Try the moderation log.";
    }
    messenger.showAppSnack(text);
  }

  Future<void> _delete(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showAppAlertConfirm(
      context,
      title: 'Delete this post?',
      message: "This can't be undone.",
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!confirmed) return;
    try {
      await widget.onDelete!(widget.post.postId);
    } catch (_) {
      messenger.showAppSnack("Couldn't delete the post. Please try again.");
    }
  }
}
