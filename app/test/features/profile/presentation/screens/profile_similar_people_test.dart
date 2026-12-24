import 'package:dzeroth/features/graph/presentation/widgets/similar_people_card.dart';
import 'package:dzeroth/features/graph/presentation/widgets/who_to_follow_card.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/rigs/profile_tablet_rig.dart';

/// "Similar people" beside someone else's profile, on a desktop.
void main() {
  late ProfileTabletRig rig;

  setUp(
    () => rig = ProfileTabletRig()
      ..similar = [
        graph.UserListItem(
          user: common.AuthorSnapshot(
            userId: 'u-leela',
            handle: 'leela',
            displayName: 'Leela Thomas',
          ),
        ),
      ],
  );

  Future<void> open(
    WidgetTester tester, {
    String handle = kRigOtherHandle,
    double width = 1440,
    Set<String> flags = kProfileTabletFlags,
  }) => rig.pump(
    tester,
    location: '/profile/$handle',
    width: width,
    flags: flags,
  );

  testWidgets('in place of the usual suggestions, and they open', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('Similar people'), findsOneWidget);
    expect(find.byType(WhoToFollowCard), findsNothing);
    expect(rig.count('similar:'), 1);
    await tester.tap(find.text('Leela Thomas'));
    await tester.pumpAndSettle();
    expect(rig.uri.path, '/u/u-leela');
  });

  testWidgets('three at first, then all of them', (tester) async {
    rig.similar = [
      for (var i = 1; i <= 5; i++)
        graph.UserListItem(
          user: common.AuthorSnapshot(userId: 'u$i', handle: 'person$i'),
        ),
    ];
    await open(tester);
    expect(find.text('@person3'), findsWidgets);
    expect(find.text('@person4'), findsNothing);
    await tester.tap(find.text('Show more'));
    await tester.pumpAndSettle();
    expect(find.text('@person5'), findsWidgets);
    expect(find.text('Show more'), findsNothing);
  });

  testWidgets('none to name: the usual suggestions stand there', (
    tester,
  ) async {
    rig.similar = const [];
    await open(tester);
    expect(find.text('Similar people'), findsNothing);
    expect(find.text('You might like'), findsOneWidget);
  });

  testWidgets('not on your own profile, a tablet, or with suggestions off', (
    tester,
  ) async {
    await open(tester, handle: kRigOwnHandle);
    expect(find.byType(SimilarPeopleCard), findsNothing);
    expect(find.text('You might like'), findsOneWidget);
    await open(tester, width: 1024);
    expect(find.byType(SimilarPeopleCard), findsNothing);
    await open(
      tester,
      flags: {...kProfileTabletFlags}..remove('follow_suggestions'),
    );
    expect(find.text('Similar people'), findsNothing);
    expect(rig.count('similar:'), 0);
  });
}
