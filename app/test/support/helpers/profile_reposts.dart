import 'package:dzeroth/features/profile/presentation/widgets/profile_header.dart';
import 'package:flutter_test/flutter_test.dart';

/// Opens the profile's reposts as its menu does; they are a tab from then on.
Future<void> openReposts(WidgetTester tester) async {
  tester
      .widget<ProfileHeader>(find.byType(ProfileHeader, skipOffstage: false))
      .onReposts!();
  await tester.pumpAndSettle();
}
