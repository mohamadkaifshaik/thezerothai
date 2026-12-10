import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/router/main_shell.dart';
import '../../../core/widgets/shell/shell_geometry.dart';
import '../../../gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import '../../../core/widgets/layout/tablet_layout.dart';
import '../../auth/presentation/widgets/auth_gate.dart';
import 'bloc/conversations_session.dart';

/// Whether the root thread routes (`/messages/:id`, `/messages/new/draft`,
/// the group pages) draw the Messages split page now (tablet plan section
/// 5.3, roadmap P1-4): from 840dp (band B and desktop), with the app's
/// hoisted [ConversationsSession], the thread sits beside the rail and the
/// conversation list. On a desktop window that fits it
/// ([ShellGeometry.desktopFourColumnsMin]) the peer's side column
/// (`ThreadSideBoxes`) stays beside the thread too. Phones and band A keep
/// today's full-screen thread.
///
/// [listen] subscribes [context] to the flags (a build); off, it reads them
/// once (a route's transition and duration).
bool messagesSplitPageAt(BuildContext context, {bool listen = true}) {
  final width = MediaQuery.sizeOf(context).width;
  final band = ShellBand.of(width);
  if (band != ShellBand.expanded && band != ShellBand.desktop) return false;
  try {
    return context.read<ConversationsSession?>() != null;
  } on ProviderNotFoundException {
    // No session in scope (a widget test without messaging): no split.
    return false;
  }
}

/// Whether a thread's info button opens the chat info side sheet
/// (`ThreadInfoSheet`: the peer's card, then the actions) instead of the
/// menu: on the tablet layout (600-1199dp), and in the desktop split page
/// when the window is too narrow for the peer's side column beside the list.
bool threadInfoAsSheetAt(BuildContext context) {
  if (tabletLayoutAt(context)) return true;
  return messagesSplitPageAt(context) &&
      MediaQuery.sizeOf(context).width < ShellGeometry.desktopFourColumnsMin;
}

/// The page of the root thread routes, the same type at every width so that
/// a resize across 840dp updates the route instead of replacing it
/// (`Page.canUpdate` compares the type and the key; tablet plan section
/// 5.3, step 4).
///
/// Its route is the `MaterialPage` route (`MaterialRouteTransitionMixin`),
/// so below 840dp and on desktop the transition, its duration, the page
/// underneath's parallax and the iOS back swipe are exactly today's. On the
/// split page (840-1199dp, [messagesSplitPageAt]) the width decision inside
/// the route turns the transition off: no slide and no delay, so pushing a
/// thread from the shell inbox, or switching conversations inside the split
/// page, only changes the detail.
class ThreadPage<T> extends Page<T> {
  const ThreadPage({
    required this.child,
    super.key,
    super.name,
    super.arguments,
    super.restorationId,
  });

  final Widget child;

  @override
  Route<T> createRoute(BuildContext context) => _ThreadPageRoute<T>(this);
}

class _ThreadPageRoute<T> extends PageRoute<T>
    with MaterialRouteTransitionMixin<T> {
  _ThreadPageRoute(ThreadPage<T> page) : super(settings: page);

  ThreadPage<T> get _page => settings as ThreadPage<T>;

  bool get _split {
    final context = navigator?.context;
    return context != null && messagesSplitPageAt(context, listen: false);
  }

  @override
  Widget buildContent(BuildContext context) => _page.child;

  @override
  bool get maintainState => true;

  @override
  bool get fullscreenDialog => false;

  // Read when the route is pushed and when it is popped
  // (`MaterialRouteTransitionMixin.didPush` / `didPop`).
  @override
  Duration get transitionDuration =>
      _split ? Duration.zero : super.transitionDuration;

  @override
  Duration get reverseTransitionDuration =>
      _split ? Duration.zero : super.reverseTransitionDuration;

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (messagesSplitPageAt(context, listen: false)) return child;
    return super.buildTransitions(
      context,
      animation,
      secondaryAnimation,
      child,
    );
  }

  @override
  String get debugLabel => '${super.debugLabel}(${_page.name})';
}

/// The child of the root thread routes (tablet plan section 5.2, "Thread
/// across 839↔840"): today's thread below 840dp, the Messages split page at
/// 840-1199dp (`MainShell` with the conversation list beside the thread) and
/// the thread inside the desktop shell from 1200dp.
///
/// It owns one `GlobalKey` and puts it on the [thread] in both branches, so a
/// resize across 840dp re-parents the thread (its cubits, scroll position,
/// composer text) instead of rebuilding it. [location] is the route's path
/// (the rail selects Messages, the list selects the conversation); [folder]
/// is the list beside it: Requests when the thread was opened from the
/// Requests folder, else the inbox. The `AuthGate` stays the route's
/// outermost widget, as before.
class ThreadRoutePage extends StatefulWidget {
  const ThreadRoutePage({
    super.key,
    required this.location,
    required this.folder,
    required this.thread,
  });

  final String location;
  final Folder folder;
  final Widget thread;

  @override
  State<ThreadRoutePage> createState() => _ThreadRoutePageState();
}

class _ThreadRoutePageState extends State<ThreadRoutePage> {
  final GlobalKey _threadKey = GlobalKey(debugLabel: 'thread-route-page');

  @override
  Widget build(BuildContext context) {
    final thread = KeyedSubtree(key: _threadKey, child: widget.thread);
    return AuthGate(
      child: messagesSplitPageAt(context)
          ? MainShell(
              location: widget.location,
              splitFolder: widget.folder,
              child: thread,
            )
          : thread,
    );
  }
}
