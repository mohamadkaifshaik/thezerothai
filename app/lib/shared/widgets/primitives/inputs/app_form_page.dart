import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../buttons/app_pill_button.dart';
import '../layout/app_page_bar.dart';

/// One action of an [AppFormPage].
@immutable
class AppFormAction {
  const AppFormAction({
    required this.label,
    required this.onPressed,
    this.variant = AppButtonVariant.primary,
    this.icon,
    this.busy = false,
    this.busySemanticsLabel,
  });

  final String label;

  /// Null shows the action disabled.
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final IconData? icon;
  final bool busy;
  final String? busySemanticsLabel;
}

/// A page with one job (Change handle, Export data, Delete account): the bar,
/// the [children] in a column of [maxWidth], then its actions.
///
/// On a phone the [primary] action is pinned at the bottom with
/// [phoneSecondary] under it as text, unless the window is too low for that.
/// On wider windows they follow the content, [wideSecondary] outlined beside
/// the [primary] one.
///
/// The children bring the space above them (a field has its own). A
/// [SettingsGroup] keeps its own side margin; anything else goes in an
/// [AppFormInset].
class AppFormPage extends StatelessWidget {
  const AppFormPage({
    super.key,
    required this.title,
    required this.children,
    required this.onBack,
    this.busy = false,
    this.primary,
    this.phoneSecondary,
    this.wideSecondary,
    this.evenChoice = false,
  });

  final String title;
  final List<Widget> children;
  final VoidCallback onBack;

  /// The page cannot be left now.
  final bool busy;
  final AppFormAction? primary;
  final AppFormAction? phoneSecondary;
  final AppFormAction? wideSecondary;

  /// A phone gives both actions the same room, side by side, the [primary] one
  /// last: neither answer is the expected one (a consent). At large text they
  /// stand under each other.
  final bool evenChoice;

  static const double maxWidth = 640;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final phone = media.size.width < AppBreakpoints.mobile;
    final pinned =
        phone &&
        media.size.height - media.viewInsets.bottom >=
            360 * media.textScaler.scale(1);
    final secondary = phone ? phoneSecondary : wideSecondary;
    final actions = [
      if (primary case final action?)
        _pill(
          action,
          size: phone ? AppButtonSize.large : AppButtonSize.regular,
        ),
      if (secondary != null)
        _pill(
          secondary,
          variant: phone && !evenChoice
              ? AppButtonVariant.text
              : AppButtonVariant.outline,
          size: phone && evenChoice
              ? AppButtonSize.large
              : AppButtonSize.regular,
        ),
    ];
    final beside =
        phone &&
        evenChoice &&
        actions.length == 2 &&
        media.textScaler.scale(1) < 1.3;
    final column = beside
        ? IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                for (final action in actions.reversed) Expanded(child: action),
              ],
            ),
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: evenChoice ? AppSpacing.sm : AppSpacing.xs,
            children: actions,
          );
    return Scaffold(
      appBar: AppPageBar(title: title, busy: busy, onBack: onBack),
      body: Column(
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: maxWidth),
                child: SingleChildScrollView(
                  padding: EdgeInsets.only(
                    bottom: AppSpacing.lg + (pinned ? 0 : media.padding.bottom),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ...children,
                      if (!pinned && actions.isNotEmpty)
                        AppFormInset(
                          top: AppSpacing.xs,
                          child: phone
                              ? column
                              : Wrap(
                                  spacing: 10,
                                  runSpacing: AppSpacing.sm,
                                  children: actions,
                                ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (pinned && actions.isNotEmpty) ...[
            Divider(height: 1, color: context.appColors.hairline),
            SafeArea(
              top: false,
              minimum: const EdgeInsets.fromLTRB(16, 10, 16, 14),
              child: column,
            ),
          ],
        ],
      ),
    );
  }

  static Widget _pill(
    AppFormAction action, {
    AppButtonVariant? variant,
    AppButtonSize size = AppButtonSize.regular,
  }) => AppPillButton(
    label: action.label,
    onPressed: action.onPressed,
    variant: variant ?? action.variant,
    size: size,
    icon: action.icon,
    busy: action.busy,
    busySemanticsLabel: action.busySemanticsLabel,
  );
}

/// The side margin of an [AppFormPage] around [child].
class AppFormInset extends StatelessWidget {
  const AppFormInset({
    super.key,
    this.top = 0,
    this.bottom = 0,
    required this.child,
  });

  final double top;
  final double bottom;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(AppSpacing.md, top, AppSpacing.md, bottom),
    child: child,
  );
}
