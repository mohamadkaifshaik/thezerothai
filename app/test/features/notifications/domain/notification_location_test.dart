import 'package:dzeroth/features/notifications/data/push_messaging.dart';
import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/features/notifications/domain/notification_location.dart';
import 'package:dzeroth/features/notifications/domain/social_push_copy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a follow opens the actor profile, never a post', () {
    expect(
      notificationLocation(
        type: kNotificationTypeFollow,
        postId: '123',
        actorId: 'u9',
      ),
      '/u/u9',
    );
  });

  test('everything else opens the post, falling back to the actor', () {
    expect(
      notificationLocation(type: 'like', postId: '123', actorId: 'u9'),
      '/post/123',
    );
    expect(
      notificationLocation(type: 'like', postId: '', actorId: 'u9'),
      '/u/u9',
    );
  });

  test('ids are percent-encoded (a hostile id cannot add path segments)', () {
    expect(
      notificationLocation(type: 'like', postId: '1/../x?y', actorId: ''),
      '/post/1%2F..%2Fx%3Fy',
    );
    expect(
      notificationLocation(type: 'follow', postId: '', actorId: 'a/b'),
      '/u/a%2Fb',
    );
  });

  test('a group push opens the group; a malformed id opens nothing', () {
    final id = 'ab12' * 8;
    for (final type in [
      kNotificationTypeGroupMessage,
      kNotificationTypeGroupSync,
    ]) {
      expect(
        notificationLocation(
          type: type,
          postId: '1',
          actorId: 'u9',
          conversationId: id,
        ),
        '/messages/groups/$id',
      );
      expect(
        notificationLocation(
          type: type,
          postId: '1',
          actorId: 'u9',
          conversationId: 'x/y',
        ),
        isNull,
      );
    }
  });

  test('a message naming neither opens nothing', () {
    expect(notificationLocation(type: 'like', postId: '', actorId: ''), isNull);
  });

  test('a push tap uses the same helper as the list', () {
    const message = PushMessage(type: 'follow', postId: '5', actorId: 'u/1');
    expect(message.location, '/u/u%2F1');
  });

  test(
    'follow_request opens the requests screen, follow_accepted the profile',
    () {
      expect(
        notificationLocation(
          type: kNotificationTypeFollowRequest,
          postId: '',
          actorId: 'u9',
        ),
        '/follow-requests',
      );
      expect(
        notificationLocation(
          type: kNotificationTypeFollowAccepted,
          postId: '',
          actorId: 'u9',
        ),
        '/u/u9',
      );
      const push = PushMessage(type: 'follow_request', actorId: 'u9');
      expect(push.location, '/follow-requests');
    },
  );

  group('a direct message (W7-19)', () {
    final id = 'ab12' * 8; // 32 lower-case hex

    test('opens the conversation', () {
      expect(
        notificationLocation(
          type: kNotificationTypeMessage,
          postId: '',
          actorId: '',
          conversationId: id,
        ),
        '/messages/$id',
      );
      expect(
        PushMessage.fromData({'type': 'message', 'conversationId': id})
            .location,
        '/messages/$id',
      );
    });

    test('only an id the deep-link allowlist accepts opens anything', () {
      for (final bad in <String>[
        '',
        'ABC',
        'ab12' * 7,
        '${'ab12' * 8}0',
        'AB12' * 8,
        '${'ab12' * 7}ab1g',
        '${'ab12' * 7}ab1/',
        '../${'ab12' * 7}',
        '${'ab12' * 8}?x=1',
        '${'ab12' * 8}#f',
        'new',
        'requests',
        // 34 characters that would decode to a valid id: the raw id is
        // checked, never a decoded one.
        '%61${'a' * 31}',
        '%61${'ab12' * 7}ab1',
      ]) {
        expect(
          notificationLocation(
            type: kNotificationTypeMessage,
            postId: '',
            actorId: '',
            conversationId: bad,
          ),
          isNull,
          reason: bad,
        );
      }
    });

    test('never falls through to a post or a profile', () {
      expect(
        notificationLocation(
          type: kNotificationTypeMessage,
          postId: '77',
          actorId: 'u9',
          conversationId: 'nope',
        ),
        isNull,
      );
      expect(
        notificationLocation(
          type: kNotificationTypeMessage,
          postId: '77',
          actorId: 'u9',
          conversationId: id,
        ),
        '/messages/$id',
      );
    });

    test('a conversation id on another type is ignored', () {
      expect(
        notificationLocation(
          type: 'like',
          postId: '5',
          actorId: 'u9',
          conversationId: id,
        ),
        '/post/5',
      );
    });

    test('fromData reads conversationId and ignores non-string values', () {
      final push = PushMessage.fromData({
        'type': 'message',
        'conversationId': 7,
      });
      expect(push.isMessage, isTrue);
      expect(push.conversationId, '');
      expect(push.location, isNull);
      expect(const PushMessage(type: 'like').isMessage, isFalse);
    });
  });

  test('beacon types open the plan when beacon_id is a 19-digit id', () {
    const id = '1234567890123456789';
    for (final t in [
      kNotificationTypeBeaconRequest,
      kNotificationTypeBeaconAccepted,
      kNotificationTypeBeaconCancelled,
      // R8: the plan update (F28's type) opens the plan too, never the
      // organiser's profile.
      kNotificationTypeBeaconUpdated,
    ]) {
      expect(
        notificationLocation(type: t, postId: '5', actorId: 'u9', beaconId: id),
        '/plans/$id',
        reason: t,
      );
      expect(
        notificationLocation(
          type: t,
          postId: '5',
          actorId: 'u9',
          beaconId: '123',
        ),
        isNull,
        reason: t,
      );
      expect(
        notificationLocation(type: t, postId: '5', actorId: 'u9'),
        isNull,
        reason: t,
      );
    }
    expect(
      const PushMessage(type: 'beacon_request', beaconId: id).location,
      '/plans/$id',
    );
    expect(
      PushMessage.fromData({'type': 'beacon_accepted', 'beaconId': id})
          .beaconId,
      id,
    );
    expect(
      const PushMessage(type: 'beacon_updated', beaconId: id).location,
      '/plans/$id',
    );
  });

  test('a join request opens the Join requests; a bad id opens nothing', () {
    const id = '1987654321098765432';
    expect(
      isCommunityNotificationType(kNotificationTypeCommunityJoinRequest),
      isTrue,
    );
    expect(
      notificationLocation(
        type: kNotificationTypeCommunityJoinRequest,
        postId: '',
        actorId: 'u9',
        communityId: id,
      ),
      '/communities/$id/requests',
    );
    expect(
      notificationLocation(
        type: kNotificationTypeCommunityJoinRequest,
        postId: '5',
        actorId: 'u9',
        communityId: '123',
      ),
      isNull,
    );
  });

  test('community types open the community when community_id is a '
      '19-digit id, and never fall through to the post or profile', () {
    const id = '1987654321098765432';
    for (final t in [
      kNotificationTypeCommunityBanned,
      kNotificationTypeCommunityUnbanned,
      kNotificationTypeCommunityModeratorAdded,
      kNotificationTypeCommunityModeratorRemoved,
      kNotificationTypeCommunityRemoved,
      kNotificationTypeCommunityOwner,
      kNotificationTypeCommunityJoinApproved,
      kNotificationTypeCommunityPostApproved,
      kNotificationTypeCommunityPostDeclined,
    ]) {
      expect(isCommunityNotificationType(t), isTrue, reason: t);
      expect(
        notificationLocation(
          type: t,
          postId: '5',
          actorId: 'u9',
          communityId: id,
        ),
        '/communities/$id',
        reason: t,
      );
      for (final bad in ['', '123', '../x', '198765432109876543a']) {
        expect(
          notificationLocation(
            type: t,
            postId: '5',
            actorId: 'u9',
            communityId: bad,
          ),
          isNull,
          reason: '$t "$bad"',
        );
      }
    }
    final push = PushMessage.fromData({
      'type': 'community_banned',
      'communityId': id,
      'actorId': 'u9',
    });
    expect(push.communityId, id);
    expect(push.location, '/communities/$id');
    expect(isCommunityNotificationType('beacon_request'), isFalse);
  });

  group('an actor that is gone', () {
    const tombstone = 'uzzzzzzzzzzzzzzzzzzzzzzzzzz';

    test('a follow with the tombstone or an empty actor opens nothing', () {
      for (final actor in [tombstone, '']) {
        expect(
          notificationLocation(
            type: kNotificationTypeFollow,
            postId: '',
            actorId: actor,
          ),
          isNull,
        );
      }
    });

    test('a like falls back to the post, never to /u/<tombstone>', () {
      expect(
        notificationLocation(type: 'like', postId: '123', actorId: tombstone),
        '/post/123',
      );
      expect(
        notificationLocation(type: 'like', postId: '', actorId: tombstone),
        isNull,
      );
    });

    test('a public id actor opens its profile', () {
      expect(
        notificationLocation(
          type: kNotificationTypeFollow,
          postId: '',
          actorId: 'u0abcdefghijklmnopqrstuvw2',
        ),
        '/u/u0abcdefghijklmnopqrstuvw2',
      );
    });
  });

  test('a story milestone opens the own profile, or the notifications when '
      'the push names nobody', () {
    expect(
      notificationLocation(
        type: kNotificationTypeStoryImpact,
        postId: '',
        actorId: 'me1',
      ),
      '/u/me1',
    );
    expect(
      notificationLocation(
        type: kNotificationTypeStoryImpact,
        postId: '',
        actorId: '',
      ),
      '/notifications',
    );
  });

  test('what became of a Full Story note opens the post it is about', () {
    for (final type in [
      kNotificationTypeStoryContext,
      kNotificationTypeStoryNotePublished,
      kNotificationTypeStoryNoteDeclined,
    ]) {
      expect(
        notificationLocation(
          type: type,
          postId: '1000000000000000001',
          actorId: '',
        ),
        '/post/1000000000000000001',
      );
      expect(socialPushCopy(type).icon, DzIcons.book, reason: type);
    }
  });
}
