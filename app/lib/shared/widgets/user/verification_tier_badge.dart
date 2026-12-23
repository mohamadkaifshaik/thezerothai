import 'package:material_ui/material_ui.dart';

import '../../../gen/dzeroth/common/v1/common.pbenum.dart' as common;
import '../primitives/display/app_badge.dart';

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
    return AppTintBadge(label: label, icon: icon, tone: AppTintTone.neutral);
  }
}
