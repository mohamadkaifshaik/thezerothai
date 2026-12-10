import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/page_below.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/shell/shell_geometry.dart';
import '../../../../core/widgets/layout/tablet_modal.dart';

/// How a composer route (`/compose`, `/compose/reply/:id`) draws its editor
/// now (tablet plan section 4.1, Composer and ReplyComposer rows; 5.4).
enum ComposerPresentation {
  /// The editor fills the window: phones, a cold start (a deep link) on the
  /// tablet and desktop layouts, and desktop `/compose` with nothing below.
  fullScreen,

  /// The tablet layout (600-1199 dp) with a page
  /// under the route: D 600, centred on the content area beside the rail
  /// (or on the window over a full-screen page), scrim over everything.
  tabletDialog,

  /// The reply route's dialog on the desktop layout (>= 1200 dp): 600 wide,
  /// hung under the top of the window (ruling R-1).
  legacyDialog,

  /// New-post compose on the desktop (>= 1200 dp) with a page under the
  /// route: the reply's desktop dialog pattern (600 dp wide, hung under the
  /// top of the window), taller for the media and poll builders, over the
  /// page it was opened from with a scrim. A cold start (a deep link) is
  /// full screen, as on the tablet.
  desktopDialog,
}

/// The presentation for a window [width] wide (a pure rule).
///
/// [hasPageBelow]: the route is not the first page (the cold-start rule: a
/// typed URL, a reload, a restored history or a deep link has nothing under
/// it, so it is full screen even on the tablet layout). [reply]: the reply
/// route, which keeps its dialog on the desktop even on a cold start.
ComposerPresentation composerPresentationFor({
  required double width,
  required bool hasPageBelow,
  required bool reply,
}) {
  if (ShellBand.of(width).isTablet) {
    return hasPageBelow
        ? ComposerPresentation.tabletDialog
        : ComposerPresentation.fullScreen;
  }
  if (reply && width >= AppBreakpoints.desktop) {
    return ComposerPresentation.legacyDialog;
  }
  if (!reply && hasPageBelow && width >= AppBreakpoints.desktop) {
    return ComposerPresentation.desktopDialog;
  }
  return ComposerPresentation.fullScreen;
}

/// The page of `/compose`: the same type at every width, so a resize across
/// 600 or 1200 dp updates the route instead of replacing it
/// (`Page.canUpdate` compares the type and the key).
///
/// Its route is opaque while full screen (the page under it offstage, as
/// with today's `MaterialPage`) and not opaque while it is the tablet dialog
/// (the page under it painted behind the scrim). The plan (section 4.1)
/// made the page never opaque because "the page's opacity cannot change on
/// resize"; the route's overlay entry can, so a resize switches it and
/// phones and desktop keep an opaque page. Its transition is the
/// `MaterialPage` one
/// (`MaterialRouteTransitionMixin`: the platform's enter animation, its
/// duration and the iOS back swipe) when full screen, and a fade when it is
/// the dialog. The page underneath never runs its exit animation (no
/// parallax or zoom-out under the composer), so it is always at rest when a
/// rotation or resize turns the full-screen composer into the dialog.
class ComposerPage<T> extends Page<T> {
  const ComposerPage({
    required this.child,
    super.key,
    super.name,
    super.arguments,
    super.restorationId,
  });

  final Widget child;

  @override
  Route<T> createRoute(BuildContext context) => _ComposerPageRoute<T>(this);
}

class _ComposerPageRoute<T> extends PageRoute<T>
    with MaterialRouteTransitionMixin<T> {
  _ComposerPageRoute(ComposerPage<T> page) : super(settings: page);

  ComposerPage<T> get _page => settings as ComposerPage<T>;

  /// The presentation is a dialog: the route is then not opaque.
  bool _dialog = false;

  bool _dialogIn(BuildContext context) {
    final presentation = composerPresentationFor(
      width: MediaQuery.sizeOf(context).width,
      hasPageBelow: !isFirst,
      reply: false,
    );
    return presentation == ComposerPresentation.tabletDialog ||
        presentation == ComposerPresentation.desktopDialog;
  }

  @override
  void install() {
    final context = navigator?.context;
    _dialog = context != null && _dialogIn(context);
    super.install();
  }

  @override
  Widget buildContent(BuildContext context) => _page.child;

  /// Opaque while full screen, as `MaterialPage` (the page under it is
  /// offstage, as today); not opaque while it is the dialog, so the page
  /// under it shows behind the scrim. A resize that switches the
  /// presentation switches the overlay entry after the frame
  /// ([buildTransitions]).
  @override
  bool get opaque => !_dialog;

  @override
  bool get maintainState => true;

  @override
  bool get fullscreenDialog => false;

  @override
  bool canTransitionFrom(TransitionRoute<dynamic> previousRoute) => false;

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final dialog = _dialogIn(context);
    if (dialog != _dialog) {
      _dialog = dialog;
      // `TransitionRoute` sets the entry's opacity from [opaque] when the
      // transition completes; a resize after that needs it set again (not
      // during a build: the overlay rebuilds).
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (isActive && (animation.isCompleted) && overlayEntries.isNotEmpty) {
          overlayEntries.first.opaque = opaque;
        }
      });
    }
    if (dialog) return FadeTransition(opacity: animation, child: child);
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

/// The child of the composer routes: the [editor] full screen, in the
/// tablet dialog or (the reply only) in today's dialog, per
/// [composerPresentationFor].
///
/// It owns one `GlobalKey` and puts it on the [editor] in every branch
/// (tablet plan section 5.2, "Composer and reply editors"), so a resize or a
/// rotation across 600 or 1200 dp re-parents the editor: its cubits, its text field and what was typed
/// survive. [pageKey] is the route's page key (`GoRouterState.pageKey`),
/// used to find the page under it.
class ComposerRouteFrame extends StatefulWidget {
  const ComposerRouteFrame({
    super.key,
    required this.pageKey,
    required this.reply,
    required this.semanticLabel,
    required this.editor,
    this.drawScrim = true,
  });

  final LocalKey pageKey;

  /// The reply route ([ComposerPresentation.legacyDialog] on the desktop).
  final bool reply;

  /// Names the tablet dialog ("New post", "Reply").
  final String semanticLabel;

  final Widget editor;

  /// The tablet dialog draws its own scrim. Off for a route that has a
  /// barrier of its own (the reply's `CustomTransitionPage`).
  final bool drawScrim;

  @override
  State<ComposerRouteFrame> createState() => _ComposerRouteFrameState();
}

class _ComposerRouteFrameState extends State<ComposerRouteFrame> {
  final GlobalKey _editorKey = GlobalKey(debugLabel: 'composer-editor');

  @override
  Widget build(BuildContext context) {
    final presentation = composerPresentationFor(
      width: MediaQuery.sizeOf(context).width,
      hasPageBelow: !(ModalRoute.of(context)?.isFirst ?? true),
      reply: widget.reply,
    );
    // The scope sits inside the keyed subtree, so it moves with the editor
    // and a switch only notifies it.
    final editor = KeyedSubtree(
      key: _editorKey,
      child: ComposerPresentationScope(
        presentation: presentation,
        child: widget.editor,
      ),
    );
    switch (presentation) {
      case ComposerPresentation.fullScreen:
        return editor;
      case ComposerPresentation.legacyDialog
          when MediaQuery.sizeOf(context).width >= AppBreakpoints.desktop:
        return _DesktopComposerDialog(editor: editor);
      case ComposerPresentation.legacyDialog:
        return LayoutBuilder(
          builder: (context, constraints) => Dialog(
            clipBehavior: Clip.antiAlias,
            child: SizedBox(
              width: 600,
              height: constraints.maxHeight * .85,
              child: editor,
            ),
          ),
        );
      case ComposerPresentation.desktopDialog:
        return _DesktopComposerDialog(
          editor: editor,
          semanticLabel: widget.semanticLabel,
          drawScrim: widget.drawScrim,
          maxHeight: AppSize.composerDialogMaxHeight,
        );
      case ComposerPresentation.tabletDialog:
        return _TabletComposerDialog(
          host: TabletModalHost(
            overShell: composerOverRail(context, widget.pageKey),
          ),
          semanticLabel: widget.semanticLabel,
          drawScrim: widget.drawScrim,
          editor: editor,
        );
    }
  }
}

/// The [ComposerPresentation] the editor of a [ComposerRouteFrame] is drawn
/// in, so the editor can choose its look (the reply composer: the phone
/// header full screen, the dialog footer in either dialog) without
/// repeating the width, flag and cold-start rule.
class ComposerPresentationScope extends InheritedWidget {
  const ComposerPresentationScope({
    super.key,
    required this.presentation,
    required super.child,
  });

  final ComposerPresentation presentation;

  /// The presentation above [context]; full screen outside a frame (a test
  /// that mounts the editor alone).
  static ComposerPresentation of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<ComposerPresentationScope>()
          ?.presentation ??
      ComposerPresentation.fullScreen;

  @override
  bool updateShouldNotify(ComposerPresentationScope oldWidget) =>
      oldWidget.presentation != presentation;
}

/// Whether the page right under the route with [pageKey] draws the tablet
/// rail ([pageBelowDrawsRail]): the dialog then centres on the content area
/// beside it; over a full-screen root page it centres on the window (T2
/// ruling 2).
bool composerOverRail(BuildContext context, LocalKey pageKey) =>
    pageBelowDrawsRail(context, pageKey);

/// The composer dialog of the tablet layout (code D 600): at most
/// `min(600, C - 48)` wide and `min(85 % of H, 720)` tall, within
/// `H - keyboard - 48`, centred on the content area of [host]. The scrim
/// covers the whole window, the rail included. Escape closes it the way
/// Close does (asking first when something was typed).
///
/// It sits in a transparent full-window `Scaffold`, so the editor's own
/// `Scaffold` is nested: a snack bar shown while it is open floats over the
/// scrim at the bottom of the same content area as the shell's (tablet plan
/// section 4.2), not inside the dialog.
class _TabletComposerDialog extends StatelessWidget {
  const _TabletComposerDialog({
    required this.host,
    required this.semanticLabel,
    required this.drawScrim,
    required this.editor,
  });

  final TabletModalHost host;
  final String semanticLabel;
  final bool drawScrim;
  final Widget editor;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final height = math.min(size.height * .85, AppSize.composerDialogMaxHeight);
    final insets = host.dialogInsets(context);
    return TabletModalScope(
      host: host,
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): () =>
              Navigator.of(context).maybePop(),
        },
        child: TabletSnackBarTheme(
          content: host.contentIn(context),
          child: Scaffold(
            backgroundColor: Colors.transparent,
            body: Stack(
              fit: StackFit.expand,
              children: [
                if (drawScrim)
                  ModalBarrier(
                    color: context.appColors.scrim,
                    dismissible: false,
                  ),
                Semantics(
                  label: semanticLabel,
                  namesRoute: true,
                  scopesRoute: true,
                  explicitChildNodes: true,
                  child: Dialog(
                    insetPadding: insets,
                    clipBehavior: Clip.antiAlias,
                    child: SizedBox(
                      width: AppSize.composerDialogMax,
                      height: height,
                      // The dialog is inside the safe area already: the
                      // editor's `SafeArea` and app bar add nothing more.
                      child: Builder(
                        builder: (inner) => MediaQuery.removePadding(
                          context: inner,
                          removeLeft: true,
                          removeTop: true,
                          removeRight: true,
                          removeBottom: true,
                          child: editor,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The composer dialog on desktop (>= 1200 dp; the desktop ReplyComposer and
/// Composer mocks): 600 dp wide, hung [AppSize.desktopModalTop] under the top
/// of the window and at most [maxHeight] tall (the reply: the short
/// [AppSize.replyDialogDesktopHeight]; a new post: the taller
/// [AppSize.composerDialogMaxHeight] for media and polls); the body scrolls
/// past that. Escape closes it the way Close does, asking first when
/// something was typed. Under 1200 dp off the tablet layout the reply keeps
/// the centred 600 x 85 % dialog.
///
/// [drawScrim] draws the scrim for a route with no barrier of its own (the
/// post composer's `ComposerPage`); the reply's page has one.
class _DesktopComposerDialog extends StatelessWidget {
  const _DesktopComposerDialog({
    required this.editor,
    this.semanticLabel,
    this.drawScrim = false,
    this.maxHeight = AppSize.replyDialogDesktopHeight,
  });

  final Widget editor;
  final String? semanticLabel;
  final bool drawScrim;
  final double maxHeight;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    const inset = EdgeInsets.fromLTRB(
      AppSpacing.lg,
      AppSize.desktopModalTop,
      AppSpacing.lg,
      AppSpacing.lg,
    );
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.of(context).maybePop(),
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (drawScrim)
            ModalBarrier(color: context.appColors.scrim, dismissible: false),
          Semantics(
            label: semanticLabel,
            namesRoute: semanticLabel != null,
            scopesRoute: semanticLabel != null,
            explicitChildNodes: true,
            child: Dialog(
              alignment: Alignment.topCenter,
              insetPadding: inset,
              clipBehavior: Clip.antiAlias,
              child: SizedBox(
                width: AppSize.composerDialogMax,
                height: math.min(maxHeight, size.height - inset.vertical),
                child: editor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A `/compose` link opened on its own on a wide screen (a cold start, a
/// reload or a typed URL: nothing under the composer) goes Home first and
/// opens the composer over it, so it is the dialog over Home it is
/// everywhere else (roadmap P1-5, W2) instead of a full page. Everything
/// the composer starts from on a cold link is in [uri] (`?draft=`,
/// `?quote=`, `?plan=`, `?community=`), so pushing it again loses nothing.
/// Phones, and a composer pushed over a page, build [child] as before.
class ComposeLinkOverHome extends StatefulWidget {
  const ComposeLinkOverHome({
    super.key,
    required this.uri,
    required this.homePath,
    required this.child,
  });

  final Uri uri;
  final String homePath;
  final Widget child;

  @override
  State<ComposeLinkOverHome> createState() => _ComposeLinkOverHomeState();
}

class _ComposeLinkOverHomeState extends State<ComposeLinkOverHome> {
  bool _relaunching = false;

  bool _alone(BuildContext context) => ModalRoute.of(context)?.isFirst ?? false;

  @override
  Widget build(BuildContext context) {
    if (_relaunching) return const SizedBox.shrink();
    final width = MediaQuery.sizeOf(context).width;
    final dialogWithPage = composerPresentationFor(
      width: width,
      hasPageBelow: true,
      reply: false,
    );
    if (dialogWithPage == ComposerPresentation.fullScreen || !_alone(context)) {
      return widget.child;
    }
    _relaunching = true;
    final router = GoRouter.of(context);
    final target = widget.uri.toString();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      router.go(widget.homePath);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        router.push<void>(target);
      });
    });
    return const SizedBox.shrink();
  }
}
