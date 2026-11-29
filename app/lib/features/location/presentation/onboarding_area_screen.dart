import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_error_view.dart';
import '../data/location_repository.dart';
import '../domain/location_models.dart';
import 'bloc/area_picker_cubit.dart';
import 'bloc/location_settings_cubit.dart';
import 'location_error_messages.dart';
import 'widgets/location_settings_scope.dart';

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
  AreaRef? selected;
  bool saving = false;
  Future<void> save(AreaRef area) async {
    final cubit = context.read<LocationSettingsCubit>();
    setState(() => saving = true);
    try {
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
        context.go(AppRouter.plansPath);
      } else if (cubit.state.error case final error?) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(locationErrorMessage(error))));
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AreaPickerCubit>().state;
    final theme = Theme.of(context);
    final matches = state.results;
    final area =
        selected ??
        (state.query.isEmpty
            ? matches.where((e) => e.ref.type == AreaType.area).firstOrNull?.ref
            : null);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      for (var i = 0; i < 3; i++)
                        Expanded(
                          child: Container(
                            height: 5,
                            margin: const EdgeInsets.only(right: 6),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primary,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ),
                      const Text('3 of 3'),
                    ],
                  ),
                  Expanded(
                    child: ListView(
                      children: [
                        const SizedBox(height: 20),
                        Text.rich(
                          TextSpan(
                            text: 'Plans happen ',
                            children: [
                              TextSpan(
                                text: 'nearby.',
                                style: TextStyle(
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                            ],
                          ),
                          style: theme.textTheme.headlineMedium?.copyWith(
                            fontSize: 30,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Choose an area to see public plans in it and around it.',
                        ),
                        const SizedBox(height: 22),
                        Semantics(
                          label: 'Illustration of the chosen area',
                          image: true,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(20),
                            child: SizedBox(
                              height: 190,
                              child: CustomPaint(
                                painter: const _AreaIllustration(),
                                child: Align(
                                  alignment: Alignment.bottomLeft,
                                  child: Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: Chip(
                                      label: Text(
                                        area?.name ?? 'Choose an area',
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        Text(
                          'Search an area',
                          style: theme.textTheme.labelLarge,
                        ),
                        const SizedBox(height: 6),
                        Semantics(
                          label: 'Search an area',
                          child: TextField(
                            onChanged: context.read<AreaPickerCubit>().search,
                            decoration: const InputDecoration(
                              hintText: 'Neighbourhood or city',
                              prefixIcon: Icon(Icons.search),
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
                          const Text('No areas found')
                        else
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              for (final entry in matches.take(
                                state.query.isEmpty ? 5 : 30,
                              ))
                                ChoiceChip(
                                  showCheckmark: false,
                                  selectedColor: theme.colorScheme.onSurface,
                                  labelStyle: TextStyle(
                                    color: area == entry.ref
                                        ? theme.colorScheme.surface
                                        : theme.colorScheme.onSurface,
                                  ),
                                  label: Text(entry.ref.name),
                                  selected: area == entry.ref,
                                  onSelected: saving
                                      ? null
                                      : (_) => setState(
                                          () => selected = entry.ref,
                                        ),
                                ),
                            ],
                          ),
                        const SizedBox(height: 22),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primary.withValues(
                              alpha: 0.10,
                            ),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: const Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.shield_outlined, size: 18),
                              SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Dzeroth only uses the area you pick, never your exact location. Change it any time in Settings.',
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  FilledButton(
                    onPressed: area == null || saving ? null : () => save(area),
                    child: Text(
                      area == null ? 'See plans' : 'See plans in ${area.name}',
                    ),
                  ),
                  TextButton(
                    onPressed: saving
                        ? null
                        : () => context.go(AppRouter.homePath),
                    child: const Text('Skip for now'),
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
    for (var angle = 0.0; angle < 6.28; angle += 11 / 58) {
      canvas.drawArc(
        Rect.fromCircle(center: centre, radius: 58),
        angle,
        6 / 58,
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
