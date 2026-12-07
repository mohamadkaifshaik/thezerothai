import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../notifications/presentation/bloc/unread_badge_cubit.dart';

/// The Home top bar's Notifications bell control (replaces the removed
/// Manage pinned button): a round 44 dp disc inside a 48 dp hit area with a
/// live unread badge from [UnreadBadgeCubit].
class HomeNotificationsButton extends StatelessWidget {
  const HomeNotificationsButton({super.key, this.referenceStyle = false});

  final bool referenceStyle;

  static const double diameter = 44;

  @override
  Widget build(BuildContext context) {
    const hit = Size.square(AppSpacing.minTapTarget);
    final theme = Theme.of(context);
    final disc = theme.brightness == Brightness.light;
    final unread = context.select<UnreadBadgeCubit?, int>(
      (cubit) => cubit?.state ?? 0,
    );
    final label = unread > 0
        ? 'Notifications ($unread unread)'
        : 'Notifications';

    return SizedBox.fromSize(
      size: hit,
      child: Center(
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: disc && referenceStyle
                ? const [
                    BoxShadow(
                      color: AppPalette.pinnedTabButtonShadow,
                      blurRadius: 4,
                      offset: Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              IconButton(
                tooltip: label,
                icon: DzIcon(
                  DzIcons.bell,
                  size: AppIconSize.md,
                  color: disc ? AppPalette.navy : theme.colorScheme.onSurface,
                ),
                onPressed: () => context.push(AppRouter.notificationsPath),
                style: IconButton.styleFrom(
                  fixedSize: const Size.square(diameter),
                  minimumSize: const Size.square(diameter),
                  padding: EdgeInsets.zero,
                  tapTargetSize: MaterialTapTargetSize.padded,
                  shape: const CircleBorder(),
                  backgroundColor: disc ? AppPalette.white : null,
                  foregroundColor: disc ? AppPalette.navy : null,
                ),
              ),
              if (unread > 0)
                PositionedDirectional(
                  top: 6,
                  end: 6,
                  child: IgnorePointer(
                    child: Container(
                      constraints: const BoxConstraints(
                        minWidth: 16,
                        minHeight: 16,
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.error,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        unread > 99 ? '99+' : '$unread',
                        style: AppTextStyles.dzBadge(theme).copyWith(
                          color: theme.colorScheme.onError,
                          fontSize: 10,
                          height: 1.1,
                        ),
                      ),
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
