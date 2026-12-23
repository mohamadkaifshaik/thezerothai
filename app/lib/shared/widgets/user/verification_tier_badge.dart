import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../gen/dzeroth/common/v1/common.pbenum.dart' as common;

/// Subtle pill indicating the account's verification tier (`EMAIL_VERIFIED` or
/// `PHONE_VERIFIED`, `FEATURE_ACCOUNT_RISK`). Renders nothing for `UNSPECIFIED`
/// or `UNVERIFIED`.
class VerificationTierBadge extends StatelessWidget {
  const VerificationTierBadge({super.key, required this.tier});

  final common.VerificationTier tier;

  @override
  Widget build(BuildContext context) {
    final (label, icon) = switch (tier) {
      common.VerificationTier.VERIFICATION_TIER_PHONE_VERIFIED => (
        'Phone verified',
        Icons.verified_user_outlined,
      ),
      common.VerificationTier.VERIFICATION_TIER_EMAIL_VERIFIED => (
        'Email verified',
        Icons.mark_email_read_outlined,
      ),
      _ => (null, null),
    };
    if (label == null || icon == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Semantics(
      label: label,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: cs.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: cs.onSurfaceVariant),
            const SizedBox(width: 4),
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: cs.onSurfaceVariant,
                fontSize: AppFontSize.badge,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
