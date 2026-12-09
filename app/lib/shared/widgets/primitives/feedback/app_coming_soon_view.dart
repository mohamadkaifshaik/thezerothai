import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/shell/shell_bottom_inset_sliver.dart';
import '../layout/app_main_column.dart';
import '../display/app_rings.dart';

/// A placeholder page with a rings illustration, feature copy and a footer.
class AppComingSoonView extends StatelessWidget {
  const AppComingSoonView({
    super.key,
    required this.title,
    required this.onBack,
    required this.icon,
    required this.headline,
    required this.body,
    required this.action,
    this.features = const [],
    this.note,
  });

  final String title;
  final VoidCallback onBack;
  final Widget icon;
  final String headline;
  final String body;
  final List<String> features;
  final Widget action;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final light = theme.brightness == Brightness.light;
    final ink = light ? AppPalette.navy : colors.onSurface;
    final muted = light ? AppPalette.mutedOnLight : colors.onSurfaceVariant;
    final outline = light ? AppPalette.uiBorderOnLight : colors.outline;
    final accent = light ? AppPalette.tealText : context.appColors.accentText;
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    final note = this.note;

    return ColoredBox(
      color: light ? AppPalette.pearl : colors.surface,
      child: AppMainColumn(
        showVerticalBorders: !phone,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppFullBleed(
              interactive: true,
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(8, 8, 12, 8),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 60),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: 'Back',
                        style: IconButton.styleFrom(
                          minimumSize: const Size.square(44),
                          padding: EdgeInsets.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: onBack,
                        icon: CustomPaint(
                          size: const Size.square(22),
                          painter: _BackChevron(
                            ink,
                            Directionality.of(context),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(
                            title,
                            style: _type(ink, 22, 27, FontWeight.w800, -0.4),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            AppFullBleed(
              child: Divider(
                height: 1,
                thickness: 1,
                color: light
                    ? AppPalette.notificationDividerLight
                    : colors.outlineVariant,
              ),
            ),
            Expanded(
              child: SafeArea(
                top: false,
                left: false,
                right: false,
                child: CustomScrollView(
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                      sliver: SliverFillRemaining(
                        hasScrollBody: false,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(28),
                              child: SizedBox(
                                width: double.infinity,
                                height: 220,
                                child: ColoredBox(
                                  color: light
                                      ? AppPalette.navy
                                      : AppPalette.navyDeep,
                                  child: Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      AppRings(
                                        rings: const [
                                          (100, 0.4),
                                          (180, 0.2),
                                          (270, 0.1),
                                        ],
                                        color: AppPalette.tealElectric,
                                        centre: (size) =>
                                            size.center(Offset.zero),
                                      ),
                                      ExcludeSemantics(
                                        child: Container(
                                          width: 72,
                                          height: 72,
                                          alignment: Alignment.center,
                                          decoration: const BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: AppPalette.tealElectric,
                                          ),
                                          child: icon,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 20),
                            DecoratedBox(
                              decoration: BoxDecoration(
                                color: light
                                    ? AppPalette.drawerTileTeal
                                    : accent.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                child: Text(
                                  'COMING SOON',
                                  style: _type(
                                    accent,
                                    12,
                                    15,
                                    FontWeight.w800,
                                    1,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Semantics(
                              header: true,
                              child: Text(
                                headline,
                                style: _type(
                                  ink,
                                  28,
                                  34,
                                  FontWeight.w800,
                                  -0.7,
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(body, style: _type(muted, 15, 22)),
                            if (features.isNotEmpty) ...[
                              const SizedBox(height: 14),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (final label in features)
                                    DecoratedBox(
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(14),
                                        border: Border.all(color: outline),
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 13,
                                          vertical: 7,
                                        ),
                                        child: Text(
                                          label,
                                          style: _type(
                                            ink,
                                            13,
                                            16,
                                            FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ],
                            const Spacer(),
                            const SizedBox(height: 24),
                            SizedBox(width: double.infinity, child: action),
                            if (note != null) ...[
                              const SizedBox(height: 8),
                              Align(
                                alignment: Alignment.center,
                                child: Semantics(
                                  liveRegion: true,
                                  child: Text(
                                    note,
                                    textAlign: TextAlign.center,
                                    style: _type(muted, 13, 16),
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(height: 24),
                          ],
                        ),
                      ),
                    ),
                    const ShellBottomInsetSliver(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

TextStyle _type(
  Color color,
  double size,
  double lineHeight, [
  FontWeight weight = FontWeight.w400,
  double spacing = 0,
]) => TextStyle(
  fontFamily: AppFonts.body,
  fontSize: size,
  height: lineHeight / size,
  fontWeight: weight,
  letterSpacing: spacing,
  color: color,
);

class _BackChevron extends CustomPainter {
  const _BackChevron(this.color, this.direction);

  final Color color;
  final TextDirection direction;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(direction == TextDirection.ltr ? 22 / 24 : -22 / 24, 22 / 24);
    canvas.drawPath(
      Path()
        ..moveTo(3, -6)
        ..lineTo(-3, 0)
        ..lineTo(3, 6),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_BackChevron oldDelegate) =>
      oldDelegate.color != color || oldDelegate.direction != direction;
}
