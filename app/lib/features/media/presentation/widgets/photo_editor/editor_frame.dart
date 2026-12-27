import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../../core/icons/dz_icon_data.dart';
import '../../../../../core/icons/dz_icon.dart';
import '../../../../../core/icons/dz_icons.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import 'editor_chrome.dart';

/// Shows [builder] over the whole window on the tablet and desktop layouts:
/// an editor needs the room, and nothing under it may take a stray drag.
/// [builder]'s content keeps clear of the device's own bars.
Future<T?> showEditorWindow<T>(
  BuildContext context, {
  required String semanticLabel,
  required WidgetBuilder builder,
}) => Navigator.of(context, rootNavigator: true).push<T>(
  PageRouteBuilder<T>(
    fullscreenDialog: true,
    transitionDuration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : AppMotion.pageTransition,
    reverseTransitionDuration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : AppMotion.pageTransition,
    pageBuilder: (context, _, _) => Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: semanticLabel,
      // Esc goes one step back, as in the app's dialogs.
      child: Actions(
        actions: {
          DismissIntent: CallbackAction<DismissIntent>(
            onInvoke: (_) => Navigator.of(context).maybePop(),
          ),
        },
        child: FocusScope(
          autofocus: true,
          child: ColoredBox(
            color: EditorColors.background,
            child: SafeArea(child: builder(context)),
          ),
        ),
      ),
    ),
    transitionsBuilder: (context, animation, _, child) =>
        FadeTransition(opacity: animation, child: child),
  ),
);

/// What both editors stand on, in the phone's sheet and in the window: dark
/// whatever the app's theme is, and lifted over the keyboard (neither host
/// does that by itself).
class EditorSurface extends StatelessWidget {
  const EditorSurface({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: EditorColors.background,
    child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: MediaQuery.removeViewInsets(
        context: context,
        removeBottom: true,
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height,
          child: Theme(
            data: buildAppTheme(brightness: Brightness.dark),
            child: Material(type: MaterialType.transparency, child: child),
          ),
        ),
      ),
    ),
  );
}

/// Whether an editor in a box [width] wide stands its tools and settings
/// beside the picture; narrower, they go under it.
bool editorIsWide(double width) => width >= AppBreakpoints.expanded;

/// One of an editor's tools, as its button shows it.
@immutable
class EditorTool {
  const EditorTool({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.selected = false,
  });

  final DzIconData icon;
  final String label;

  /// Null while the tool cannot be used.
  final VoidCallback? onPressed;
  final bool selected;
}

/// Builds an editor's timeline; `short` when the window has no height for
/// all of it.
typedef EditorTimelineBuilder = Widget Function(
  BuildContext context, {
  required bool short,
});

/// What stays around the tools on a wide window: the editor's name, its
/// Close, its Save and the tools. The shell provides it to the modes'
/// [EditorFrame]s.
class EditorHost extends InheritedWidget {
  const EditorHost({
    super.key,
    required this.title,
    required this.onClose,
    required this.toolsWith,
    this.onSave,
    this.timeline,
    required super.child,
  });

  final String title;

  /// Closes the editor. `finish` first keeps the open tool's changes; null
  /// when they cannot be kept yet.
  final void Function(VoidCallback? finish) onClose;

  /// The tools beside an open one: choosing another keeps the open tool's
  /// changes through `finish`, and none can be chosen while that is null.
  final List<EditorTool> Function(VoidCallback? finish) toolsWith;

  /// Saves a copy, with the open tool's changes (`finish` keeps them); null
  /// where the device cannot.
  final void Function(VoidCallback finish)? onSave;

  /// What stands under the picture on a wide window (the video's timeline).
  final EditorTimelineBuilder? timeline;

  static EditorHost? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<EditorHost>();

  @override
  bool updateShouldNotify(EditorHost oldWidget) => true;
}

/// An open tool: the picture with the tool's settings under it (a phone) or
/// at its end (a wide window, with the editor's tools at its start). Cancel
/// drops the tool's changes, Done keeps them.
class EditorFrame extends StatelessWidget {
  const EditorFrame({
    super.key,
    required this.title,
    required this.stage,
    required this.panel,
    required this.onCancel,
    required this.onDone,
    this.padStage = true,
    this.timelineAcross = false,
  });

  final String title;

  /// The picture and what is drawn over it.
  final Widget stage;

  /// The settings, told whether they stand beside the picture.
  final Widget Function(BuildContext context, bool wide) panel;
  final VoidCallback onCancel;

  /// Null while the changes cannot be kept (a collage with an empty cell).
  final VoidCallback? onDone;

  /// False for a stage that needs the room around the picture (the crop
  /// handles).
  final bool padStage;

  /// The timeline runs under the settings too (Trim needs its length).
  final bool timelineAcross;

  @override
  Widget build(BuildContext context) {
    final host = EditorHost.maybeOf(context);
    return EditorLayout(
      bar: (wide) => wide
          ? EditorTopBar(
              leading: [
                EditorRoundButton(
                  icon: DzIcons.close,
                  label: 'Close',
                  onPressed: host == null
                      ? onCancel
                      : () => host.onClose(onDone),
                ),
              ],
              title: host?.title ?? title,
              saveAction: host?.onSave == null
                  ? null
                  : () => host!.onSave!(onDone!),
              saveEnabled: onDone != null,
              actionLabel: host == null ? null : 'Next',
            )
          : EditorTopBar(
              leading: [EditorPill(label: 'Cancel', onPressed: onCancel)],
              title: title,
              actionLabel: 'Done',
              onAction: onDone,
            ),
      tools: host?.toolsWith(onDone),
      timeline: host?.timeline,
      timelineAcross: timelineAcross,
      stage: stage,
      padStage: padStage,
      panelTitle: title,
      panel: panel,
      footer: Row(
        spacing: AppSpacing.sm,
        children: [
          Expanded(
            child: EditorPill(label: 'Cancel', onPressed: onCancel),
          ),
          Expanded(
            child: EditorPill(label: 'Done', primary: true, onPressed: onDone),
          ),
        ],
      ),
    );
  }
}

/// The skeleton every screen of an editor shares: [bar] on top, then the
/// [stage] with the [panel] under it, or on a wide window between the [tools]
/// and the [panel] (named [panelTitle], with [footer] at its bottom).
class EditorLayout extends StatelessWidget {
  const EditorLayout({
    super.key,
    required this.bar,
    this.notice,
    this.tools,
    this.timeline,
    this.timelineAcross = false,
    required this.stage,
    this.padStage = true,
    required this.panelTitle,
    required this.panel,
    this.footer,
  });

  final Widget Function(bool wide) bar;

  /// A line under the bar.
  final Widget? notice;
  final List<EditorTool>? tools;
  final EditorTimelineBuilder? timeline;
  final bool timelineAcross;
  final Widget stage;
  final bool padStage;
  final String panelTitle;
  final Widget Function(BuildContext context, bool wide) panel;

  /// Only beside the picture: a phone has these in its bar.
  final Widget? footer;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: EditorColors.background,
    child: LayoutBuilder(
      builder: (context, box) {
        final wide = editorIsWide(box.maxWidth);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            bar(wide),
            if (wide)
              const Divider(height: 1, thickness: 1, color: EditorColors.line),
            ?notice,
            Expanded(
              child: wide
                  ? _beside(
                      context,
                      desktop: box.maxWidth >= 1200,
                      short: box.maxHeight < AppPhotoEditor.shortWindow,
                    )
                  : _under(context),
            ),
          ],
        );
      },
    ),
  );

  Widget _under(BuildContext context) => LayoutBuilder(
    builder: (context, box) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: padStage ? AppSpacing.md : 0,
            ),
            child: stage,
          ),
        ),
        // The picture keeps its share: on a short screen, over a keyboard or
        // at a large text size the settings scroll.
        ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: box.maxHeight * AppPhotoEditor.panelMaxShare,
          ),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.smd),
              child: panel(context, false),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _beside(
    BuildContext context, {
    required bool desktop,
    required bool short,
  }) {
    final tools = this.tools;
    final line = timeline?.call(context, short: short);
    final picture = Expanded(
      child: Padding(
        padding: EdgeInsets.all(
          !padStage
              ? 0
              : short
              ? AppSpacing.sm
              : desktop
              ? AppSpacing.xl
              : 20,
        ),
        child: stage,
      ),
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (tools != null)
          Container(
            width: desktop
                ? AppPhotoEditor.railDesktop
                : AppPhotoEditor.railTablet,
            decoration: const BoxDecoration(
              border: BorderDirectional(
                end: BorderSide(color: EditorColors.line),
              ),
            ),
            child: SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: AppSpacing.sm,
                vertical: desktop ? AppSpacing.smd : AppSpacing.sm,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: desktop ? 6 : 4,
                children: [
                  for (final tool in tools)
                    EditorRailButton(tool: tool, minHeight: desktop ? 68 : 60),
                ],
              ),
            ),
          ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    picture,
                    if (timelineAcross) _settings(context, desktop),
                  ],
                ),
              ),
              ?line,
            ],
          ),
        ),
        if (!timelineAcross) _settings(context, desktop),
      ],
    );
  }

  Widget _settings(BuildContext context, bool desktop) => Container(
    width: desktop ? AppPhotoEditor.panelDesktop : AppPhotoEditor.panelTablet,
    decoration: const BoxDecoration(
      color: EditorColors.sheet,
      border: BorderDirectional(start: BorderSide(color: EditorColors.line)),
    ),
    child: SafeArea(
      top: false,
      left: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      panelTitle,
                      style: const TextStyle(
                        color: EditorColors.onButton,
                        fontSize: AppFontSize.heading,
                        height: 1.3,
                        fontWeight: AppTypeTokens.weightUi,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  panel(context, true),
                ],
              ),
            ),
          ),
          if (footer case final footer?)
            DecoratedBox(
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: EditorColors.line)),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: AppSpacing.md,
                ),
                child: footer,
              ),
            ),
        ],
      ),
    ),
  );
}

/// An editor's tools under the picture on a phone: six across, fewer where
/// larger text would cut the names.
class EditorToolGrid extends StatelessWidget {
  const EditorToolGrid({super.key, required this.tools});

  final List<EditorTool> tools;

  /// The room a tool's name needs.
  static const double _nameWidth = 58;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final name = MediaQuery.textScalerOf(context).scale(_nameWidth);
      final across = (box.maxWidth / name).floor().clamp(
        3,
        math.min(6, tools.length),
      );
      return Wrap(
        runSpacing: AppSpacing.smd,
        children: [
          for (final tool in tools)
            SizedBox(
              width: box.maxWidth / across - 0.01,
              child: Center(
                child: EditorToolButton(
                  icon: tool.icon,
                  label: tool.label,
                  onPressed: tool.onPressed,
                ),
              ),
            ),
        ],
      );
    },
  );
}

/// A tool beside the picture: its icon over its name, white while it is
/// open.
class EditorRailButton extends StatelessWidget {
  const EditorRailButton({super.key, required this.tool, this.minHeight = 60});

  final EditorTool tool;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final ink = (tool.selected ? EditorColors.background : EditorColors.label)
        .withValues(alpha: tool.onPressed == null && !tool.selected ? 0.4 : 1);
    return Semantics(
      button: true,
      enabled: tool.onPressed != null,
      selected: tool.selected,
      label: tool.label,
      excludeSemantics: true,
      onTap: tool.onPressed,
      child: Material(
        color: tool.selected ? EditorColors.onButton : Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.field),
        clipBehavior: Clip.antiAlias,
        child: AppInkWell(
          borderRadius: BorderRadius.circular(AppRadius.field),
          onTap: tool.onPressed,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: minHeight),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              spacing: AppSpacing.xs,
              children: [
                DzIcon(tool.icon, size: 23, color: ink),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    tool.label,
                    maxLines: 1,
                    style: TextStyle(
                      color: ink,
                      fontSize: AppFontSize.small,
                      height: 16 / 12,
                      fontWeight: AppTypeTokens.weightLabel,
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
