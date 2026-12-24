/// The server flag (wire name) of the push preferences (F6,
/// `FEATURE_NOTIFICATION_PREFS`). `GetNotificationPrefs` and
/// `UpdateNotificationPrefs` also need `notifications`.
const kFeatureNotificationPrefs = 'notification_prefs';

/// One push group of `NotificationPrefs`, in the order Settings lists them.
enum NotificationPrefsGroup {
  plans('Plans', 'Requests, answers, and changes to time or place'),
  mentionsReplies('Mentions and replies', 'Mentions, replies and quotes'),
  likesReposts('Likes and reposts', 'Likes and reposts of your posts'),
  followers('Followers', 'New followers and follow requests'),
  communities(
    'Communities',
    'Join requests you can approve, and decisions on your requests and posts',
  ),
  messages('Messages', 'New messages in your chats');

  const NotificationPrefsGroup(this.label, this.description);

  final String label;
  final String description;
}

/// Push on or off per group, **as the server answered** (Get or Update). A
/// save always sends every group, so it is built from this value and never
/// from defaults (`UpdateNotificationPrefs` is a full replace and a missing
/// group would be off).
///
/// [serverExtras] keeps the groups this build does not know: the unknown
/// fields of the server's `NotificationPrefs`, encoded as they came. A save
/// sends them back unchanged, so a group the server adds later is never
/// switched off by an older build. It is opaque here and not part of
/// equality (two values with the same known groups are the same choice).
class NotificationPushPrefs {
  const NotificationPushPrefs({
    required this.plans,
    required this.mentionsReplies,
    required this.likesReposts,
    required this.followers,
    required this.messages,
    this.communities = true,
    this.quietHours,
    this.pausedUntil,
    this.serverExtras,
  });

  final bool plans;
  final bool mentionsReplies;
  final bool likesReposts;
  final bool followers;
  final bool messages;

  /// Community activity (join requests and decisions). A change to the
  /// caller's own standing in a community is always pushed.
  final bool communities;

  /// No visible push in this daily window; null when off.
  final QuietHours? quietHours;

  /// No visible push until this time; null when not paused. Rows still
  /// arrive in the list either way.
  final DateTime? pausedUntil;

  /// Paused at [now].
  bool pausedAt(DateTime now) =>
      pausedUntil != null && pausedUntil!.isAfter(now);

  /// The server's unknown groups, wire-encoded; null when it sent none.
  final List<int>? serverExtras;

  bool isOn(NotificationPrefsGroup group) => switch (group) {
    NotificationPrefsGroup.plans => plans,
    NotificationPrefsGroup.mentionsReplies => mentionsReplies,
    NotificationPrefsGroup.likesReposts => likesReposts,
    NotificationPrefsGroup.followers => followers,
    NotificationPrefsGroup.communities => communities,
    NotificationPrefsGroup.messages => messages,
  };

  /// These values with [group] set to [on]; every other group unchanged.
  NotificationPushPrefs withGroup(NotificationPrefsGroup group, bool on) =>
      NotificationPushPrefs(
        plans: group == NotificationPrefsGroup.plans ? on : plans,
        mentionsReplies: group == NotificationPrefsGroup.mentionsReplies
            ? on
            : mentionsReplies,
        likesReposts: group == NotificationPrefsGroup.likesReposts
            ? on
            : likesReposts,
        followers: group == NotificationPrefsGroup.followers ? on : followers,
        messages: group == NotificationPrefsGroup.messages ? on : messages,
        communities: group == NotificationPrefsGroup.communities
            ? on
            : communities,
        quietHours: quietHours,
        pausedUntil: pausedUntil,
        serverExtras: serverExtras,
      );

  /// These values with the quiet hours set to [quiet] (null turns them off).
  NotificationPushPrefs withQuietHours(QuietHours? quiet) =>
      _copy(quietHours: () => quiet);

  /// These values paused until [until] (null resumes).
  NotificationPushPrefs withPausedUntil(DateTime? until) =>
      _copy(pausedUntil: () => until);

  NotificationPushPrefs _copy({
    QuietHours? Function()? quietHours,
    DateTime? Function()? pausedUntil,
  }) => NotificationPushPrefs(
    plans: plans,
    mentionsReplies: mentionsReplies,
    likesReposts: likesReposts,
    followers: followers,
    messages: messages,
    communities: communities,
    quietHours: quietHours == null ? this.quietHours : quietHours(),
    pausedUntil: pausedUntil == null ? this.pausedUntil : pausedUntil(),
    serverExtras: serverExtras,
  );

  @override
  bool operator ==(Object other) =>
      other is NotificationPushPrefs &&
      other.plans == plans &&
      other.mentionsReplies == mentionsReplies &&
      other.likesReposts == likesReposts &&
      other.followers == followers &&
      other.messages == messages &&
      other.communities == communities &&
      other.quietHours == quietHours &&
      other.pausedUntil == pausedUntil;

  @override
  int get hashCode => Object.hash(
    plans,
    mentionsReplies,
    likesReposts,
    followers,
    messages,
    communities,
    quietHours,
    pausedUntil,
  );

  @override
  String toString() =>
      'NotificationPushPrefs(plans: $plans, mentionsReplies: $mentionsReplies, '
      'likesReposts: $likesReposts, followers: $followers, '
      'messages: $messages, communities: $communities, '
      'quietHours: $quietHours, pausedUntil: $pausedUntil)';
}

/// A daily window with no visible push: [startMinute] (inclusive) to
/// [endMinute] (exclusive) after local midnight in [timeZone]; crosses
/// midnight when the end is earlier than the start.
class QuietHours {
  const QuietHours({
    required this.startMinute,
    required this.endMinute,
    required this.timeZone,
  });

  /// 22:00 to 07:00, the window offered when quiet hours are first turned on.
  factory QuietHours.night(String timeZone) =>
      QuietHours(startMinute: 22 * 60, endMinute: 7 * 60, timeZone: timeZone);

  final int startMinute;
  final int endMinute;

  /// An IANA zone, or a fixed offset `UTC+05:30` ([fixedOffsetZone]).
  final String timeZone;

  @override
  bool operator ==(Object other) =>
      other is QuietHours &&
      other.startMinute == startMinute &&
      other.endMinute == endMinute &&
      other.timeZone == timeZone;

  @override
  int get hashCode => Object.hash(startMinute, endMinute, timeZone);

  @override
  String toString() => 'QuietHours($startMinute-$endMinute $timeZone)';
}

/// The device's current UTC offset as the server's fixed-offset zone
/// (`UTC+05:30`, `UTC-03:00`): the app cannot read an IANA zone name. A
/// daylight-saving change moves the window by an hour until the next save.
String fixedOffsetZone(Duration offset) {
  final sign = offset.isNegative ? '-' : '+';
  final minutes = offset.inMinutes.abs();
  String two(int n) => n.toString().padLeft(2, '0');
  return 'UTC$sign${two(minutes ~/ 60)}:${two(minutes % 60)}';
}

/// The longest pause the server accepts.
const kMaxNotificationPause = Duration(days: 30);
