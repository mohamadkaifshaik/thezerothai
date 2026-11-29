import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/shell_bottom_inset_sliver.dart';
import '../../../shared/widgets/primitives/app_back_header.dart';
import '../../../shared/widgets/primitives/app_coming_soon_view.dart';
import '../../../shared/widgets/primitives/app_main_column.dart';
import '../../../shared/widgets/primitives/app_pill_button.dart';
import '../../../shared/widgets/primitives/app_rings.dart';

/// Calls (`/calls`, a shell of plan W8): says calls are coming soon. No RPC,
/// no repository, no permission and no calling package; the one button is
/// off.
class CallsScreen extends StatelessWidget {
  const CallsScreen({super.key});

  static const title = 'Calls';

  @override
  Widget build(BuildContext context) {
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    return AppMainColumn(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppBackHeader(
            title: title,
            verticalPadding: phone ? 14 : AppSpacing.sm,
            subtitle: phone ? null : 'Voice · Video',
            onBack: () => context.canPop()
                ? context.pop()
                : context.go(AppRouter.homePath),
          ),
          Expanded(
            child: SafeArea(
              // The footer stays clear of the floating bar in the initial
              // viewport, including when the page fills the available height.
              top: false,
              left: false,
              right: false,
              child: phone
                  ? const _MobileCalls()
                  : const AppComingSoonView(
                      icon: Icons.call_outlined,
                      eyebrow: 'Coming soon',
                      headline: 'Calls are',
                      accent: 'coming',
                      body: "Voice and video calls with people you've met on a plan.",
                      action: AppPillButton(
                        label: 'Not available yet',
                        onPressed: null,
                        size: AppButtonSize.large,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MobileCalls extends StatelessWidget {
  const _MobileCalls();

  static const _unavailable = AppPillButton(
    label: 'Not available yet',
    onPressed: null,
    size: AppButtonSize.large,
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final accent = context.appColors.accentText;
    return CustomScrollView(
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
                    height: 220,
                    width: double.infinity,
                    child: ColoredBox(
                      color: theme.brightness == Brightness.dark
                          ? AppPalette.navyDeep
                          : AppPalette.navy,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          AppRings(
                            rings: const [(100, 0.4), (180, 0.2), (270, 0.1)],
                            color: AppPalette.tealElectric,
                            centre: (size) => size.center(Offset.zero),
                          ),
                          const SizedBox.square(
                            dimension: 72,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: AppPalette.tealElectric,
                              ),
                              child: Icon(
                                Icons.call_outlined,
                                size: 32,
                                color: AppPalette.navy,
                              ),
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
                    color: theme.brightness == Brightness.light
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
                      style: AppTextStyles.dzMeta(theme).copyWith(
                        color: accent,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Semantics(
                  header: true,
                  child: Text(
                    'Calls are on the way.',
                    style: TextStyle(
                      fontFamily: AppFonts.body,
                      color: colors.onSurface,
                      fontSize: 28,
                      height: 34 / 28,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.7,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Voice and video with the people you make plans with, right inside Dzeroth.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontSize: 15,
                    height: 22 / 15,
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final label in const ['Voice', 'Video'])
                      DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: colors.outline, width: 1.5),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          child: Text(
                            label,
                            style: AppTextStyles.dzMeta(theme).copyWith(
                              color: colors.onSurface,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const Spacer(),
                const SizedBox(height: 24),
                const SizedBox(width: double.infinity, child: _unavailable),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
        const ShellBottomInsetSliver(),
      ],
    );
  }
}
