import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/shell/shell_geometry.dart';
import '../display/app_accent_headline.dart';
import '../layout/app_back_header.dart';
import '../buttons/app_pill_button.dart';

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

/// A single-purpose page (Change handle, Download my data, Delete account):
/// the app bar, a [eyebrow] kicker (upper-cased by the caller) over the headline, the [children], then
/// the actions. One page, two arrangements from the mocks: below 600 dp the
/// actions are pinned to the bottom as full-width pills (the [secondary] one
/// quiet, as a text button); from 600 dp they follow the content, the
/// [secondary] one first as an outline pill.
class AppFormPage extends StatelessWidget {
  const AppFormPage({
    super.key,
    required this.title,
    required this.headlineLead,
    this.headlineAccent,
    this.headlineTail = '.',
    required this.children,
    this.leading,
    this.eyebrow,
    this.eyebrowColor,
    this.primary,
    this.secondary,
    this.phoneArtboard = false,
    this.phoneBack,
    this.phoneHeadlineLeading,
    this.pairedPhoneActions = false,
  });

  final String title;

  /// The display headline: [headlineLead], the accented [headlineAccent]
  /// (none: a plain headline, with no tail) and [headlineTail].
  final String headlineLead;
  final String? headlineAccent;
  final String headlineTail;
  final List<Widget> children;

  /// The app bar's leading widget; null keeps its default.
  final Widget? leading;
  final String? eyebrow;

  /// Defaults to the accent text colour.
  final Color? eyebrowColor;
  final AppFormAction? primary;
  final AppFormAction? secondary;
  final bool phoneArtboard;
  final VoidCallback? phoneBack;
  final Widget? phoneHeadlineLeading;
  final bool pairedPhoneActions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    final artboard = phone && phoneArtboard;
    final size = artboard
        ? 28.0
        : phone
        ? AppAccountLayout.phoneHeadline
        : AppAccountLayout.wideHeadline;
    final headlineStyle = artboard
        ? TextStyle(
            fontFamily: AppFonts.body,
            color: theme.colorScheme.onSurface,
            fontSize: size,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.7,
            height: 34 / 28,
          )
        : null;
    final headline = headlineAccent == null
        ? AppAccentHeadline.plain(
            headlineLead,
            size: size,
            style: headlineStyle,
          )
        : AppAccentHeadline(
            lead: headlineLead,
            accent: headlineAccent!,
            size: size,
            tail: headlineTail,
            style: headlineStyle,
          );
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (artboard && phoneHeadlineLeading != null) ...[
          phoneHeadlineLeading!,
          const SizedBox(height: 14),
        ],
        if (!artboard && eyebrow != null) ...[
          Text(
            eyebrow!,
            style: AppTextStyles.eyebrow(theme)
                .copyWith(color: eyebrowColor ?? context.appColors.accentText),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        headline,
        for (final (index, child) in children.indexed) ...[
          SizedBox(
            height: artboard && index == 0
                ? AppSpacing.sm
                : AppAccountLayout.sectionGap,
          ),
          child,
        ],
      ],
    );
    final actions = _actions(phone);
    final horizontalPadding = artboard ? 20.0 : AppAccountLayout.pagePaddingH;
    final bottomPadding = artboard ? 20.0 : AppAccountLayout.pagePaddingBottom;
    final body = Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        // 680 as a leaf in the tablet shell (the readable column); 600
        // everywhere else, including routes outside the shell.
        constraints: BoxConstraints(
          maxWidth: (ShellGeometry.maybeOf(context)?.tablet ?? false)
              ? AppSize.readableMax
              : AppSize.contentMax,
        ),
        // On the phone the page fills the screen, so the actions sit at the
        // bottom (the mock's `margin-top: auto`); it scrolls when it cannot
        // fit. Wider layouts keep the actions under the content.
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              AppAccountLayout.pagePaddingTop,
              horizontalPadding,
              // The floating bar's inset (`ui_shell`); 0 under the docked
              // bar.
              bottomPadding + MediaQuery.paddingOf(context).bottom,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: !phone
                    ? 0
                    : math.max(
                        0,
                        constraints.maxHeight -
                            AppAccountLayout.pagePaddingTop -
                            bottomPadding -
                            MediaQuery.paddingOf(context).bottom,
                      ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  content,
                  if (actions != null)
                    Padding(
                      padding: const EdgeInsets.only(
                        top: AppAccountLayout.actionsTop,
                      ),
                      child: actions,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return Scaffold(
      appBar: artboard ? null : AppBar(leading: leading, title: Text(title)),
      body: artboard
          ? SafeArea(
              bottom: false,
              child: Column(
                children: [
                  AppBackHeader(
                    title: title,
                    onBack: phoneBack,
                    verticalPadding: 14,
                  ),
                  Expanded(child: body),
                ],
              ),
            )
          : body,
    );
  }

  Widget? _actions(bool phone) {
    final first = primary;
    final second = secondary;
    if (first == null && second == null) return null;
    Widget pill(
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
    if (phone) {
      if (pairedPhoneActions && first != null && second != null) {
        return Row(
          children: [
            Expanded(
              child: pill(
                second,
                variant: AppButtonVariant.outline,
                size: AppButtonSize.large,
              ),
            ),
            const SizedBox(width: AppAccountLayout.actionsGap),
            Expanded(child: pill(first, size: AppButtonSize.large)),
          ],
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (first != null) pill(first, size: AppButtonSize.large),
          if (first != null && second != null)
            const SizedBox(height: AppAccountLayout.actionsGap),
          if (second != null) pill(second, variant: AppButtonVariant.text),
        ],
      );
    }
    return Wrap(
      spacing: AppAccountLayout.actionsGap,
      runSpacing: AppAccountLayout.actionsGap,
      children: [
        if (second != null) pill(second, variant: AppButtonVariant.outline),
        if (first != null) pill(first),
      ],
    );
  }
}
