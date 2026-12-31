import 'package:material_ui/material_ui.dart';

import '../../../../../core/icons/dz_icon_data.dart';
import '../../../../../core/icons/dz_icons.dart';
import '../../../../../core/icons/dz_icon.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../../../../../shared/widgets/primitives/buttons/app_pill_button.dart';

/// The editor's own colours ([AppPhotoEditor]): X's dark chrome over the
/// photo.
abstract final class EditorColors {
  static const background = AppPhotoEditor.black;
  static const button = AppPhotoEditor.button;
  static const onButton = AppPhotoEditor.white;
  static const label = AppPhotoEditor.label;
  static const disabledPill = AppPhotoEditor.disabledPill;
  static const danger = AppPhotoEditor.danger;

  /// The panels over the photo (Enhance's card, the filter strip).
  static const card = AppPhotoEditor.card;

  /// The editors' sheets (More, Content settings): the viewers' black, as
  /// every sheet in the photo and video viewers.
  static const sheet = AppPhotoPanel.menu;

  /// What is chosen, and a dragged item's outline.
  static const accent = AppPhotoEditor.accent;
  static const chosen = AppPhotoEditor.chosen;
  static const line = AppPhotoEditor.line;
  static const edge = AppPhotoEditor.edge;
  static const fieldEdge = AppPhotoEditor.fieldEdge;
  static const hint = AppPhotoEditor.hint;
}

/// The editors' top bar: [leading] buttons, the centred [title], `Save to
/// gallery` (with [saveAction]) and the action (teal; greyed when [onAction]
/// is null).
class EditorTopBar extends StatelessWidget {
  const EditorTopBar({
    super.key,
    this.leading = const [],
    required this.title,
    this.actionLabel,
    this.onAction,
    this.saveAction,
    this.saveEnabled = true,
  });

  final List<Widget> leading;
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;
  final VoidCallback? saveAction;
  final bool saveEnabled;

  @override
  Widget build(BuildContext context) {
    final label = actionLabel;
    return ColoredBox(
      color: EditorColors.background,
      child: Padding(
        padding: MediaQuery.sizeOf(context).width >= AppBreakpoints.expanded
            ? const EdgeInsets.symmetric(
                horizontal: 20,
                vertical: AppSpacing.sm,
              )
            : const EdgeInsets.symmetric(
                horizontal: AppSpacing.smd,
                vertical: 6,
              ),
        // The title stays centred on the bar whatever sits either side.
        child: SizedBox(
          height: AppSpacing.minTapTarget,
          child: NavigationToolbar(
            centerMiddle: true,
            middleSpacing: 12,
            leading: leading.isEmpty
                ? null
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final (i, widget) in leading.indexed) ...[
                        if (i > 0) const SizedBox(width: AppSpacing.sm),
                        widget,
                      ],
                    ],
                  ),
            middle: Semantics(
              header: true,
              child: Text(
                title,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: EditorColors.onButton,
                  fontSize: AppFontSize.subheading,
                  fontWeight: AppTypeTokens.weightUi,
                ),
              ),
            ),
            trailing: label == null
                ? null
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: AppSpacing.sm,
                    children: [
                      if (saveAction != null)
                        EditorPill(
                          label: 'Save to gallery',
                          icon: DzIcons.download,
                          onPressed: saveEnabled ? saveAction : null,
                        ),
                      EditorPill(
                        label: label,
                        primary: true,
                        onPressed: onAction,
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

/// The editors' pill: teal for the main action, the tools' grey for any
/// other, white where [light] (an open Eraser, a tool's own main action).
class EditorPill extends StatelessWidget {
  const EditorPill({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.primary = false,
    this.light = false,
    this.stretch = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final DzIconData? icon;
  final bool primary;
  final bool light;
  final bool stretch;

  @override
  Widget build(BuildContext context) => AppPillButton(
    label: label,
    icon: icon,
    variant: primary
        ? AppButtonVariant.primary
        : light
        ? AppButtonVariant.white
        : AppButtonVariant.dark,
    fill: primary || light ? null : EditorColors.button,
    disabledFill: EditorColors.button,
    singleLine: true,
    stretch: stretch,
    onPressed: onPressed,
  );
}

/// A round button (the ✕): dark grey, or white with a black
/// icon when [selected].
class EditorRoundButton extends StatelessWidget {
  const EditorRoundButton({
    super.key,
    required this.icon,
    required this.label,
    this.onPressed,
    this.selected = false,
  });

  final DzIconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        enabled: onPressed != null,
        selected: selected,
        label: label,
        onTap: onPressed,
        excludeSemantics: true,
        child: SizedBox.square(
          dimension: AppSpacing.minTapTarget,
          child: Material(
            color: selected ? EditorColors.onButton : EditorColors.button,
            shape: const CircleBorder(
              // Drawn 44 wide in its 48.
              side: BorderSide(color: EditorColors.background, width: 2),
            ),
            child: AppInkWell(
              customBorder: const CircleBorder(),
              focusOutset: AppFocusEdge.insideBorder,
              onTap: onPressed,
              child: DzIcon(
                icon,
                color: selected
                    ? EditorColors.background
                    : EditorColors.onButton.withValues(
                        alpha: onPressed == null ? 0.4 : 1,
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One of the main screen's tools on a phone: a 52 dp rounded square with
/// [label] below. Disabled while [onPressed] is null.
class EditorToolButton extends StatelessWidget {
  const EditorToolButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final DzIconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final alpha = onPressed == null ? 0.4 : 1.0;
    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: label,
      onTap: onPressed,
      excludeSemantics: true,
      child: Material(
        type: MaterialType.transparency,
        child: AppInkWell(
          borderRadius: BorderRadius.circular(AppRadius.field),
          onTap: onPressed,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: EditorColors.button,
                  borderRadius: BorderRadius.circular(AppRadius.field),
                ),
                child: DzIcon(
                  icon,
                  color: EditorColors.onButton.withValues(alpha: alpha),
                ),
              ),
              const SizedBox(height: 5),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    color: EditorColors.label.withValues(alpha: alpha),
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
    );
  }
}

/// The round bin at the bottom centre while an item is dragged; red when
/// the item is over it.
class TrashTarget extends StatelessWidget {
  const TrashTarget({super.key, required this.active});

  final bool active;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Drag here to delete',
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        width: active ? 64 : 56,
        height: active ? 64 : 56,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: active ? EditorColors.danger : EditorColors.button,
          border: Border.all(color: EditorColors.onButton, width: 2),
        ),
        child: const DzIcon(DzIcons.trash, color: EditorColors.onButton),
      ),
    );
  }
}
