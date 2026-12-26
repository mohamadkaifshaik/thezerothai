import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../shared/widgets/primitives/overlays/app_alert_confirm.dart';
import '../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../domain/featured_cities.dart';
import '../domain/ranking_models.dart';
import '../../../shared/widgets/primitives/display/app_chip.dart';
import 'bloc/rankings_cubit.dart';
import 'rankings_error_messages.dart';

/// Joins the boards of the city the viewer's area is in after asking, or
/// lets them choose one.
Future<void> joinRankings(BuildContext context, ViewerRank viewer) =>
    viewer.suggestedCityId.isEmpty
    ? showRankingRegionSheet(context, viewer)
    : _changeRegion(
        context,
        viewer,
        cityId: viewer.suggestedCityId,
        cityName: viewer.suggestedCityName,
      );

/// Asks before any join, city change or leave, so the user sees what
/// becomes public and how the cooldown works. Then runs the write and
/// shows any error as a snack bar.
Future<void> _changeRegion(
  BuildContext context,
  ViewerRank viewer, {
  String? cityId,
  String cityName = '',
}) async {
  final cubit = context.read<RankingsCubit>();
  final now = DateTime.now();
  final leaving = cityId == null;
  final sameCity = !leaving && viewer.geoCode == cityId;
  if (viewer.optedIn && sameCity) return;
  final moving = !leaving && viewer.geoCode.isNotEmpty && !sameCity;
  if (moving && !viewer.canChangeCity(now)) {
    showAppSnack(context, cooldownMessage(viewer.geoCooldownUntil));
    return;
  }
  final inGrace = viewer.graceUntil != null && viewer.graceUntil!.isAfter(now);
  final String title;
  final String message;
  final String confirm;
  if (leaving) {
    title = 'Leave public rankings?';
    message =
        "You'll be removed from every board right away. You can rejoin "
        '${viewer.regionLabel.isEmpty ? 'the same city' : viewer.regionLabel} '
        'at any time${viewer.geoCooldownUntil != null && viewer.geoCooldownUntil!.isAfter(now) ? '. ${cooldownMessage(viewer.geoCooldownUntil)}' : '.'}';
    confirm = 'Leave';
  } else if (viewer.optedIn) {
    title = 'Move to $cityName?';
    message =
        'Points you earned in ${viewer.regionLabel} stay there. '
        'You start on the $cityName boards from today. '
        '${inGrace ? 'This is your free correction. ' : ''}'
        'After this, you can change your city again in 30 days.';
    confirm = 'Move';
  } else {
    title = 'Show you on public rankings?';
    message =
        'Your name, photo, handle and points will appear on the '
        '$cityName, state, India and world boards. Only your city is shown, '
        'never your exact location. You can fix a wrong city once in the '
        'next 24 hours. After that, a change waits 30 days, even if you '
        'leave and rejoin.';
    confirm = 'Join rankings';
  }
  final ok = await showAppAlertConfirm(
    context,
    title: title,
    message: message,
    confirmLabel: confirm,
    destructive: leaving,
  );
  if (!ok || !context.mounted) return;
  final err = leaving
      ? await cubit.clearRegion()
      : await cubit.optInRegion(cityId);
  if (err != null && context.mounted) {
    showAppSnack(context, err);
  }
}

/// The cooldown sentence in the region sheet: the date when a change is
/// blocked, the free correction while it lasts, else the rule.
String _cooldownLine(ViewerRank viewer) {
  final now = DateTime.now();
  if (viewer.graceUntil != null && viewer.graceUntil!.isAfter(now)) {
    return 'You can still fix your city once today. After that, changes wait 30 days.';
  }
  if (viewer.geoCooldownUntil != null &&
      viewer.geoCooldownUntil!.isAfter(now)) {
    return cooldownMessage(viewer.geoCooldownUntil);
  }
  return 'Region changes have a 30-day cooldown to keep leaderboards fair.';
}

/// Where the viewer chooses the city whose boards they are on, or leaves.
Future<void> showRankingRegionSheet(
  BuildContext context,
  ViewerRank viewer,
) async {
  final suggestedId = viewer.suggestedCityId;
  final suggestedName = viewer.suggestedCityName;

  await showAppSheet<void>(
    context: context,
    onTablet: AppSheetOnTablet.dialog,
    builder: (sheetCtx) {
      final theme = Theme.of(sheetCtx);
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.sm,
          AppSpacing.md,
          AppSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              viewer.optedIn ? 'Your ranking city' : 'Choose your city',
              style: AppTextStyles.dzHeading(theme),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'You appear on the boards of your city, its state, India and the world. '
              '${_cooldownLine(viewer)}',
              style: AppTextStyles.dzMeta(theme),
            ),
            const SizedBox(height: AppSpacing.md),
            if (suggestedId.isNotEmpty && suggestedName.isNotEmpty) ...[
              SizedBox(
                width: double.infinity,
                child: AppPillButton(
                  label: 'Use $suggestedName (from your area)',
                  onPressed: () {
                    Navigator.of(sheetCtx).pop();
                    _changeRegion(
                      context,
                      viewer,
                      cityId: suggestedId,
                      cityName: suggestedName,
                    );
                  },
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Text('Or another city', style: AppTextStyles.dzMeta(theme)),
              const SizedBox(height: AppSpacing.sm),
            ],
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final city in kFeaturedRankingCities)
                  AppFilterPill(
                    label: city.name,
                    selected: false,
                    onPressed: () {
                      Navigator.of(sheetCtx).pop();
                      _changeRegion(
                        context,
                        viewer,
                        cityId: city.id,
                        cityName: city.name,
                      );
                    },
                  ),
              ],
            ),
            if (viewer.optedIn) ...[
              const SizedBox(height: AppSpacing.md),
              SizedBox(
                width: double.infinity,
                child: AppPillButton(
                  label: 'Leave rankings',
                  variant: AppButtonVariant.danger,
                  onPressed: () {
                    Navigator.of(sheetCtx).pop();
                    _changeRegion(context, viewer);
                  },
                ),
              ),
            ],
          ],
        ),
      );
    },
  );
}
