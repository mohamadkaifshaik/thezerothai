import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:dzeroth/gen/dzeroth/common/v1/common.pbenum.dart' as common;
import 'package:dzeroth/shared/widgets/user/verification_tier_badge.dart';

void main() {
  testWidgets('VerificationTierBadge renders verified tiers and hides unverified', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              VerificationTierBadge(
                tier: common.VerificationTier.VERIFICATION_TIER_EMAIL_VERIFIED,
              ),
              VerificationTierBadge(
                tier: common.VerificationTier.VERIFICATION_TIER_PHONE_VERIFIED,
              ),
              VerificationTierBadge(
                tier: common.VerificationTier.VERIFICATION_TIER_UNVERIFIED,
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.text('Email verified'), findsOneWidget);
    expect(find.text('Phone verified'), findsOneWidget);
    expect(find.text('Unverified'), findsNothing);
  });
}
