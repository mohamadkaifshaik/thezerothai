import 'dart:async';
import 'dart:ui' show SemanticsRole;

import 'package:material_ui/material_ui.dart';

import '../../../../../core/icons/dz_icons.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../../../shared/widgets/primitives/display/app_chip.dart';
import '../../../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../../../../shared/widgets/primitives/overlays/sheet_option_row.dart';
import '../../../domain/plan_day.dart';
import '../../bloc/beacons_cubit.dart';
import '../../bloc/beacons_state.dart';
import 'plans_activity_filter.dart';

/// What the place list calls an audience.
String plansPlaceName(BeaconsAudience audience) =>
    audience.isPublic ? 'All public plans' : audience.name;

/// The two rows over the Plans list: whose plans and when, then what kind.
/// They stay on every state of the list, so one with nothing in it is a tap
/// from another day.
class PlansFilters extends StatelessWidget {
  const PlansFilters({
    super.key,
    required this.state,
    required this.cubit,
    this.onChooseArea,
  });

  final BeaconsState state;
  final BeaconsCubit cubit;

  /// Opens the area setting; null while location is off for the viewer.
  final VoidCallback? onChooseArea;

  Future<void> _choosePlace(BuildContext context, BuildContext anchor) async {
    final picked = await showAppSheet<_Place>(
      context: context,
      material: const MaterialSheetOptions(
        showDragHandle: true,
        isScrollControlled: true,
      ),
      onTablet: AppSheetOnTablet.menu,
      anchor: anchor,
      builder: (_) => _PlaceSheet(state: state, area: onChooseArea != null),
    );
    switch (picked) {
      case null:
        return;
      case _Place(:final audience?):
        if (!cubit.isClosed) unawaited(cubit.select(audience));
      case _:
        onChooseArea?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final place = state.selected;
    // Whose plans these are is said even with nothing to choose.
    final choice = state.audiences.length > 1 || onChooseArea != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppFilterPillRow(
          label: 'Where and when',
          pills: [
            Builder(
              builder: (anchor) => AppFilterPill(
                // The pin says "near".
                label: place.areaName ?? plansPlaceName(place),
                semanticsLabel:
                    'Whose plans: ${plansPlaceName(place)}'
                    '${choice ? '. Change' : ''}',
                icon: place.isNearby
                    ? DzIcons.mapPin
                    : place.isPublic
                    ? DzIcons.globe
                    : DzIcons.people,
                opens: choice,
                selected: true,
                onPressed: choice
                    ? () => _choosePlace(context, anchor)
                    : () => cubit.select(place),
              ),
            ),
            for (final day in PlanDay.values)
              if (day != PlanDay.any)
                AppFilterPill(
                  label: day.label,
                  selected: day == state.day,
                  // The chosen day again: every day.
                  onPressed: () =>
                      cubit.selectDay(day == state.day ? PlanDay.any : day),
                ),
          ],
        ),
        PlansActivityFilter(
          selected: state.activity,
          onSelected: cubit.selectActivity,
        ),
      ],
    );
  }
}

/// A row of the place list: an audience, or the way to another area.
class _Place {
  const _Place([this.audience]);

  final BeaconsAudience? audience;
}

class _PlaceSheet extends StatelessWidget {
  const _PlaceSheet({required this.state, required this.area});

  final BeaconsState state;
  final bool area;

  @override
  Widget build(BuildContext context) {
    final near = state.audiences.any((a) => a.isNearby);
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .75,
        ),
        child: Semantics(
          role: SemanticsRole.menu,
          explicitChildNodes: true,
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                child: Semantics(
                  header: true,
                  child: Text(
                    'Whose plans',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
              ),
              for (final a in state.audiences)
                SheetOptionRow(
                  icon: a.isNearby
                      ? DzIcons.mapPin
                      : a.isPublic
                      ? DzIcons.globe
                      : DzIcons.people,
                  label: plansPlaceName(a),
                  selected: a == state.selected,
                  role: SemanticsRole.menuItem,
                  onTap: () => Navigator.of(context).pop(_Place(a)),
                ),
              if (area)
                SheetOptionRow(
                  icon: DzIcons.mapPin,
                  label: near ? 'Change your area' : 'Choose an area',
                  role: SemanticsRole.menuItem,
                  onTap: () => Navigator.of(context).pop(const _Place()),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
