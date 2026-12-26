import 'dart:async';

import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../../../core/platform/system_settings.dart';
import '../../../gen/dzeroth/notifications/v1/notifications.pbenum.dart';
import '../domain/notification_location.dart';
import 'service_worker_push.dart';

/// The OS-level push permission, reduced to what the UI needs.
enum PushPermission {
  /// Never asked: the in-app prompt may be shown.
  notDetermined,
  granted,

  /// Refused (or provisional-less); only system settings can change it.
  denied,
}

/// The data fields of an FCM message (`type`, `notificationId`, `postId`, `actorId`; never post text).
/// A direct-message push
/// carries `type=message`, `conversationId` and `messageId` only.
@immutable
class PushMessage {
  const PushMessage({
    this.type = '',
    this.notificationId = '',
    this.postId = '',
    this.actorId = '',
    this.conversationId = '',
    this.beaconId = '',
    this.communityId = '',
    this.messageId = '',
  });

  final String type;
  final String notificationId;
  final String postId;
  final String actorId;
  final String conversationId;

  /// The plan a beacon push names (`beaconId`).
  final String beaconId;

  /// The community a community push names (`communityId`).
  final String communityId;

  /// The delivered message a direct-message push names (`messageId`, 32 hex;
  /// '' from an older server): a notification shows only this message's own
  /// decrypted text, never an older one's.
  final String messageId;

  /// A direct-message push (push-only: no notification row).
  bool get isMessage => type == kNotificationTypeMessage;

  /// A silent MLS commit/welcome sync nudge.
  bool get isMessageSync => type == kNotificationTypeMessageSync;

  /// A silent read-receipt ("Seen") nudge.
  bool get isMessageRead => type == kNotificationTypeMessageRead;

  /// The inbox was marked seen on another of this user's devices.
  bool get isBadgeSync => type == kNotificationTypeBadgeSync;

  /// A group chat push or its silent sync nudge (the group id is in
  /// [conversationId]).
  bool get isGroupNudge => isGroupNotificationType(type);

  /// A group chat push that shows a banner (a new message, not a sync).
  bool get isGroupMessage => type == kNotificationTypeGroupMessage;

  /// Any direct-message push or silent messaging nudge (message, sync, read).
  bool get isMessagingNudge => isMessage || isMessageSync || isMessageRead;

  /// App location to open on tap (see [notificationLocation]).
  String? get location => notificationLocation(
    type: type,
    postId: postId,
    actorId: actorId,
    conversationId: conversationId,
    beaconId: beaconId,
    communityId: communityId,
  );

  factory PushMessage.fromData(Map<String, dynamic> data) {
    String field(String key) => data[key] is String ? data[key] as String : '';
    return PushMessage(
      type: field('type'),
      notificationId: field('notificationId'),
      postId: field('postId'),
      actorId: field('actorId'),
      conversationId: field('conversationId'),
      beaconId: field('beaconId'),
      communityId: field('communityId'),
      messageId: field('messageId'),
    );
  }
}

/// The push platform surface, behind an interface so tests never touch
/// platform channels. Supports iOS, Android, and Web (FCM Web Push).
abstract class PushMessaging {
  /// iOS, Android, and Web (when enabled).
  bool get supported;

  /// The platform reported to RegisterDevice; unspecified when unsupported.
  DevicePlatform get platform;

  Future<PushPermission> permission();

  /// Shows the OS permission dialog (call from an explicit user action).
  Future<PushPermission> requestPermission();

  /// Opens the app's page in the system settings, the only place where a
  /// [PushPermission.denied] can be undone. False where there is no such page
  /// (the web).
  bool get canOpenSettings;
  Future<void> openSettings();

  /// The current FCM registration token, or null when unavailable.
  Future<String?> token();

  Stream<String> get onTokenRefresh;

  /// Invalidates this installation's FCM token (sign-out), so a signed-out
  /// device can never be pushed to with the old registration. Best effort.
  Future<void> deleteToken();

  /// Messages received while the app is in the foreground (the OS shows no
  /// banner for these).
  Stream<PushMessage> get onForegroundMessage;

  /// A notification tapped while the app was in the background.
  Stream<PushMessage> get onOpenedApp;

  /// The notification that launched the app from terminated state, once.
  Future<PushMessage?> initialMessage();
}

/// [PushMessaging] over `firebase_messaging`.
class FirebasePushMessaging implements PushMessaging {
  FirebasePushMessaging({
    FirebaseMessaging? messaging,
    this.enabled = true,
    this.webVapidKey = '',
  }) : _messaging = messaging;

  /// FCM has no local emulator. Disable it for the local demo project.
  final bool enabled;

  /// Optional Web Push VAPID public key (`--dart-define=FIREBASE_WEB_VAPID_KEY=...`).
  final String webVapidKey;

  FirebaseMessaging? _messaging;
  FirebaseMessaging get _m => _messaging ??= FirebaseMessaging.instance;

  @override
  bool get supported =>
      enabled &&
      (kIsWeb ||
          defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.android);

  @override
  DevicePlatform get platform {
    if (kIsWeb) return DevicePlatform.DEVICE_PLATFORM_WEB;
    return switch (defaultTargetPlatform) {
      TargetPlatform.iOS => DevicePlatform.DEVICE_PLATFORM_IOS,
      TargetPlatform.android => DevicePlatform.DEVICE_PLATFORM_ANDROID,
      _ => DevicePlatform.DEVICE_PLATFORM_UNSPECIFIED,
    };
  }

  PushPermission _map(AuthorizationStatus status) => switch (status) {
    AuthorizationStatus.authorized ||
    AuthorizationStatus.provisional => PushPermission.granted,
    AuthorizationStatus.denied ||
    AuthorizationStatus.deniedPermanently => PushPermission.denied,
    AuthorizationStatus.notDetermined => PushPermission.notDetermined,
  };

  @override
  Future<PushPermission> permission() async =>
      _map((await _m.getNotificationSettings()).authorizationStatus);

  @override
  Future<PushPermission> requestPermission() async =>
      _map((await _m.requestPermission()).authorizationStatus);

  @override
  bool get canOpenSettings => canOpenSystemSettings;

  @override
  Future<void> openSettings() => openSystemSettings();

  @override
  Future<String?> token() async {
    try {
      if (kIsWeb) {
        return await _m.getToken(
          vapidKey: webVapidKey.isEmpty ? null : webVapidKey,
        );
      }
      return await _m.getToken();
    } on FirebaseException catch (error) {
      // iOS has no APNs token yet (simulator, push not provisioned, first
      // launch), or web has no VAPID/service worker yet: an expected "not
      // available", not a bug to report.
      if (error.code == 'apns-token-not-set' ||
          error.code == 'failed-service-worker-registration' ||
          error.code == 'unsupported-browser') {
        return null;
      }
      rethrow;
    }
  }

  @override
  Stream<String> get onTokenRefresh => _m.onTokenRefresh;

  @override
  Future<void> deleteToken() async {
    try {
      await _m.deleteToken();
    } on FirebaseException catch (error) {
      if (error.code == 'apns-token-not-set') return;
      rethrow;
    }
  }

  @override
  Stream<PushMessage> get onForegroundMessage {
    final delivered = FirebaseMessaging.onMessage.map(
      (m) => PushMessage.fromData(m.data),
    );
    if (!kIsWeb) return delivered;
    return Stream.multi((out) {
      final subs = [
        for (final source in [delivered, serviceWorkerPushes()])
          source.listen(out.add, onError: out.addError),
      ];
      out.onCancel = () => Future.wait([for (final s in subs) s.cancel()]);
    }, isBroadcast: true);
  }

  @override
  Stream<PushMessage> get onOpenedApp => FirebaseMessaging.onMessageOpenedApp
      .map((m) => PushMessage.fromData(m.data));

  @override
  Future<PushMessage?> initialMessage() async {
    final message = await _m.getInitialMessage();
    return message == null ? null : PushMessage.fromData(message.data);
  }
}
