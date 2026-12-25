import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../../features/messages/domain/messages_list_detail.dart';
import '../../features/messages/presentation/thread_route_page.dart';

/// Whether the page right under the root page with [pageKey] draws the
/// tablet rail: a shell page (`ShellRouteMatch`), or the Messages split page
/// (a root thread route at 840-1199 dp, which draws `MainShell` itself). A
/// full-screen root page (Drafts, the photo viewer, a thread below 840 dp)
/// has no rail, and nor has a page with nothing under it (a cold start).
bool pageBelowDrawsRail(BuildContext context, LocalKey pageKey) {
  final router = GoRouter.maybeOf(context);
  if (router == null) return false;
  final matches = router.routerDelegate.currentConfiguration.matches;
  final index = matches.indexWhere((m) => m.pageKey == pageKey);
  if (index <= 0) return false;
  final below = matches[index - 1];
  return below is ShellRouteMatch ||
      isMessagesThreadLocation(below.matchedLocation) &&
          messagesSplitPageAt(context);
}
