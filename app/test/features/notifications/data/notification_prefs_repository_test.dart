import 'package:connectrpc/connect.dart' as connect;
import 'package:drift/native.dart';
import 'package:dzeroth/core/feature_flags/service_feature_gate.dart';
import 'package:dzeroth/core/network/api_client.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/storage/app_database.dart';
import 'package:dzeroth/features/notifications/data/notifications_repository.dart';
import 'package:dzeroth/features/notifications/data/notifications_store.dart';
import 'package:dzeroth/features/notifications/domain/notification_prefs.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/notifications/v1/notifications.pb.dart'
    as pb;
import 'package:flutter_test/flutter_test.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

import '../../../support/fakes/fake_transport.dart';
import '../../../support/fixtures/posts_fixtures.dart';

const _get =
    '/dzeroth.notifications.v1.NotificationService/GetNotificationPrefs';
const _update =
    '/dzeroth.notifications.v1.NotificationService/UpdateNotificationPrefs';

void main() {
  late AppDatabase db;
  late FakeTransport transport;
  late NotificationsRepository repo;
  late ServiceFeatureGate gate;
  var flagOn = true;
  late List<Object> requests;
  Object? answer;

  setUp(() {
    flagOn = true;
    requests = [];
    answer = null;
    db = AppDatabase.forTesting(NativeDatabase.memory());
    gate = ServiceFeatureGate(isEnabled: () => flagOn);
    transport = FakeTransport((procedure, input) async {
      requests.add(input);
      final a = answer;
      if (a is Exception) throw a;
      if (procedure == _get) {
        return a ??
            pb.GetNotificationPrefsResponse(
              prefs: pb.NotificationPrefs(
                plansPush: true,
                mentionsRepliesPush: false,
                likesRepostsPush: true,
                followersPush: true,
                messagesPush: false,
              ),
            );
      }
      if (procedure == _update) {
        final request = input as pb.UpdateNotificationPrefsRequest;
        return a ?? pb.UpdateNotificationPrefsResponse(prefs: request.prefs);
      }
      throw StateError('unexpected $procedure');
    });
    repo = NotificationsRepository(
      apiClient: ApiClient.withTransport(transport),
      store: NotificationsStore(db),
      gate: gate,
    );
  });
  tearDown(() => db.close());

  test('get maps every group of the server answer', () async {
    final prefs = await repo.getPushPrefs();
    expect(
      prefs,
      const NotificationPushPrefs(
        plans: true,
        mentionsReplies: false,
        likesReposts: true,
        followers: true,
        messages: false,
      ),
    );
    expect(transport.calledProcedures, [_get]);
  });

  group('P1-9 communities, quiet hours and pause', () {
    test('an older server without the communities field reads as on', () async {
      final prefs = await repo.getPushPrefs();
      expect(prefs.communities, isTrue);
      expect(prefs.quietHours, isNull);
      expect(prefs.pausedUntil, isNull);
    });

    test('get maps communities off, quiet hours and the pause', () async {
      // Whole seconds, 20 h ahead: survives the Timestamp round trip.
      final until = DateTime.fromMillisecondsSinceEpoch(
        (DateTime.now().millisecondsSinceEpoch ~/ 1000 + 20 * 3600) * 1000,
        isUtc: true,
      );
      answer = pb.GetNotificationPrefsResponse(
        prefs: pb.NotificationPrefs(
          communitiesPush: false,
          quietHours: pb.QuietHours(
            enabled: true,
            startMinute: 22 * 60,
            endMinute: 7 * 60,
            timeZone: 'UTC+05:30',
          ),
          pausedUntil: Timestamp.fromDateTime(until),
        ),
      );
      final prefs = await repo.getPushPrefs();
      expect(prefs.communities, isFalse);
      expect(
        prefs.quietHours,
        const QuietHours(
          startMinute: 22 * 60,
          endMinute: 7 * 60,
          timeZone: 'UTC+05:30',
        ),
      );
      expect(prefs.pausedUntil, until);
    });

    test('quiet hours present but disabled read as off', () async {
      answer = pb.GetNotificationPrefsResponse(
        prefs: pb.NotificationPrefs(
          quietHours: pb.QuietHours(enabled: false, timeZone: 'UTC'),
        ),
      );
      expect((await repo.getPushPrefs()).quietHours, isNull);
    });

    test(
      'a save always sends communities, quiet hours and the pause',
      () async {
        // Whole seconds, 20 h ahead: survives the Timestamp round trip.
        final until = DateTime.fromMillisecondsSinceEpoch(
          (DateTime.now().millisecondsSinceEpoch ~/ 1000 + 20 * 3600) * 1000,
          isUtc: true,
        );
        final target = const NotificationPushPrefs(
          plans: true,
          mentionsReplies: true,
          likesReposts: true,
          followers: true,
          messages: true,
          communities: false,
          quietHours: QuietHours(
            startMinute: 60,
            endMinute: 360,
            timeZone: 'Europe/Berlin',
          ),
        ).withPausedUntil(until);
        final saved = await repo.updatePushPrefs(
          idempotencyKey: 'key-0123456789abcdef',
          prefs: target,
        );
        final sent =
            (requests.single as pb.UpdateNotificationPrefsRequest).prefs;
        expect(sent.hasCommunitiesPush(), isTrue);
        expect(sent.communitiesPush, isFalse);
        expect(sent.quietHours.enabled, isTrue);
        expect(sent.quietHours.startMinute, 60);
        expect(sent.quietHours.endMinute, 360);
        expect(sent.quietHours.timeZone, 'Europe/Berlin');
        expect(sent.pausedUntil.toDateTime(), until);
        expect(saved, target);
      },
    );

    test(
      'off sends quiet hours disabled and a past pause (both clear)',
      () async {
        const target = NotificationPushPrefs(
          plans: true,
          mentionsReplies: true,
          likesReposts: true,
          followers: true,
          messages: true,
        );
        final saved = await repo.updatePushPrefs(
          idempotencyKey: 'key-0123456789abcdef',
          prefs: target,
        );
        final sent =
            (requests.single as pb.UpdateNotificationPrefsRequest).prefs;
        expect(sent.hasQuietHours(), isTrue);
        expect(sent.quietHours.enabled, isFalse);
        expect(sent.hasPausedUntil(), isTrue);
        expect(sent.pausedUntil.seconds.toInt(), 0);
        // The echoed epoch 0 reads back as no pause.
        expect(saved, target);
      },
    );
  });

  test(
    'update sends every group and the key, returns the server copy',
    () async {
      const target = NotificationPushPrefs(
        plans: false,
        mentionsReplies: true,
        likesReposts: false,
        followers: true,
        messages: true,
      );
      final saved = await repo.updatePushPrefs(
        idempotencyKey: 'key-0123456789abcdef',
        prefs: target,
      );
      final sent = requests.single as pb.UpdateNotificationPrefsRequest;
      expect(sent.idempotencyKey, 'key-0123456789abcdef');
      expect(sent.hasPrefs(), isTrue);
      expect(sent.prefs.plansPush, isFalse);
      expect(sent.prefs.mentionsRepliesPush, isTrue);
      expect(sent.prefs.likesRepostsPush, isFalse);
      expect(sent.prefs.followersPush, isTrue);
      expect(sent.prefs.messagesPush, isTrue);
      expect(saved, target);
    },
  );

  test(
    'a group this build does not know is sent back unchanged on save',
    () async {
      // Field 15 stands for a group a newer server added (varint 1 = push on).
      final known = pb.NotificationPrefs(
        plansPush: true,
        mentionsRepliesPush: true,
        likesRepostsPush: true,
        followersPush: true,
        messagesPush: true,
      ).writeToBuffer();
      answer = pb.GetNotificationPrefsResponse(
        prefs: pb.NotificationPrefs.fromBuffer([...known, 0x78, 0x01]),
      );
      final loaded = await repo.getPushPrefs();
      expect(loaded.serverExtras, isNotNull);

      answer = null;
      await repo.updatePushPrefs(
        idempotencyKey: 'key-0123456789abcdef',
        prefs: loaded.withGroup(NotificationPrefsGroup.likesReposts, false),
      );
      final sent = requests.last as pb.UpdateNotificationPrefsRequest;
      final onWire = pb.NotificationPrefs.fromBuffer(
        sent.prefs.writeToBuffer(),
      );
      expect(onWire.unknownFields.hasField(15), isTrue);
      expect(onWire.unknownFields.getField(15)!.varints.single.toInt(), 1);
      expect(onWire.likesRepostsPush, isFalse);
      expect(onWire.plansPush, isTrue);
    },
  );

  test('a server answer with only known groups carries no extras', () async {
    final prefs = await repo.getPushPrefs();
    expect(prefs.serverExtras, isNull);
  });

  test('with the notifications gate closed no RPC is sent', () async {
    flagOn = false;
    await expectLater(
      repo.getPushPrefs(),
      throwsA(isA<FeatureDisabledException>()),
    );
    await expectLater(
      repo.updatePushPrefs(
        idempotencyKey: 'key-0123456789abcdef',
        prefs: const NotificationPushPrefs(
          plans: true,
          mentionsReplies: true,
          likesReposts: true,
          followers: true,
          messages: true,
        ),
      ),
      throwsA(isA<FeatureDisabledException>()),
    );
    expect(transport.calledProcedures, isEmpty);
  });

  test(
    'FEATURE_DISABLED notification_prefs never closes the notifications gate',
    () async {
      answer = serverError(
        connect.Code.failedPrecondition,
        common.ErrorReason.ERROR_REASON_FEATURE_DISABLED,
        metadata: {'feature': 'notification_prefs'},
      );
      await expectLater(
        repo.getPushPrefs(),
        throwsA(
          isA<FeatureDisabledException>().having(
            (e) => e.feature,
            'feature',
            'notification_prefs',
          ),
        ),
      );
      // The list and the badge keep working.
      expect(gate.enabled, isTrue);
    },
  );
}
