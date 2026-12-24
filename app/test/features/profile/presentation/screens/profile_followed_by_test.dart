import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:dzeroth/shared/widgets/primitives/display/app_facepile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/rigs/profile_tablet_rig.dart';

/// "Followed by …" under the counts of someone else's profile.
void main() {
  late ProfileTabletRig rig;

  common.AuthorSnapshot user(String name) => common.AuthorSnapshot(
    userId: name,
    handle: name.toLowerCase(),
    displayName: name,
  );

  setUp(
    () => rig = ProfileTabletRig()
      ..commonGround[kRigOtherId] = graph.CommonGround(
        userId: kRigOtherId,
        followedBy: [user('Meera'), user('Vikram'), user('Dev')],
        followedByCount: 8,
      ),
  );

  Future<void> open(WidgetTester tester, {String handle = kRigOtherHandle}) =>
      rig.pump(tester, location: '/profile/$handle', width: 390);

  testWidgets('names two, counts the rest and shows their faces', (
    tester,
  ) async {
    await open(tester);
    expect(
      find.text('Followed by Meera, Vikram and 6 others you follow'),
      findsOneWidget,
    );
    expect(
      tester.widget<AppFacepile>(find.byType(AppFacepile)).items,
      hasLength(3),
    );
    verify(
      () => rig.graphRepository.commonGround([kRigOtherId], hosting: false),
    ).called(1);
  });

  testWidgets('nobody you follow, a failure, or your own profile: no line', (
    tester,
  ) async {
    rig.commonGround.clear();
    await open(tester);
    expect(find.textContaining('Followed by'), findsNothing);
    await open(tester, handle: kRigOwnHandle);
    expect(find.textContaining('Followed by'), findsNothing);
  });

  testWidgets('a failure leaves the profile whole', (tester) async {
    rig.commonGroundError = const NetworkException('offline');
    await open(tester);
    expect(find.textContaining('Followed by'), findsNothing);
    expect(find.text('@$kRigOtherHandle'), findsWidgets);
    expect(find.text('Retry'), findsNothing);
  });
}
