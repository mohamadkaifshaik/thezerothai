import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../features/notifications/presentation/widgets/push_opt_in_card.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/layout/app_surface.dart';
import '../../../shared/widgets/primitives/layout/settings_group.dart';
import '../../feature_flags/feature_flags.dart';
import '../../telemetry/telemetry_consent_copy.dart';
import '../../telemetry/telemetry_consent_cubit.dart';
import '../../telemetry/telemetry_consent_store.dart';
import '../../telemetry/telemetry_inputs.dart';
import '../../telemetry/telemetry_platforms.dart';
import '../../theme/app_theme.dart';
import 'privacy_policy_link.dart';

/// The server flag that offers [kind] on this account.
String telemetryFlagOf(TelemetryKind kind) => switch (kind) {
  TelemetryKind.crash => kFeatureCrashReporting,
  TelemetryKind.usage => kFeatureAnalytics,
};

/// Whether the Settings row of [kind] shows: Android, the matching flag on and
/// the consent cubit in scope. Reactive to the flags.
bool telemetryRowVisible(
  BuildContext context,
  TelemetryKind kind, {
  bool? supported,
}) {
  final enabled = isFeatureEnabled(context, telemetryFlagOf(kind));
  final hasCubit = context.select<TelemetryConsentCubit?, bool>(
    (cubit) => cubit != null,
  );
  return (supported ?? TelemetryPlatforms.current) && enabled && hasCubit;
}

/// The "Help us fix and improve" card at the top of Home (option A):
/// two switches, both off, "Save" and "Not now", one sentence each
/// on what is sent, and the Privacy Policy link. Not a sliver: wrap it in a
/// `SliverToBoxAdapter`.
///
/// Renders nothing unless the platform collects ([supported], Android), the
/// account's answers are read, at least one kind has its flag on AND is still
/// unasked (only those kinds get a switch), and the push opt-in card is not
/// showing (one card at a time, push first). "Save" stores what was switched
/// on (the rest off); "Not now" stores off for every unasked kind. Either way
/// the card never returns. Needs [TelemetryConsentCubit] above it. 0 RPCs.
class TelemetryConsentCard extends StatefulWidget {
  const TelemetryConsentCard({super.key, this.supported});

  /// Overrides [TelemetryPlatforms.current] (tests; web cannot be faked).
  final bool? supported;

  @override
  State<TelemetryConsentCard> createState() => _TelemetryConsentCardState();
}

class _TelemetryConsentCardState extends State<TelemetryConsentCard> {
  // Ephemeral: what is switched on before "Save". Everything starts off.
  final Set<TelemetryKind> _on = {};

  @override
  Widget build(BuildContext context) {
    if (!(widget.supported ?? TelemetryPlatforms.current)) {
      return const SizedBox.shrink();
    }
    final crashFlag = isFeatureEnabled(context, kFeatureCrashReporting);
    final usageFlag = isFeatureEnabled(context, kFeatureAnalytics);
    if (!crashFlag && !usageFlag) return const SizedBox.shrink();
    if (isPushOptInOffered(context)) return const SizedBox.shrink();
    return BlocBuilder<TelemetryConsentCubit, TelemetryConsentState>(
      builder: (context, state) {
        if (state.uid == null || !state.loaded) return const SizedBox.shrink();
        final asked = <TelemetryKind>[
          if (crashFlag && state.crash == ConsentChoice.unasked)
            TelemetryKind.crash,
          if (usageFlag && state.usage == ConsentChoice.unasked)
            TelemetryKind.usage,
        ];
        if (asked.isEmpty) return const SizedBox.shrink();
        return _card(context, asked);
      },
    );
  }

  Widget _card(BuildContext context, List<TelemetryKind> asked) {
    final text = Theme.of(context).textTheme;
    final cubit = context.read<TelemetryConsentCubit>();
    return AppSurface(
      margin: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              TelemetryConsentCopy.cardTitle,
              style: text.titleMedium?.copyWith(
                fontWeight: AppTypeTokens.weightUi,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            TelemetryConsentCopy.cardIntro,
            style: text.bodyMedium?.copyWith(
              color: context.appColors.secondaryOnRaised,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          for (final kind in asked)
            SettingsRow(
              key: ValueKey(kind),
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
              icon: null,
              title: TelemetryConsentCopy.label(kind),
              subtitle: TelemetryConsentCopy.sentence(kind),
              toggled: _on.contains(kind),
              onTap: () => setState(
                () => _on.contains(kind) ? _on.remove(kind) : _on.add(kind),
              ),
            ),
          const SizedBox(height: AppSpacing.xs),
          // A Wrap, so the two actions stack at large text on a narrow phone.
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              AppPillButton(
                label: TelemetryConsentCopy.save,
                compact: true,
                onPressed: () => cubit.save(asked.toSet(), _on.toSet()),
              ),
              AppPillButton(
                label: TelemetryConsentCopy.notNow,
                variant: AppButtonVariant.text,
                onPressed: cubit.notNow,
              ),
            ],
          ),
          const Align(
            alignment: AlignmentDirectional.centerStart,
            child: PrivacyPolicyLink(),
          ),
        ],
      ),
    );
  }
}
