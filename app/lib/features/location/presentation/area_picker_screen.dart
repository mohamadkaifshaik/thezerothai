import 'dart:math' as math;

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/app_exception.dart';
import '../../../core/router/page_below.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/layout/tablet_modal.dart';
import '../../../core/widgets/states/app_error_view.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../shared/widgets/primitives/feedback/app_loading_view.dart';
import '../../../shared/widgets/primitives/inputs/app_search_box.dart';
import '../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../auth/presentation/widgets/auth_gate.dart';
import '../data/location_repository.dart';
import '../domain/area_search.dart';
import '../domain/location_copy.dart';
import '../domain/location_models.dart';
import 'bloc/area_picker_cubit.dart';
import 'widgets/area_picture.dart';

/// `/area-picker` (a modal on the root navigator): full screen on a phone, a
/// card in the middle from 600 dp. It pops the chosen [AreaRef], null when
/// dismissed; `extra` is the area in use now, ticked from the start.
class AreaPickerPage extends Page<AreaRef> {
  const AreaPickerPage({super.key, this.chosen});

  AreaPickerPage.of(GoRouterState state)
    : this(
        key: state.pageKey,
        chosen: switch (state.extra) {
          final AreaRef area => area,
          _ => null,
        },
      );

  final AreaRef? chosen;

  @override
  Route<AreaRef> createRoute(BuildContext context) => DialogRoute<AreaRef>(
    context: context,
    settings: this,
    barrierDismissible: true,
    barrierLabel: 'Close',
    // [DialogPageFrame] adds the safe area (but on the tablet layout).
    useSafeArea: false,
    builder: (context) => DialogPageFrame(
      builder: (context, host) => AuthGate(
        child: _PickerDialog(chosen: chosen, host: host),
      ),
    ),
  );
}

class _PickerDialog extends StatelessWidget {
  const _PickerDialog({required this.chosen, required this.host});

  final AreaRef? chosen;
  final TabletModalHost? host;

  static const _card = Size(760, 600);

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final wide = size.width >= AppBreakpoints.mobile;
    final repository = context.read<LocationRepository?>();
    final picker = repository == null
        ? Column(
            children: [
              _header(context, wide: wide),
              const Expanded(
                child: AppEmptyView(title: kLocationPickerEmptyTitle),
              ),
            ],
          )
        : BlocProvider(
            create: (_) =>
                AreaPickerCubit(repository: repository, chosen: chosen)
                  ..load()
                  ..loadCounts(),
            child: _Picker(wide: wide),
          );
    if (!wide) return Dialog.fullscreen(child: SafeArea(child: picker));
    return Dialog(
      insetPadding:
          host?.dialogInsets(context, maxWidth: _card.width) ??
          const EdgeInsets.all(AppSpacing.lg),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: _card.width,
        height: math.min(size.height - 2 * AppSpacing.lg, _card.height),
        child: picker,
      ),
    );
  }
}

Widget _header(BuildContext context, {required bool wide}) => AppBackHeader(
  title: kLocationPickerTitle,
  namesRoute: true,
  backTooltip: wide ? 'Close' : 'Back',
  backIcon: wide ? Icons.close : null,
  onBack: () => context.pop(),
);

class _Picker extends StatelessWidget {
  const _Picker({required this.wide});

  final bool wide;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<AreaPickerCubit>();
    return BlocBuilder<AreaPickerCubit, AreaPickerState>(
      builder: (context, state) {
        final list = Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                14,
                AppSpacing.md,
                AppSpacing.sm,
              ),
              child: AppSearchBox(
                hint: kLocationSearchHint,
                onChanged: cubit.search,
              ),
            ),
            Expanded(child: _results(state, cubit)),
          ],
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _header(context, wide: wide),
            Expanded(
              child: wide
                  ? LayoutBuilder(
                      builder: (context, box) => Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: list),
                          if (state.chosen case final chosen?)
                            Padding(
                              padding: const EdgeInsetsDirectional.fromSTEB(
                                0,
                                14,
                                AppSpacing.md,
                                AppSpacing.md,
                              ),
                              child: SizedBox(
                                width: math.min(324, box.maxWidth * .42),
                                child: AreaPicture(
                                  name: chosen.name,
                                  height: double.infinity,
                                ),
                              ),
                            ),
                        ],
                      ),
                    )
                  : list,
            ),
            const Divider(height: 1),
            _footer(context, state.chosen),
          ],
        );
      },
    );
  }

  Widget _results(AreaPickerState state, AreaPickerCubit cubit) {
    switch (state.load) {
      case AreaPickerLoad.loading:
        return const AppLoadingView(label: 'Loading areas');
      case AreaPickerLoad.failed:
        return AppErrorView(
          error: state.error ?? const NetworkException("Couldn't load areas."),
          onRetry: cubit.load,
        );
      case AreaPickerLoad.ready:
        final groups = groupByCity(state.results, state.areas);
        if (groups.isEmpty) {
          return const AppEmptyView(
            icon: Icons.search_off,
            title: kLocationPickerEmptyTitle,
            subtitle: kLocationPickerEmptyBody,
          );
        }
        return Material(
          type: MaterialType.transparency,
          child: ListView.builder(
            itemCount: groups.length,
            itemBuilder: (context, i) =>
                _Group(group: groups[i], state: state, onChosen: cubit.choose),
          ),
        );
    }
  }

  Widget _footer(BuildContext context, AreaRef? chosen) {
    final use = AppPillButton(
      label: switch (chosen) {
        null => 'Use this area',
        AreaRef(type: AreaType.city, :final name) => 'Use all of $name',
        AreaRef(:final name) => 'Use $name',
      },
      onPressed: chosen == null ? null : () => context.pop(chosen),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.smd,
      ),
      child: wide
          ? Wrap(
              alignment: WrapAlignment.end,
              spacing: AppSpacing.smd,
              runSpacing: AppSpacing.sm,
              children: [
                AppPillButton(
                  label: 'Cancel',
                  variant: AppButtonVariant.outline,
                  onPressed: () => context.pop(),
                ),
                use,
              ],
            )
          : SizedBox(width: double.infinity, child: use),
    );
  }
}

/// A city: "All of" it, then its areas.
class _Group extends StatelessWidget {
  const _Group({
    required this.group,
    required this.state,
    required this.onChosen,
  });

  final AreaGroup group;
  final AreaPickerState state;
  final ValueChanged<AreaRef> onChosen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget row(AreaRef area, String label) => _AreaRow(
      label: label,
      plans: state.counts[area.id]?.label,
      chosen: state.chosen?.id == area.id,
      onTap: () => onChosen(area),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: 6,
          ),
          child: Semantics(
            header: true,
            child: Text(
              group.cityName,
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        if (group.city case final city?)
          row(city, locationAllOf(group.cityName)),
        for (final area in group.areas) row(area, area.name),
      ],
    );
  }
}

class _AreaRow extends StatelessWidget {
  const _AreaRow({
    required this.label,
    required this.plans,
    required this.chosen,
    required this.onTap,
  });

  final String label;
  final String? plans;
  final bool chosen;
  final VoidCallback onTap;

  /// Two lines, also before the second is known: a number that arrives late
  /// moves nothing.
  static const double _height = 58;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final muted = theme.colorScheme.onSurfaceVariant;
    return Semantics(
      button: true,
      selected: chosen,
      label: plans == null ? label : '$label, $plans',
      excludeSemantics: true,
      onTap: onTap,
      child: Ink(
        color: chosen ? colors.tealTint : null,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: _height),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              child: Row(
                spacing: AppSpacing.smd,
                children: [
                  Icon(
                    Icons.place_outlined,
                    size: AppIconSize.md,
                    color: chosen ? colors.accentText : muted,
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (plans case final plans?)
                          Text(
                            plans,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: muted,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (chosen)
                    Icon(
                      Icons.check,
                      size: AppIconSize.md,
                      color: colors.accentText,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
