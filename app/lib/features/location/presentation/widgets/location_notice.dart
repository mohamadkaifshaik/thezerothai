import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/states/privacy_policy_link.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/overlays/app_dialog.dart';
import '../../domain/location_copy.dart';

/// The whole notice about the area, word for word, with its version: what a
/// person agrees to. [agreedVersion]: the one they agreed to; another one than
/// today's is said.
Future<void> showLocationNotice(BuildContext context, {int? agreedVersion}) =>
    showAppDialog<void>(
      context: context,
      builder: (dialogContext) {
        final theme = Theme.of(dialogContext);
        return AppDialog(
          title: kLocationRationaleTitle,
          body: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpacing.sm,
            children: [
              if (agreedVersion != null &&
                  agreedVersion != kLocationConsentCopyVersion)
                Text(
                  locationOlderNotice(agreedVersion),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: AppTypeTokens.weightLabel,
                  ),
                ),
              for (final line in const [
                kLocationRationaleStored,
                kLocationRationaleWhy,
                kLocationRationaleWho,
                kLocationRationalePlans,
                kLocationRationaleWithdraw,
              ])
                Text(line, style: theme.textTheme.bodyMedium),
              Text(
                'Notice version $kLocationConsentCopyVersion',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const PrivacyPolicyLink(),
            ],
          ),
          actions: [
            AppPillButton(
              label: 'Close',
              onPressed: () => Navigator.of(dialogContext).pop(),
            ),
          ],
        );
      },
    );
