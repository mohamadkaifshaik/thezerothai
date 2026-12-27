import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/icons/dz_icons.dart';
import '../../../core/icons/dz_icon.dart';
import '../../../shared/widgets/primitives/buttons/app_text_action.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/states/app_error_view.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../shared/widgets/primitives/inputs/app_search_box.dart';
import '../../onboarding/domain/onboarding_steps.dart';
import '../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../onboarding/presentation/bloc/onboarding_event.dart';
import '../../onboarding/presentation/widgets/step_page.dart';
import '../data/location_repository.dart';
import '../domain/area_search.dart';
import '../domain/location_models.dart';
import 'bloc/area_picker_cubit.dart';
import 'bloc/location_settings_cubit.dart';
import 'location_error_messages.dart';
import 'widgets/area_map.dart';
import 'widgets/area_row.dart';
import 'widgets/location_settings_scope.dart';

/// Where the plans to show first are: a map, a search and a few cities with
/// about how many plans each has. Nothing is chosen for the user: the button
/// waits for a tap.
class OnboardingAreaScreen extends StatelessWidget {
  const OnboardingAreaScreen({super.key});

  @override
  Widget build(BuildContext context) => LocationSettingsScope(
    child: BlocProvider(
      create: (_) =>
          AreaPickerCubit(repository: context.read<LocationRepository>())
            ..load()
            ..loadCounts(),
      child: const _AreaStep(),
    ),
  );
}

class _AreaStep extends StatefulWidget {
  const _AreaStep();
  @override
  State<_AreaStep> createState() => _AreaStepState();
}

class _AreaStepState extends State<_AreaStep> {
  bool saving = false;

  /// The step is done (saved or skipped): it is not shown again, even after a
  /// restart, and then [path] opens. A step resumed after a restart is held by
  /// the router until the bloc has cleared it, so that is awaited first.
  Future<void> leave(String path) async {
    final bloc = context.read<OnboardingBloc?>();
    if (bloc != null) {
      final pending = bloc.state.areaStepPending;
      bloc.add(const OnboardingAreaStepFinished());
      if (pending) {
        await bloc.stream
            .firstWhere((s) => !s.areaStepPending)
            .timeout(const Duration(seconds: 2), onTimeout: () => bloc.state);
      }
    }
    if (mounted) context.go(path);
  }

  void showError(AppException? error) {
    if (error == null) return;
    showAppSnack(context, locationErrorMessage(error));
  }

  Future<void> save(AreaRef area) async {
    final cubit = context.read<LocationSettingsCubit>();
    setState(() => saving = true);
    try {
      // Whether a consent is needed, and which copy version it carries, come
      // from the stored settings: never decide before they have loaded.
      if (cubit.state.data == null) await cubit.load();
      if (!mounted) return;
      if (cubit.state.data == null) {
        showError(cubit.state.error);
        return;
      }
      ConsentGrantData? consent;
      if (!cubit.state.consentValid) {
        consent = await context.push<ConsentGrantData>(
          AppRouter.locationConsentPath,
        );
        if (!mounted || consent == null) return;
      }
      var result = await cubit.setArea(area, consent: consent);
      if (!mounted) return;
      if (result == SetAreaResult.consentRequired) {
        consent = await context.push<ConsentGrantData>(
          AppRouter.locationConsentPath,
        );
        if (!mounted || consent == null) return;
        result = await cubit.setArea(area, consent: consent);
      }
      if (!mounted) return;
      if (result == SetAreaResult.ok) {
        await leave(AppRouter.plansPath);
      } else {
        showError(cubit.state.error);
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AreaPickerCubit>().state;
    final area = state.chosen;
    // Side by side once the card has room for both.
    final beside = MediaQuery.sizeOf(context).width >= AppBreakpoints.expanded;
    final places = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSearchBox(
          label: 'Search an area',
          hint: 'Search an area',
          onChanged: context.read<AreaPickerCubit>().search,
        ),
        const SizedBox(height: AppSpacing.sm),
        _list(context, state),
      ],
    );
    final onboarding = context.read<OnboardingBloc?>()?.state;
    return StepPage(
      step: OnboardingStep.area,
      enabledFeatures: onboarding?.enabledFeatures,
      title: 'Plans happen close by',
      message: 'Choose an area to see public plans in and around it.',
      width: beside ? 840 : 560,
      topAction: AppTextAction(
        label: 'Skip',
        onPressed: saving ? null : () => leave(AppRouter.homePath),
      ),
      action: AppPillButton(
        // The communities step comes first where it is on, and ends on Home.
        label: switch ((area?.name, onboarding?.communitiesStepPending)) {
          (final name?, true) => 'Use $name',
          (null, true) => 'Use this area',
          (final name?, _) => 'See plans in $name',
          _ => 'See plans',
        },
        size: AppButtonSize.large,
        busy: saving,
        onPressed: area == null || saving ? null : () => save(area),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          if (beside)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 20,
              children: [
                Expanded(child: _map(area, 328)),
                SizedBox(width: 350, child: places),
              ],
            )
          else ...[
            _map(area, 150),
            places,
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 10,
            children: [
              DzIcon(
                DzIcons.lock,
                size: 18,
                color: context.appColors.accentText,
              ),
              Expanded(
                child: Text(
                  'We only use the area you pick, never your exact location. '
                  'Change it any time in Settings.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _map(AreaRef? area, double height) =>
      AreaMap(name: area?.name ?? 'Choose an area', height: height);

  /// The cities to begin with, or what the search found.
  Widget _list(BuildContext context, AreaPickerState state) {
    if (state.load == AreaPickerLoad.loading) {
      return const LinearProgressIndicator();
    }
    if (state.error case final error?) {
      return AppErrorView(
        error: error,
        onRetry: context.read<AreaPickerCubit>().load,
      );
    }
    final matches = state.results;
    if (matches.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.smd),
        child: Text(
          'No areas found',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      );
    }
    final suggested = suggestedCities(state.areas);
    final shown = state.query.trim().isNotEmpty
        ? matches.take(_found)
        : suggested.isEmpty
        ? matches.take(_first)
        : suggested.take(_first);
    return Material(
      type: MaterialType.transparency,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          for (final entry in shown)
            AreaRow(
              card: true,
              label: entry.ref.name,
              plans: state.counts[entry.ref.id]?.label,
              chosen: state.chosen == entry.ref,
              onTap: saving
                  ? null
                  : () => context.read<AreaPickerCubit>().choose(entry.ref),
            ),
        ],
      ),
    );
  }

  static const int _first = 5;
  static const int _found = 30;
}
