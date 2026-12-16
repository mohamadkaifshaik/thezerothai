import 'dart:async';

import 'package:dzeroth/features/beacons/data/beacons_repository.dart';
import 'package:dzeroth/features/beacons/presentation/bloc/beacons_cubit.dart';
import 'package:dzeroth/features/beacons/presentation/bloc/nearby_plans_cubit.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/messages/data/messaging_repository.dart';
import 'package:dzeroth/features/messages/data/messaging_store.dart';
import 'package:dzeroth/features/messages/presentation/bloc/conversations_cubit.dart';
import 'package:dzeroth/features/notifications/data/hidden_actors.dart';
import 'package:dzeroth/features/notifications/data/notifications_repository.dart';
import 'package:dzeroth/features/notifications/presentation/bloc/notifications_cubit.dart';
import 'package:dzeroth/features/notifications/presentation/bloc/unread_badge_cubit.dart';
import 'package:dzeroth/features/rankings/data/rankings_repository.dart';
import 'package:dzeroth/features/rankings/domain/ranking_models.dart';
import 'package:dzeroth/features/rankings/presentation/bloc/rankings_cubit.dart';
import 'package:dzeroth/gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../support/fixtures/messaging_fixtures.dart';
import '../../support/fixtures/notifications_fixtures.dart';

class _MockBeacons extends Mock implements BeaconsRepository {}

class _MockNotifications extends Mock implements NotificationsRepository {}

class _MockMessaging extends Mock implements MessagingRepository {}

class _MockRankings extends Mock implements RankingsRepository {}

RelationshipChange _change(
  String uid, {
  bool blocking = false,
  bool muting = false,
}) => RelationshipChange(
  userId: uid,
  relationship: graph.Relationship(
    userId: uid,
    blocking: blocking,
    muting: muting,
  ),
  followDelta: 0,
);

pb.BeaconView _plan(String id, String organiser) => pb.BeaconView(
  beacon: pb.Beacon(
    beaconId: id,
    organiser: common.AuthorSnapshot(userId: organiser),
  ),
  viewer: pb.ViewerState(),
);

LeaderboardEntry _entry(int rank, String uid) => LeaderboardEntry(
  rank: rank,
  previousRank: 0,
  userId: uid,
  handle: uid,
  displayName: uid,
  avatarUrl: '',
  verified: false,
  subscriptionVerified: false,
  primaryStrength: '',
  totalPoints: 10,
  breakdown: const ScoreBreakdown(),
);

/// Block and mute from any screen reach the screens that do not reload on
/// their own: Plans, Explore's Nearby, Notifications, the Messages folders
/// and Rankings. Each matches what the server answers on its next load.
void main() {
  setUpAll(() {
    registerFallbackValue(Folder.FOLDER_INBOX);
    registerFallbackValue(RankingScope.district);
    registerFallbackValue(RankingWindow.week);
    registerFallbackValue(RankingCategory.all);
    registerFallbackValue(pb.NearbyScope.NEARBY_SCOPE_AREA);
  });

  group('Plans', () {
    test('a block or a mute drops that organiser\'s plans from /plans at '
        'once; an unmute changes nothing until the next load', () async {
      final beacons = _MockBeacons();
      when(
        () => beacons.listBeacons(
          communityId: any(named: 'communityId'),
          limit: any(named: 'limit'),
          pageToken: any(named: 'pageToken'),
        ),
      ).thenAnswer(
        (_) async => BeaconsPage(
          views: [_plan('1', 'x'), _plan('2', 'y'), _plan('3', 'x')],
        ),
      );
      final changes = StreamController<RelationshipChange>.broadcast();
      final cubit = BeaconsCubit(
        repository: beacons,
        relationshipChanges: changes.stream,
      );
      addTearDown(cubit.close);
      await cubit.load();

      changes.add(_change('x', muting: true));
      await pumpEventQueue();
      expect(cubit.state.views.map((v) => v.beacon.beaconId), ['2']);

      changes.add(_change('x'));
      changes.add(_change('y', blocking: true));
      await pumpEventQueue();
      expect(cubit.state.views, isEmpty);
    });

    test('Explore Nearby drops them too', () async {
      final beacons = _MockBeacons();
      when(
        () => beacons.listNearby(
          areaId: any(named: 'areaId'),
          scope: any(named: 'scope'),
          limit: any(named: 'limit'),
          pageToken: any(named: 'pageToken'),
        ),
      ).thenAnswer(
        (_) async => NearbyPage(
          items: [
            pb.NearbyBeacon(view: _plan('1', 'x')),
            pb.NearbyBeacon(view: _plan('2', 'y')),
          ],
        ),
      );
      final changes = StreamController<RelationshipChange>.broadcast();
      final cubit = NearbyPlansCubit(
        repository: beacons,
        relationshipChanges: changes.stream,
      );
      addTearDown(cubit.close);
      await cubit.load();
      expect(cubit.state.items, hasLength(2));

      changes.add(_change('y', blocking: true));
      await pumpEventQueue();
      expect(cubit.state.items.map((n) => n.view.beacon.beaconId), ['1']);
    });
  });

  group('Notifications', () {
    test('rows whose shown actor is blocked or muted leave the open list, '
        'and stay out of rows loaded later this session', () async {
      final repo = _MockNotifications();
      when(() => repo.sinceRefresh).thenReturn(const Duration(seconds: 1));
      when(() => repo.sinceRefreshAttempt).thenReturn(
        const Duration(seconds: 1),
      );
      when(() => repo.rateLimitedFor()).thenReturn(null);
      when(() => repo.markSeen(any())).thenAnswer((_) async => kNotifBase);
      when(() => repo.cached()).thenAnswer(
        (_) async => snapshotOfNotifs([
          notif('a', actorId: 'x'),
          notif('b', actorId: 'y'),
          notif('c', actorId: 'x'),
        ]),
      );
      final hidden = NotificationHiddenActors();
      final badge = UnreadBadgeCubit(0);
      final cubit = NotificationsCubit(
        repository: repo,
        badge: badge,
        hiddenActors: hidden,
      );
      addTearDown(() async {
        await cubit.close();
        await badge.close();
      });
      await cubit.load();
      expect(cubit.state.entries.map((e) => e.itemKey), ['a', 'b', 'c']);

      hidden.hide('x');
      expect(cubit.state.entries.map((e) => e.itemKey), ['b']);

      // A later load (the cache still has them) stays filtered.
      await cubit.load();
      expect(cubit.state.entries.map((e) => e.itemKey), ['b']);

      hidden.show('x');
      await cubit.load();
      expect(cubit.state.entries.map((e) => e.itemKey), ['a', 'b', 'c']);
    });
  });

  group('Messages', () {
    late _MockMessaging repo;
    setUp(() {
      repo = _MockMessaging();
      when(() => repo.rateLimitedFor()).thenReturn(null);
      when(
        () => repo.conversationsChanged,
      ).thenAnswer((_) => const Stream<void>.empty());
    });

    Future<ConversationsCubit> open(Folder folder) async {
      final snap = ConversationsSnapshot(
        conversations: [conv('1', folder: folder), conv('2', folder: folder)],
      );
      when(() => repo.cachedConversations(any())).thenAnswer((_) async => snap);
      when(
        () => repo.refreshConversations(any()),
      ).thenAnswer((_) async => ConversationsResult(snap));
      final cubit = ConversationsCubit(repository: repo, folder: folder);
      addTearDown(cubit.close);
      await cubit.load();
      return cubit;
    }

    test('Inbox: a block keeps the conversation but it can no longer be '
        'replied to; a mute changes nothing', () async {
      final cubit = await open(Folder.FOLDER_INBOX);
      cubit.peerRelationshipChanged('u-1', blocking: false, muting: true);
      expect(cubit.state.conversations.every((c) => c.canReply), isTrue);

      cubit.peerRelationshipChanged('u-1', blocking: true, muting: false);
      expect(cubit.state.conversations.map((c) => c.id), ['1', '2']);
      expect(cubit.state.conversations.map((c) => c.canReply), [false, true]);
    });

    test('Requests: a blocked or muted peer\'s request goes', () async {
      final cubit = await open(Folder.FOLDER_REQUESTS);
      cubit.peerRelationshipChanged('u-2', blocking: false, muting: true);
      expect(cubit.state.conversations.map((c) => c.id), ['1']);
    });
  });

  group('Rankings', () {
    test('a block takes the row off the board on screen and off every cached '
        'board; an unblock lets the next fetch show them', () async {
      final repo = _MockRankings();
      when(
        () => repo.getLeaderboard(
          scope: any(named: 'scope'),
          window: any(named: 'window'),
          category: any(named: 'category'),
          geoCode: any(named: 'geoCode'),
        ),
      ).thenAnswer(
        (_) async => LeaderboardData(
          scope: RankingScope.district,
          geoCode: 'g',
          regionLabel: 'G',
          window: RankingWindow.week,
          category: RankingCategory.all,
          entries: [_entry(1, 'a'), _entry(2, 'x'), _entry(3, 'b')],
          viewerRank: const ViewerRank(),
          updatedAt: DateTime.now(),
        ),
      );
      final cubit = RankingsCubit(repository: repo);
      addTearDown(cubit.close);
      await cubit.load();
      cubit.selectCreator('x');

      cubit.hideUser('x');
      expect(cubit.state.data!.entries.map((e) => e.userId), ['a', 'b']);
      expect(cubit.state.selectedEntry?.userId, isNot('x'));

      // The in-memory cache answers this load: still hidden.
      await cubit.load();
      expect(cubit.state.data!.entries.map((e) => e.userId), ['a', 'b']);

      cubit.showUser('x');
      await cubit.load(forceRefresh: true);
      expect(cubit.state.data!.entries.map((e) => e.userId), ['a', 'x', 'b']);
    });
  });
}
