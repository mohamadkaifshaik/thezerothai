import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/states/app_tap_area.dart';
import '../../../features/posts/presentation/post_subscription_policy.dart';
import '../../../features/premium/presentation/plus_upsell.dart';
import '../primitives/buttons/app_pill_button.dart';
import '../primitives/overlays/app_sheet.dart';
import 'centred_on_text_line.dart';

/// Which tick an account shows after its name.
enum VerifiedKind {
  /// An active paid subscriber (a person): the blue tick.
  person(
    label: 'Verified subscriber',
    description: 'This account has an active Plus subscription.',
  ),

  /// A brand our team verified: the glowing teal tick.
  brand(
    label: 'Verified brand',
    description:
        'Our team verified this account belongs to the brand it represents.',
  );

  const VerifiedKind({required this.label, required this.description});

  /// What screen readers say for the tick, and the sheet's title.
  final String label;

  /// The sheet's sentence.
  final String description;
}

/// The tick for an account's two server-filled bools: [brand] is
/// `verified`, [subscriber] is `subscriptionVerified`. Brand wins (the
/// server never sets both); null shows no tick.
VerifiedKind? verifiedKindOf({required bool brand, required bool subscriber}) =>
    brand
    ? VerifiedKind.brand
    : subscriber
    ? VerifiedKind.person
    : null;

/// The verified tick after a name: blue ([AppColors.verified], the same
/// blue in both themes; [AppPhotoPanel.verified] on dark bands) for a Plus
/// subscriber, the bright teal ([AppPalette.tealElectric]) with a soft
/// [AppShadows.primaryGlowColor] glow for a brand in both light and dark
/// themes. It keeps the glyph's size in layout (so name rows stay at their
/// numbers) while taps land within [minTapTarget] of it, and a tap opens a
/// sheet that says what the tick means.
///
/// Given the [nameStyle] of the name it follows, the tick is as tall as that
/// name's font size (never below [size]) and grows with the reader's text
/// size (up to [maxTextScale] in a row), so a 30 sp profile name gets a 30 dp tick and a 15 sp feed name
/// keeps 16 dp. Inside a `WidgetSpan` set [inTextSpan]: the span already
/// scales its child with the text. In a row aligned on the text baseline set
/// [onBaseline], so the tick centres on the name's line instead of standing
/// on its baseline.
class VerifiedBadge extends StatelessWidget {
  const VerifiedBadge({
    super.key,
    required this.kind,
    this.size = AppIconSize.sm,
    this.onDark = false,
    this.nameStyle,
    this.inTextSpan = false,
    this.onBaseline = false,
  });

  /// The smallest tap area, centred on the glyph.
  static const double minTapTarget = 32;

  /// How far a tick in a row grows with the reader's text size: past 1.5x
  /// the name keeps growing but the tick stops, so a name row (name, tick,
  /// handle, time) still fits a 320 dp phone at 2x text.
  static const double maxTextScale = 1.5;

  final VerifiedKind kind;

  /// The glyph's size without a [nameStyle], and its least size with one.
  final double size;

  /// Kept for callers marking badges on dark bands; brand ticks now use
  /// [AppPalette.tealElectric] in both themes.
  final bool onDark;

  /// The style of the name the tick follows (merged over the ambient
  /// [DefaultTextStyle]); null keeps the fixed [size].
  final TextStyle? nameStyle;

  /// The tick sits in a `WidgetSpan` of the name's text, which scales it.
  final bool inTextSpan;

  /// The tick sits in a row aligned on the text baseline.
  final bool onBaseline;

  /// The glyph's size for a name in [nameStyle]: its font size (scaled by
  /// the reader's text size outside a text span), never below [min].
  static double sizeFor(
    BuildContext context,
    TextStyle? nameStyle, {
    double min = AppIconSize.sm,
    bool inTextSpan = false,
  }) {
    if (nameStyle == null) return min;
    final fontSize = DefaultTextStyle.of(context).style
        .merge(nameStyle)
        .fontSize;
    if (fontSize == null) return min;
    final shown = inTextSpan
        ? fontSize
        : MediaQuery.textScalerOf(context)
              .clamp(maxScaleFactor: maxTextScale)
              .scale(fontSize);
    return shown < min ? min : shown;
  }

  @override
  Widget build(BuildContext context) {
    final glyph = nameStyle == null
        ? size
        : sizeFor(context, nameStyle, min: size, inTextSpan: inTextSpan);
    final badge = AppTapArea(
      minSize: const Size.square(minTapTarget),
      child: Semantics(
        button: true,
        label: kind.label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => showVerifiedSheet(context, kind),
          child: _Tick(kind: kind, size: glyph, onDark: onDark),
        ),
      ),
    );
    return onBaseline
        ? CentredOnTextLine(style: nameStyle, child: badge)
        : badge;
  }
}

/// The glyph alone: blue for a person; for a brand the theme's teal with a
/// glow scaled to the glyph (the 26 px blur of the large glows would swamp a
/// 16 px tick), centred behind it.
class _Tick extends StatelessWidget {
  const _Tick({required this.kind, required this.size, this.onDark = false});

  final VerifiedKind kind;
  final double size;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final brand = kind == VerifiedKind.brand;
    return Icon(
      Icons.verified,
      size: size,
      color: brand
          ? AppPalette.tealElectric
          : onDark
          ? AppPhotoPanel.verified
          : context.appColors.verified,
      shadows: brand
          ? [Shadow(color: AppShadows.primaryGlowColor, blurRadius: size / 2)]
          : null,
    );
  }
}

/// The sheet a tick opens: its [VerifiedKind.label] and sentence, and for a
/// subscriber's tick a "Get Plus" button when the viewer can buy Plus here
/// (`subscriptionCanUpsell`). Get Plus closes the sheet, then opens the
/// upsell.
///
/// The upsell opens from the root navigator's context: the tick may be gone
/// by then (a search suggestion's panel closes when the sheet takes focus).
Future<void> showVerifiedSheet(BuildContext context, VerifiedKind kind) async {
  final canUpsell =
      kind == VerifiedKind.person && subscriptionCanUpsell(context);
  final opener =
      Navigator.maybeOf(context, rootNavigator: true)?.context ?? context;
  final getPlus = await showAppSheet<bool>(
    context: context,
    semanticLabel: kind.label,
    builder: (_) => VerifiedSheet(kind: kind, canUpsell: canUpsell),
  );
  if (getPlus == true && opener.mounted) openPlusUpsell(opener);
}

/// The content of [showVerifiedSheet]. Pops `true` for Get Plus.
class VerifiedSheet extends StatelessWidget {
  const VerifiedSheet({super.key, required this.kind, required this.canUpsell});

  final VerifiedKind kind;

  /// Show Get Plus (a subscriber's tick only).
  final bool canUpsell;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          0,
          AppSpacing.md,
          AppSpacing.md,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ExcludeSemantics(
                  child: _Tick(kind: kind, size: AppIconSize.lg),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(kind.label, style: theme.textTheme.titleLarge),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(kind.description, style: theme.textTheme.bodyLarge),
            if (canUpsell && kind == VerifiedKind.person) ...[
              const SizedBox(height: AppSpacing.md),
              SizedBox(
                width: double.infinity,
                child: AppPillButton(
                  label: 'Get Plus',
                  variant: AppButtonVariant.navy,
                  stretch: true,
                  onPressed: () => Navigator.of(context).pop(true),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
