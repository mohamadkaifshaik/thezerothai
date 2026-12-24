import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/feature_flags/feature_flags.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/states/app_error_view.dart';
import '../../../core/widgets/shell/shell_geometry.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/format/calendar_day.dart';
import '../../../shared/widgets/primitives/display/app_note.dart';
import '../../../shared/widgets/primitives/display/headline_message.dart';
import '../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../shared/widgets/primitives/layout/app_page_bar.dart';
import '../../../shared/widgets/primitives/layout/settings_group.dart';
import '../../settings/presentation/settings_up.dart';
import '../domain/location_copy.dart';
import '../domain/location_feature_flag.dart';
import '../domain/location_models.dart';
import 'bloc/location_settings_cubit.dart';
import 'location_error_messages.dart';
import 'widgets/area_map.dart';
import 'widgets/location_notice.dart';
import 'widgets/location_settings_scope.dart';

/// Settings > Location (`/settings/location`).
///
/// - `location` on, no area: the explainer and "Choose your area" (the
///   rationale first when no valid consent is stored, then the picker, then
///   SetArea with the consent).
/// - `location` on, area set: the area on a map, who sees it, what was agreed
///   to, and "Clear my area" (one tap, no dialog, then the "Location cleared"
///   snackbar).
/// - `location` off with an area stored: only the clear action. Off with
///   none: a short "nothing stored" line. A user can always withdraw.
///
/// Phone, tablet and desktop share this page (the tablet layout adds the up
/// button, the readable column is wider there).
class LocationSettingsScreen extends StatelessWidget {
  const LocationSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppPageBar(
        title: kLocationSettingsTitle,
        onBack: () =>
            leaveSettingsLeaf(context, AppRouter.locationSettingsPath),
      ),
      body: SafeArea(
        bottom: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: ShellGeometry.readableMaxWidth(context),
            ),
            child: LocationSettingsScope(
              child: Builder(
                builder: (context) =>
                    context.select<LocationSettingsCubit?, bool>(
                      (cubit) => cubit != null,
                    )
                    ? const _Body()
                    : const HeadlineMessage(
                        title: kLocationOffTitle,
                        body: kLocationOffBody,
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body();

  @override
  Widget build(BuildContext context) {
    final flagOn = isFeatureEnabled(context, kFeatureLocation);
    return BlocConsumer<LocationSettingsCubit, LocationSettingsState>(
      listenWhen: (before, after) => before.serial != after.serial,
      listener: (context, state) {
        final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
        final error = state.error;
        if (error != null) {
          messenger.showAppSnack(locationErrorMessage(error));
        } else if (state.notice == LocationNotice.cleared) {
          messenger.showAppSnack(kLocationCleared);
        }
      },
      builder: (context, state) {
        final bottom = MediaQuery.paddingOf(context).bottom;
        final padding = EdgeInsets.only(top: AppSpacing.md, bottom: bottom);
        if (state.load == LocationLoad.failed) {
          return ListView(
            padding: padding,
            children: [
              AppErrorView(
                error: state.error!,
                onRetry: () =>
                    context.read<LocationSettingsCubit>().load(refresh: true),
              ),
            ],
          );
        }
        if (state.data == null) {
          return ListView(
            padding: padding,
            children: const [
              SettingsGroupPlaceholder(
                rows: 1,
                semanticsLabel: 'Loading location',
              ),
            ],
          );
        }
        final area = state.area;
        if (!flagOn && area == null) {
          return ListView(
            padding: padding,
            children: const [
              HeadlineMessage(title: kLocationOffTitle, body: kLocationOffBody),
            ],
          );
        }
        Widget inset(Widget child) => Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            0,
            AppSpacing.md,
            18,
          ),
          child: child,
        );
        final note = inset(
          AppNote(
            flagOn ? kLocationExplainer : kLocationOffStoredNote,
            icon: flagOn ? Icons.lock_outline : null,
          ),
        );
        if (area == null) {
          return ListView(
            padding: padding,
            children: [
              note,
              inset(
                AppPillButton(
                  label: kLocationChooseArea,
                  stretch: true,
                  onPressed: state.busy ? null : () => chooseArea(context),
                ),
              ),
            ],
          );
        }
        final agreed = state.data?.consent?.at;
        return ListView(
          padding: padding,
          children: [
            inset(
              AreaMap(
                name: area.name,
                height: MediaQuery.sizeOf(context).width < AppBreakpoints.mobile
                    ? 170
                    : 200,
              ),
            ),
            SettingsGroup(
              title: kLocationAreaTitle,
              rows: [
                SettingsRow(
                  icon: Icons.place_outlined,
                  title: area.label,
                  subtitle: flagOn ? kLocationAreaUse : null,
                  value: flagOn ? const Text(kLocationChangeArea) : null,
                  onTap: flagOn && !state.busy
                      ? () => chooseArea(context)
                      : null,
                ),
                const SettingsRow(
                  icon: Icons.visibility_outlined,
                  title: kLocationWhoTitle,
                  value: Text(kLocationWhoValue),
                ),
              ],
            ),
            note,
            SettingsGroup(
              rows: [
                SettingsRow(
                  icon: Icons.description_outlined,
                  title: kLocationAgreedTitle,
                  subtitle: agreed == null ? null : formatFullDay(agreed),
                  onTap: () => showLocationNotice(
                    context,
                    agreedVersion: state.data?.consent?.copyVersion,
                  ),
                ),
                SettingsRow(
                  icon: Icons.delete_outline,
                  title: kLocationClearArea,
                  subtitle: kLocationClearNote,
                  destructive: true,
                  showChevron: false,
                  busy: state.busy,
                  onTap: state.busy
                      ? null
                      : () => context.read<LocationSettingsCubit>().clear(),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// The set flow: the rationale when no valid consent is stored, the picker,
/// then SetArea; a `consent_required` answer runs the rationale again.
Future<void> chooseArea(BuildContext context) async {
  final cubit = context.read<LocationSettingsCubit>();
  ConsentGrantData? grant;
  if (!cubit.state.consentValid) {
    grant = await context.push<ConsentGrantData>(AppRouter.locationConsentPath);
    if (grant == null || !context.mounted) return;
  }
  final area = await context.push<AreaRef>(
    AppRouter.areaPickerPath,
    extra: cubit.state.data?.area,
  );
  if (area == null || !context.mounted) return;
  final result = await cubit.setArea(area, consent: grant);
  if (result != SetAreaResult.consentRequired || !context.mounted) return;
  final fresh = await context.push<ConsentGrantData>(
    AppRouter.locationConsentPath,
  );
  if (fresh == null) return;
  await cubit.setArea(area, consent: fresh);
}
