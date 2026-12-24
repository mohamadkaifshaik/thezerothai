import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/beacons/data/beacons_repository.dart';
import 'package:dzeroth/gen/dzeroth/beacons/v1/beacons.pb.dart' as beacons;
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as ts;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/rigs/communities_tablet_rig.dart';

class _MockBeacons extends Mock implements BeaconsRepository {}

beacons.BeaconView _plan(String id, String title, Duration from) =>
    beacons.BeaconView(
      beacon: beacons.Beacon(
        beaconId: id,
        title: title,
        startAt: ts.Timestamp.fromDateTime(DateTime.now().toUtc().add(from)),
      ),
    );

void main() {
  /// Chess club with 6 new posts, and plans in it and in Book club.
  CommunitiesTabletRig rigWithNews() {
    final rig = CommunitiesTabletRig();
    rig.server.directory.first
      ..newPostCount = 6
      ..plansThisWeek = 2;
    return rig;
  }

  final card = find.byKey(const ValueKey('mine-$kRigCommunityId'));

  testWidgets('the newest posts seen go with the call; a card says what is '
      'new, until the community was opened', (tester) async {
    final rig = rigWithNews();
    when(rig.timeline.newestCommunityPosts)
        .thenAnswer((_) async => {kRigCommunityId: '900'});
    await rig.pump(tester, width: 360);
    expect(rig.server.seen, {kRigCommunityId: '900'});
    expect(
      find.descendant(of: card, matching: find.text('6 new posts')),
      findsOneWidget,
    );

    await tester.tap(card);
    await tester.pumpAndSettle();
    rig.router.pop();
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: card, matching: find.text('2 plans this week')),
      findsOneWidget,
    );
    expect(rig.server.count('mine'), 1);
  });

  testWidgets('no answer about what was seen: the list comes without numbers', (
    tester,
  ) async {
    final rig = CommunitiesTabletRig();
    when(rig.timeline.newestCommunityPosts).thenThrow(StateError('closed'));
    await rig.pump(tester, width: 360);
    expect(
      find.descendant(of: card, matching: find.text('5 members')),
      findsOneWidget,
    );
  });

  group('the plans beside the page', () {
    late _MockBeacons repository;
    setUp(() => repository = _MockBeacons());

    void answer(Future<BeaconsPage> Function() page) => when(
      () => repository.listBeacons(
        communityId: any(named: 'communityId'),
        limit: any(named: 'limit'),
      ),
    ).thenAnswer((_) => page());

    testWidgets('soonest first, from the communities that have plans', (
      tester,
    ) async {
      final rig = rigWithNews()..beacons = repository;
      answer(
        () async => BeaconsPage(
          views: [
            _plan('2', 'Blitz night', const Duration(days: 3)),
            _plan('1', 'Open boards', const Duration(days: 1)),
          ],
        ),
      );
      await rig.pump(
        tester,
        width: 1440,
        flags: {...kCommunitiesTabletFlags, 'beacons'},
      );
      expect(find.text('Plans in your communities'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Open boards')).dy,
        lessThan(tester.getTopLeft(find.text('Blitz night')).dy),
      );
      verify(
        () => repository.listBeacons(
          communityId: kRigCommunityId,
          limit: any(named: 'limit'),
        ),
      ).called(1);
    });

    testWidgets('failed: no box and no message', (tester) async {
      final rig = rigWithNews()..beacons = repository;
      answer(() async => throw const NetworkException('offline'));
      await rig.pump(
        tester,
        width: 1440,
        flags: {...kCommunitiesTabletFlags, 'beacons'},
      );
      expect(find.text('Plans in your communities'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('no community with plans, or beacons off: nothing is asked', (
      tester,
    ) async {
      final rig = CommunitiesTabletRig()..beacons = repository;
      await rig.pump(
        tester,
        width: 1440,
        flags: {...kCommunitiesTabletFlags, 'beacons'},
      );
      final off = rigWithNews()..beacons = repository;
      await off.pump(tester, width: 1440);
      verifyNever(
        () => repository.listBeacons(
          communityId: any(named: 'communityId'),
          limit: any(named: 'limit'),
        ),
      );
    });
  });
}
