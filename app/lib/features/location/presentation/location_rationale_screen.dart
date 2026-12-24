import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/display/app_fact.dart';
import '../../../shared/widgets/primitives/inputs/app_form_page.dart';
import '../../settings/presentation/settings_up.dart';
import '../domain/location_copy.dart';
import '../domain/location_models.dart';
import 'widgets/location_notice.dart';

/// `/settings/location/consent`: the notice in three plain answers, the whole
/// of it one tap away with its version, and the "I am 18 or older" tick.
/// Agreeing works only when ticked and pops a [ConsentGrantData] (nothing is
/// sent here; SetArea carries it); "Not now" has the same room.
class LocationRationaleScreen extends StatefulWidget {
  const LocationRationaleScreen({super.key});

  @override
  State<LocationRationaleScreen> createState() =>
      _LocationRationaleScreenState();
}

class _LocationRationaleScreenState extends State<LocationRationaleScreen> {
  bool _adult = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    void leave() => leaveSettingsLeaf(context, AppRouter.locationConsentPath);
    final notNow = AppFormAction(label: kLocationNotNow, onPressed: leave);
    return AppFormPage(
      title: kLocationConsentTitle,
      onBack: leave,
      evenChoice: true,
      phoneSecondary: notNow,
      wideSecondary: notNow,
      primary: AppFormAction(
        label: kLocationContinue,
        onPressed: _adult
            ? () => context.pop(
                const ConsentGrantData(
                  copyVersion: kLocationConsentCopyVersion,
                  adultConfirmed: true,
                ),
              )
            : null,
      ),
      children: [
        AppFormInset(
          top: AppSpacing.md,
          bottom: AppSpacing.md,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  kLocationConsentHeadline,
                  style: theme.textTheme.displaySmall,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              for (final (i, (title, body)) in kLocationConsentFacts.indexed)
                AppFact(
                  const [
                    Icons.place_outlined,
                    Icons.visibility_outlined,
                    Icons.restart_alt,
                  ][i],
                  title: title,
                  body: body,
                  first: i == 0,
                ),
              const SizedBox(height: AppSpacing.sm),
              _AdultTick(
                ticked: _adult,
                onTap: () => setState(() => _adult = !_adult),
              ),
              const SizedBox(height: AppSpacing.sm),
              // The words of a text button start 8 dp in: on the margin here.
              Transform.translate(
                offset: Offset(
                  Directionality.of(context) == TextDirection.ltr ? -8 : 8,
                  0,
                ),
                child: AppPillButton(
                  label: kLocationReadNotice,
                  variant: AppButtonVariant.text,
                  onPressed: () => showLocationNotice(context),
                ),
              ),
              Text(
                'Notice version $kLocationConsentCopyVersion',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The tick, as a card of its own: the whole of it takes the tap.
class _AdultTick extends StatelessWidget {
  const _AdultTick({required this.ticked, required this.onTap});

  final bool ticked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    return Semantics(
      container: true,
      checked: ticked,
      label: kLocationAdultTick,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: theme.colorScheme.surfaceContainer,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.field),
          side: BorderSide(color: colors.uiBorder),
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: 13,
            ),
            child: Row(
              spacing: 14,
              children: [
                Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: ticked ? colors.accentText : null,
                    border: ticked
                        ? null
                        : Border.all(color: colors.uiBorder, width: 2),
                    borderRadius: BorderRadius.circular(AppRadius.tag),
                  ),
                  child: ticked
                      ? Icon(
                          Icons.check,
                          size: 18,
                          color: theme.colorScheme.surface,
                        )
                      : null,
                ),
                Expanded(
                  child: Text(
                    kLocationAdultTick,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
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
