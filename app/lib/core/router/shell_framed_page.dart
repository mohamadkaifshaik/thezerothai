import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/shell/shell_geometry.dart';
import 'main_shell.dart';

/// A root page that keeps the navigation around it on wide screens (roadmap
/// P1-5, W2): Drafts, Scheduled, the article reader and (on the tablet
/// layout) the article editor. From 600 dp, opened over a shell page
/// (Settings, Home) or on its own (a link), it draws [MainShell] around
/// itself, so the rail stays; phones keep today's full-screen page.
///
/// It stays full screen when [framed] is false (the composer's draft picker)
/// and when the page under it is not a shell page (opened over the
/// composer): a rail tap there would leave the composer behind.
///
/// One `GlobalKey` on [child] in both branches, so crossing 600 dp
/// re-parents the page (its scroll position and cubits) instead of
/// rebuilding it.
class ShellFramedPage extends StatefulWidget {
  const ShellFramedPage({
    super.key,
    required this.location,
    required this.pageKey,
    required this.child,
    this.framed = true,
    this.framedOnDesktop = true,
  });

  /// The page's path (the shell's location: nothing on the rail matches it).
  final String location;

  /// The route's page key, to find the page under it.
  final LocalKey pageKey;
  final Widget child;
  final bool framed;

  /// False: from 1200 dp the page keeps the whole window (the article
  /// editor, whose own library pane sits beside the text there; the desktop
  /// shell would fit it in the 600 dp column).
  final bool framedOnDesktop;

  @override
  State<ShellFramedPage> createState() => _ShellFramedPageState();
}

class _ShellFramedPageState extends State<ShellFramedPage> {
  final GlobalKey _childKey = GlobalKey(debugLabel: 'shell-framed-page');

  @override
  Widget build(BuildContext context) {
    final child = KeyedSubtree(key: _childKey, child: widget.child);
    final band = ShellBand.of(MediaQuery.sizeOf(context).width);
    final wide =
        band != ShellBand.phone &&
        (widget.framedOnDesktop || band != ShellBand.desktop);
    if (!widget.framed ||
        !wide ||
        !shellOrNothingBelow(context, widget.pageKey)) {
      return child;
    }
    return MainShell(location: widget.location, rootPage: true, child: child);
  }
}

/// Whether the root page with [pageKey] sits right over a shell page, or is
/// the first page (a cold link). False over another root page (the composer,
/// a thread) and outside a router.
bool shellOrNothingBelow(BuildContext context, LocalKey pageKey) {
  final router = GoRouter.maybeOf(context);
  if (router == null) return false;
  final matches = router.routerDelegate.currentConfiguration.matches;
  final index = matches.indexWhere((m) => m.pageKey == pageKey);
  if (index < 0) return false;
  return index == 0 || matches[index - 1] is ShellRouteMatch;
}
