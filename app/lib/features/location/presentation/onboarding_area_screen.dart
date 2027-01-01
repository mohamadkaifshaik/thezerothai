import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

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
import '../domain/location_copy.dart';
import '../domain/location_models.dart';
import 'bloc/area_picker_cubit.dart';
import 'bloc/location_settings_cubit.dart';
import 'location_error_messages.dart';
import 'widgets/area_row.dart';
import 'widgets/location_adult_tick.dart';
import 'widgets/location_notice.dart';
import 'widgets/location_settings_scope.dart';

/// Where the plans to show first are: a search and a few cities with about how
/// many plans each has. Nothing is chosen for the user: the button waits for a
/// tap. Plans by area are for adults, and the step says so before anyone picks:
/// the consent is asked for here, on the same page.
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
  bool adult = false;

  /// The button was pressed without the tick.
  bool tickMissing = false;

  /// The server asked for a consent the stored settings did not.
  bool askAgain = false;

  bool needsConsent(LocationSettingsCubit? cubit) =>
      askAgain || !(cubit?.state.consentValid ?? false);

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
      final asks = needsConsent(cubit);
      if (asks && !adult) {
        setState(() => tickMissing = true);
        return;
      }
      final result = await cubit.setArea(
        area,
        consent: asks
            ? const ConsentGrantData(
                copyVersion: kLocationConsentCopyVersion,
                adultConfirmed: true,
              )
            : null,
      );
      if (!mounted) return;
      if (result == SetAreaResult.ok) {
        await leave(AppRouter.plansPath);
      } else if (result == SetAreaResult.consentRequired) {
        setState(() {
          askAgain = true;
          adult = false;
          tickMissing = true;
        });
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
    final onboarding = context.read<OnboardingBloc?>()?.state;
    return StepPage(
      step: OnboardingStep.area,
      enabledFeatures: onboarding?.enabledFeatures,
      title: 'Where to?',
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
        children: [
          AppSearchBox(
            label: 'Search an area',
            hint: 'Search a city or area',
            onChanged: context.read<AreaPickerCubit>().search,
          ),
          const SizedBox(height: AppSpacing.sm),
          _list(context, state),
          if (needsConsent(context.watch<LocationSettingsCubit?>())) ...[
            const SizedBox(height: 14),
            _consent(context),
          ],
        ],
      ),
      below: Text(
        'Plans by area are for people aged 18 or older. Younger? Choose Skip '
        'and carry on.',
        style: Theme.of(context).textTheme.bodyMedium
            ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
    );
  }

  Widget _consent(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LocationAdultTick(
          ticked: adult,
          onTap: () {
            if (saving) return;
            setState(() {
              adult = !adult;
              tickMissing = false;
            });
          },
        ),
        if (tickMissing)
          Semantics(
            liveRegion: true,
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Tick this to see plans by area, or choose Skip.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
          ),
        const SizedBox(height: 10),
        Text(
          "We store the one area you pick, never your device's location. Only "
          'you see it.',
          style: theme.textTheme.bodyMedium,
        ),
        AppTextAction(
          label: kLocationReadNotice,
          tall: true,
          onPressed: () => showLocationNotice(context),
        ),
      ],
    );
  }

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
