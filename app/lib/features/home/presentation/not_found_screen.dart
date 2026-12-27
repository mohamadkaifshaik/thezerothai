import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/feature_flags/feature_flags.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/display/app_seats.dart';
import '../../beacons/data/beacons_repository.dart';
import '../../beacons/domain/beacons_feature_flag.dart';
import '../../beacons/presentation/bloc/nearby_plans_cubit.dart';
import '../../beacons/presentation/widgets/cards/beacon_row.dart';
import '../../location/domain/location_feature_flag.dart';
import '../../search/domain/search_routes.dart';
import '../../search/presentation/widgets/search/app_search_field.dart';

/// Plans the page offers, at most.
const kNotFoundPlans = 2;

/// What the router shows for a URL that matches no route (a mistyped link, an
/// old link to a page that moved). It replaces go_router's default error page,
/// which printed the raw `GoException` text to the person.
///
/// It keeps people moving: a search, the next plans near them and Home, which
/// stays the main action (the router sends a signed-out visitor from there to
/// the welcome page). The search and the plans need their features, so a
/// visitor who is signed out sees neither and nothing is loaded for them. The
/// plans are an extra: with no area, none nearby or a failure they are left
/// out without a word.
///
/// Every way out replaces the page (`go`): go_router cannot stack a page on
/// top of its error page.
class NotFoundScreen extends StatefulWidget {
  const NotFoundScreen({super.key});

  static const title = "This page doesn't exist";
  static const body =
      'The link may be broken, or the page may have been removed.';

  @override
  State<NotFoundScreen> createState() => _NotFoundScreenState();
}

class _NotFoundScreenState extends State<NotFoundScreen> {
  static const double _wide = 1040;
  static const double _plansWidth = 400;
  static const double _aloneWidth = 480;

  NearbyPlansCubit? _plans;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_plans == null &&
        featureEnabledSnapshot(context, kFeatureBeacons) &&
        featureEnabledSnapshot(context, kFeatureLocation)) {
      final repository = context.read<BeaconsRepository?>();
      if (repository == null) return;
      _plans = NearbyPlansCubit(repository: repository);
      unawaited(_plans!.load());
    }
  }

  @override
  void dispose() {
    unawaited(_plans?.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Flags that arrive after the page (a cold start on a wrong link).
    isFeatureEnabled(context, kFeatureBeacons);
    isFeatureEnabled(context, kFeatureLocation);
    final cubit = _plans;
    if (cubit == null) return _page(context, const []);
    return BlocBuilder<NearbyPlansCubit, NearbyPlansState>(
      bloc: cubit,
      builder: (context, state) => _page(context, [
        if (state.load == NearbyLoad.ready)
          for (final plan in state.items.take(kNotFoundPlans))
            BeaconRow(
              key: ValueKey(plan.view.beacon.beaconId),
              view: plan.view,
              proximity: plan.proximity,
              margin: EdgeInsets.zero,
              onTap: () =>
                  context.go(AppRouter.planPath(plan.view.beacon.beaconId)),
              onJoined: () => unawaited(cubit.load()),
            ),
      ]),
    );
  }

  Widget _page(BuildContext context, List<Widget> plans) {
    final width = MediaQuery.sizeOf(context).width;
    final phone = width < AppBreakpoints.mobile;
    final home = AppPillButton(
      label: 'Go to Home',
      size: AppButtonSize.large,
      onPressed: () => context.go(AppRouter.homePath),
    );
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _FourOhFour(height: phone ? 88 : 132),
        const SizedBox(height: 14),
        Semantics(
          header: true,
          child: Text(
            NotFoundScreen.title,
            style: Theme.of(context).textTheme.displaySmall,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          NotFoundScreen.body,
          style: Theme.of(context).textTheme.bodyLarge
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 20),
        // Draws nothing without `search`.
        AppSearchField(
          hintText: 'Search people, plans and posts',
          onSubmitted: (context, query) =>
              context.go(searchResultsLocation(query)),
          onPersonSelected: (context, person) =>
              context.go(AppRouter.profilePath(person.user.handle)),
        ),
      ],
    );
    final nearby = plans.isEmpty
        ? null
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              Semantics(
                header: true,
                child: Text(
                  'Happening nearby',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              ...plans,
            ],
          );
    return Scaffold(
      body: SafeArea(
        child: phone
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.md,
                        40,
                        AppSpacing.md,
                        AppSpacing.md,
                      ),
                      children: [
                        words,
                        if (nearby != null) ...[
                          const SizedBox(height: AppSpacing.lg),
                          nearby,
                        ],
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      AppSpacing.sm,
                      AppSpacing.md,
                      AppSpacing.md,
                    ),
                    child: home,
                  ),
                ],
              )
            : Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: nearby == null ? _aloneWidth : _wide,
                    ),
                    child: Row(
                      spacing: 56,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 20,
                            children: [words, home],
                          ),
                        ),
                        if (nearby != null)
                          SizedBox(
                            width: math.min(_plansWidth, width * .43),
                            child: nearby,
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

/// "404" with an open seat for the nought. The title under it says the same
/// in words, so it is only a picture.
class _FourOhFour extends StatelessWidget {
  const _FourOhFour({required this.height});

  final double height;

  @override
  Widget build(BuildContext context) {
    final four = Text(
      '4',
      textScaler: TextScaler.noScaling,
      style: Theme.of(context).textTheme.displaySmall
          ?.copyWith(fontSize: height, height: 1, letterSpacing: 0),
    );
    return ExcludeSemantics(
      // Smaller where the plans beside it leave less room.
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerStart,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: height * .07,
          children: [
            four,
            SizedBox.square(
              dimension: height * .75,
              child: CustomPaint(
                painter: DashedRingPainter(
                  color: context.appColors.accentText,
                  stroke: height * .07,
                  dash: height * .2,
                ),
              ),
            ),
            four,
          ],
        ),
      ),
    );
  }
}
