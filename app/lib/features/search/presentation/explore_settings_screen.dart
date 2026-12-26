import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/icons/dz_icons.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../shared/widgets/primitives/layout/app_main_column.dart';
import '../../../shared/widgets/primitives/layout/settings_group.dart';
import '../../location/domain/location_copy.dart';
import '../../location/domain/location_models.dart';
import '../../location/presentation/bloc/location_settings_cubit.dart';
import '../../location/presentation/widgets/area_map.dart';
import '../../location/presentation/widgets/location_settings_scope.dart';

/// `/explore/settings`: the one setting of Explore, the viewer's area, with
/// what follows it and what does not. The search bar of Explore opens it
/// while `location` is on.
class ExploreSettingsScreen extends StatelessWidget {
  const ExploreSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: AppMainColumn(
          child: Column(
            children: [
              AppBackHeader(
                title: kExploreSettingsTitle,
                titleMaxLines: null,
                onBack: () => context.canPop()
                    ? context.pop()
                    : context.go(AppRouter.explorePath),
              ),
              Expanded(
                child: LocationSettingsScope(child: Builder(builder: _body)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body(BuildContext context) {
    final area = context.select<LocationSettingsCubit?, AreaRef?>(
      (cubit) => cubit?.state.area,
    );
    final theme = Theme.of(context);
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    return ListView(
      padding: EdgeInsets.only(
        top: AppSpacing.md,
        bottom: AppSpacing.md + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        if (area != null) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: AreaMap(name: area.name, height: phone ? 170 : 210),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        SettingsGroup(
          rows: [
            SettingsRow(
              icon: DzIcons.mapPin,
              title: kExploreSettingsAreaRow,
              subtitle: 'Used for plans in Explore and Plans',
              value: Text(area?.name ?? kLocationNotSet),
              onTap: () => context.push(AppRouter.locationSettingsPath),
            ),
          ],
        ),
        SettingsGroup(
          rows: const [
            SettingsRow(
              icon: DzIcons.check,
              title: 'Plans near you follow this area',
            ),
            SettingsRow(
              icon: DzIcons.close,
              title: "Trends and photos don't",
              subtitle: 'They are not picked by place',
            ),
            SettingsRow(
              icon: DzIcons.close,
              title: "Rankings don't",
              subtitle: 'You choose a city there',
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Text(
            'We only use the area you pick, never your exact location.',
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: AppFontSize.small,
              height: 18 / 13,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}
