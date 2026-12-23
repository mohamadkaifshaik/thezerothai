import 'dart:math' as math;

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/app_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/states/app_error_view.dart';
import '../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../onboarding/domain/onboarding_steps.dart';
import '../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../onboarding/presentation/bloc/onboarding_event.dart';
import '../data/location_repository.dart';
import '../domain/area_search.dart';
import '../domain/location_models.dart';
import 'bloc/area_picker_cubit.dart';
import 'bloc/location_settings_cubit.dart';
import 'location_error_messages.dart';
import 'widgets/location_settings_scope.dart';
import '../../../core/widgets/states/app_tap_area.dart';

class OnboardingAreaScreen extends StatelessWidget {
  const OnboardingAreaScreen({super.key});

  @override
  Widget build(BuildContext context) => LocationSettingsScope(
    child: BlocProvider(
      create: (_) =>
          AreaPickerCubit(repository: context.read<LocationRepository>())
            ..load(),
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
  // Nothing is chosen for the user: the button waits for a tap on a
  // suggested city or a search result.
  AreaRef? selected;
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
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final ink = colors.onSurface;
    final muted = colors.onSurfaceVariant;
    final accent = colors.primary;
    final outline = colors.outline;
    final fieldFill = colors.surfaceContainerLowest;
    final actionFill = dark ? AppPalette.pearl : AppPalette.navy;
    final actionInk = dark ? AppPalette.navy : AppPalette.white;
    // The last sign-up step: "N of N", counting only the steps this
    // account's flags show (no photo step with `media` off).
    final step = onboardingStepPosition(
      OnboardingStep.area,
      enabledFeatures: context.read<OnboardingBloc?>()?.state.enabledFeatures,
    );
    final matches = state.results;
    final isBrowsing = state.query.trim().isEmpty;
    final suggested = suggestedCities(state.areas);
    final visible = isBrowsing
        ? (suggested.isEmpty ? matches.take(5) : suggested)
        : matches.take(30);
    final area = selected;
    final searchBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.field),
      borderSide: BorderSide(color: outline),
    );

    return Scaffold(
      backgroundColor: colors.surface,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          label: 'Step ${step.position} of ${step.total}',
                          child: Row(
                            spacing: 6,
                            children: [
                              for (var i = 0; i < step.total; i++)
                                Expanded(
                                  child: Container(
                                    height: 5,
                                    decoration: BoxDecoration(
                                      color: i < step.position
                                          ? AppPalette.teal
                                          : colors.outlineVariant,
                                      borderRadius: BorderRadius.circular(
                                        AppRadius.pill,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      ExcludeSemantics(
                        child: Text(
                          '${step.position} of ${step.total}',
                          style: _areaText(13, 16, FontWeight.w600, muted),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
                    children: [
                      Semantics(
                        header: true,
                        child: Text.rich(
                          TextSpan(
                            text: 'Plans happen ',
                            children: [
                              TextSpan(
                                text: 'nearby',
                                style: TextStyle(color: accent),
                              ),
                              const TextSpan(text: '.'),
                            ],
                          ),
                          style: AppTextStyles.dzHeadlineL(theme).copyWith(
                            fontVariations: const [
                              FontVariation('opsz', AppTypeTokens.opszText),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Choose an area to see public plans in it and around it.',
                        style: _areaText(15, 21, FontWeight.w400, muted),
                      ),
                      const SizedBox(height: 18),
                      _AreaMap(areaName: area?.name ?? 'Choose an area'),
                      const SizedBox(height: 18),
                      Text(
                        'Search an area',
                        style: _areaText(14, 17, FontWeight.w600, ink),
                      ),
                      const SizedBox(height: 6),
                      Semantics(
                        label: 'Search an area',
                        child: TextField(
                          onChanged: context.read<AreaPickerCubit>().search,
                          textInputAction: TextInputAction.search,
                          style: _areaText(16, 20, FontWeight.w400, ink),
                          decoration: InputDecoration(
                            isDense: true,
                            constraints: const BoxConstraints(minHeight: 54),
                            filled: true,
                            fillColor: fieldFill,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 15,
                              vertical: 17,
                            ),
                            border: searchBorder,
                            enabledBorder: searchBorder,
                            focusedBorder: searchBorder.copyWith(
                              borderSide: BorderSide(color: accent, width: 2),
                            ),
                            hintText: 'Neighbourhood or city',
                            hintStyle: _areaText(
                              16,
                              20,
                              FontWeight.w400,
                              muted,
                            ),
                            prefixIconConstraints: const BoxConstraints(
                              minWidth: 39,
                            ),
                            prefixIcon: Padding(
                              padding: const EdgeInsets.only(
                                left: 15,
                                right: 6,
                              ),
                              child: _AreaIcon.search(muted),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (state.load == AreaPickerLoad.loading)
                        const LinearProgressIndicator()
                      else if (state.error case final error?)
                        AppErrorView(
                          error: error,
                          onRetry: context.read<AreaPickerCubit>().load,
                        )
                      else if (matches.isEmpty)
                        Text(
                          'No areas found',
                          style: _areaText(14, 17, FontWeight.w400, muted),
                        )
                      else
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final entry in visible)
                              _AreaSuggestion(
                                name: entry.ref.name,
                                selected: area == entry.ref,
                                onPressed: saving
                                    ? null
                                    : () =>
                                          setState(() => selected = entry.ref),
                              ),
                          ],
                        ),
                      const SizedBox(height: 18),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: dark
                              ? colors.primaryContainer
                              : AppThread.highlight,
                          borderRadius: BorderRadius.circular(AppRadius.field),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _AreaIcon.shield(accent),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Dzeroth only uses the area you pick, never your exact location. Change it any time in Settings.',
                                  style: _areaText(
                                    13,
                                    19,
                                    FontWeight.w400,
                                    dark
                                        ? colors.onPrimaryContainer
                                        : AppPalette.text2,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 8,
                    children: [
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: actionFill,
                          foregroundColor: actionInk,
                          minimumSize: const Size(0, 54),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          visualDensity: VisualDensity.standard,
                          shape: const StadiumBorder(),
                          textStyle: _areaText(16, 20, FontWeight.w700),
                        ),
                        onPressed: area == null || saving
                            ? null
                            : () => save(area),
                        child: Text(
                          area == null
                              ? 'See plans'
                              : 'See plans in ${area.name}',
                          textAlign: TextAlign.center,
                        ),
                      ),
                      AppTapArea(
                        child: TextButton(
                          style: TextButton.styleFrom(
                            foregroundColor: muted,
                            minimumSize: const Size(0, 40),
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            visualDensity: VisualDensity.standard,
                            textStyle: _areaText(14, 17, FontWeight.w600),
                          ),
                          onPressed: saving
                              ? null
                              : () => leave(AppRouter.homePath),
                          child: const Text('Skip for now'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

TextStyle _areaText(
  double size,
  double line,
  FontWeight weight, [
  Color? color,
]) => TextStyle(
  fontFamily: AppFonts.body,
  fontVariations: const [FontVariation('opsz', AppTypeTokens.opszText)],
  fontSize: size,
  fontWeight: weight,
  height: line / size,
  leadingDistribution: TextLeadingDistribution.even,
  letterSpacing: 0,
  color: color,
);

class _AreaSuggestion extends StatelessWidget {
  const _AreaSuggestion({
    required this.name,
    required this.selected,
    required this.onPressed,
  });

  final String name;
  final bool selected;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final fill = selected ? colors.secondary : colors.surfaceContainerLowest;
    final ink = selected
        ? (colors.brightness == Brightness.light
              ? AppPalette.white
              : colors.onSecondary)
        : colors.onSurface;
    return Semantics(
      selected: selected,
      child: AppTapArea(
        child: OutlinedButton(
          style: OutlinedButton.styleFrom(
            foregroundColor: ink,
            backgroundColor: fill,
            disabledForegroundColor: ink,
            disabledBackgroundColor: fill,
            side: BorderSide(color: selected ? fill : colors.outline),
            minimumSize: const Size(0, 38),
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 6),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: VisualDensity.standard,
            shape: const StadiumBorder(),
            textStyle: _areaText(14, 17, FontWeight.w600),
          ),
          onPressed: onPressed,
          child: Text(name),
        ),
      ),
    );
  }
}

class _AreaMap extends StatelessWidget {
  const _AreaMap({required this.areaName});

  final String areaName;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Illustration of the chosen area: $areaName',
    image: true,
    excludeSemantics: true,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.cardSmall),
      child: SizedBox(
        height: 190,
        child: CustomPaint(
          painter: const _AreaIllustration(),
          child: Align(
            alignment: Alignment.bottomLeft,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: AppPalette.white,
                  borderRadius: BorderRadius.circular(AppRadius.tile),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  child: Text(
                    areaName,
                    style: _areaText(13, 16, FontWeight.w700, AppPalette.navy),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _AreaIcon extends StatelessWidget {
  const _AreaIcon.search(this.color) : isSearch = true;
  const _AreaIcon.shield(this.color) : isSearch = false;

  final Color color;
  final bool isSearch;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(isSearch ? 18 : 20),
    painter: _AreaIconPainter(color, isSearch),
  );
}

class _AreaIconPainter extends CustomPainter {
  const _AreaIconPainter(this.color, this.isSearch);

  final Color color;
  final bool isSearch;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    if (isSearch) {
      canvas.drawCircle(const Offset(11, 11), 7, paint);
      canvas.drawLine(const Offset(16.5, 16.5), const Offset(20, 20), paint);
    } else {
      canvas.drawPath(
        Path()
          ..moveTo(12, 3)
          ..lineTo(20, 6)
          ..lineTo(20, 12)
          ..cubicTo(20, 17, 16.5, 20, 12, 21)
          ..cubicTo(7.5, 20, 4, 17, 4, 12)
          ..lineTo(4, 6)
          ..close(),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_AreaIconPainter oldDelegate) =>
      color != oldDelegate.color || isSearch != oldDelegate.isSearch;
}

class _AreaIllustration extends CustomPainter {
  const _AreaIllustration();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 350, size.height / 190);
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 350, 190),
      Paint()..color = AppPalette.areaMapLand,
    );
    final road = Paint()
      ..color = AppPalette.white
      ..strokeWidth = 8;
    for (final (a, b) in const [
      (Offset(0, 60), Offset(350, 30)),
      (Offset(0, 140), Offset(350, 120)),
      (Offset(80, 0), Offset(110, 190)),
      (Offset(240, 0), Offset(210, 190)),
    ]) {
      canvas.drawLine(a, b, road);
    }
    canvas.drawPath(
      Path()
        ..moveTo(0, 100)
        ..cubicTo(80, 90, 120, 130, 200, 110)
        ..cubicTo(280, 90, 320, 70, 350, 80),
      Paint()
        ..color = AppPalette.areaMapWater
        ..style = PaintingStyle.stroke
        ..strokeWidth = 14,
    );
    const centre = Offset(175, 95);
    canvas.drawCircle(centre, 58, Paint()..color = AppPalette.areaMapSelection);
    final ring = Paint()
      ..color = AppPalette.tealText
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    for (var angle = 0.0; angle < math.pi * 2; angle += 11 / 58) {
      canvas.drawArc(
        Rect.fromCircle(center: centre, radius: 58),
        angle,
        math.min(6 / 58, math.pi * 2 - angle),
        false,
        ring,
      );
    }
    canvas.drawCircle(centre, 8, Paint()..color = ring.color);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_AreaIllustration oldDelegate) => false;
}
