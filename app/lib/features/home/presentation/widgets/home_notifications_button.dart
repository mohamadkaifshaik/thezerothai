import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/router/app_router.dart';
import '../../../../shared/widgets/primitives/buttons/app_round_action.dart';
import '../../../notifications/presentation/bloc/unread_badge_cubit.dart';

/// The Home header's Notifications bell: the shared 44 dp header action
/// ([AppRoundAction]) with the live unread badge from [UnreadBadgeCubit].
class HomeNotificationsButton extends StatelessWidget {
  const HomeNotificationsButton({super.key});

  @override
  Widget build(BuildContext context) {
    final unread = context.select<UnreadBadgeCubit?, int>(
      (cubit) => cubit?.state ?? 0,
    );
    return AppRoundAction(
      icon: DzIcons.bell,
      tooltip: unread > 0 ? 'Notifications ($unread unread)' : 'Notifications',
      badgeCount: unread,
      onPressed: () => context.push(AppRouter.notificationsPath),
    );
  }
}
