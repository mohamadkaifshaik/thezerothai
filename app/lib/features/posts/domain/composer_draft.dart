import 'content_label.dart';
import 'reply_audience.dart';

/// Name of the drafts flag as exposed through `GetMeResponse.enabled_features`
/// (`FEATURE_DRAFTS`). Client-only: no RPC is gated by it. It
/// hides the Drafts button, "Save post?", the Unsent tab and autosave; rows
/// already on the device are kept while it is off. A missing name means off.
/// Never hardcode `'drafts'` anywhere else.
const kFeatureDrafts = 'drafts';

/// How long a draft lives after the user last edited it (founder decision
/// 2026-10-31, security finding L-5). Device-local: the
/// client deletes older drafts on app start and when Drafts opens, and never
/// shows or loads one that is older, even before the purge has run. A
/// scheduled post is server-side, not a draft, and is not affected. Applies
/// whatever the `drafts` flag says.
const kDraftExpiry = Duration(days: 30);

/// Most drafts one account keeps on a device; the 51st
/// removes the oldest.
const kMaxDrafts = 50;

/// Most code points of text a draft keeps (the composer's own limits are
/// lower; this is a storage bound, not a rule).
const kMaxDraftCodePoints = 15000;

/// The poll part of a draft, as plain Dart. It is mapped to the generated
/// `PollDraft` (choices, `duration_minutes`) when the poll builder lands, so
/// the store does not depend on generated code.
class DraftPoll {
  const DraftPoll({required this.choices, required this.durationMinutes});

  /// The choice texts as typed (may include empty rows being edited).
  final List<String> choices;
  final int durationMinutes;

  Map<String, Object?> toJson() => {'c': choices, 'd': durationMinutes};

  /// Null when [json] is not a well-formed poll (a damaged row is shown
  /// without its poll rather than failing the list).
  static DraftPoll? fromJson(Object? json) {
    if (json is! Map) return null;
    final c = json['c'];
    final d = json['d'];
    if (c is! List || d is! int) return null;
    if (c.any((e) => e is! String)) return null;
    return DraftPoll(
      choices: List<String>.unmodifiable(c.cast<String>()),
      durationMinutes: d,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is DraftPoll &&
      other.durationMinutes == durationMinutes &&
      _sameChoices(other.choices, choices);

  @override
  int get hashCode => Object.hash(durationMinutes, Object.hashAll(choices));
}

/// The plan a draft shares, as plain Dart: what its card shows while the post
/// is written. The server puts the live plan on the post.
class DraftPlan {
  const DraftPlan({
    required this.id,
    this.title = '',
    this.activity = 0,
    this.startAt,
    this.communityId = '',
  });

  final String id;

  /// Empty when only the id is known (a page reload of a share link).
  final String title;

  /// The number of the generated `BeaconActivity`.
  final int activity;
  final DateTime? startAt;

  /// The plan's community, or empty for a public plan.
  final String communityId;

  Map<String, Object?> toJson() => {
    'i': id,
    't': title,
    'a': activity,
    if (startAt case final at?) 's': at.toUtc().millisecondsSinceEpoch,
    if (communityId.isNotEmpty) 'c': communityId,
  };

  /// Null when [json] is not a well-formed plan (a damaged row is shown
  /// without it).
  static DraftPlan? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['i'];
    final title = json['t'];
    final activity = json['a'];
    final start = json['s'];
    final community = json['c'];
    if (id is! String || id.isEmpty || title is! String || activity is! int) {
      return null;
    }
    return DraftPlan(
      id: id,
      title: title,
      activity: activity,
      startAt: start is int
          ? DateTime.fromMillisecondsSinceEpoch(start, isUtc: true)
          : null,
      communityId: community is String ? community : '',
    );
  }

  @override
  bool operator ==(Object other) =>
      other is DraftPlan &&
      other.id == id &&
      other.title == title &&
      other.activity == activity &&
      other.startAt == startAt &&
      other.communityId == communityId;

  @override
  int get hashCode => Object.hash(id, title, activity, startAt, communityId);
}

bool _sameChoices(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// One unsent post kept on the device: text, poll, reply
/// audience and disclosure labels. Never photos or GIFs.
class ComposerDraft {
  const ComposerDraft({
    required this.id,
    required this.uid,
    required this.text,
    required this.createdAt,
    required this.updatedAt,
    this.poll,
    this.plan,
    this.replyAudience = ReplyAudience.everyone,
    this.paidPartnership = false,
    this.madeWithAi = false,
    this.contentLabel = PostContentLabel.none,
    this.communityId = '',
  });

  final String id;

  /// The account that wrote it; another account never reads it.
  final String uid;
  final String text;
  final DraftPoll? poll;

  /// Never together with a [poll] (the server refuses it).
  final DraftPlan? plan;
  final ReplyAudience replyAudience;
  final bool paidPartnership;
  final bool madeWithAi;
  final PostContentLabel contentLabel;

  /// The community the post was going into, or empty for
  /// Everyone. The id only: the name is read from the caller's communities when
  /// the draft opens, and a community the caller is not in is dropped then.
  final String communityId;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Nothing worth keeping: no text (after trimming) and no poll choice text.
  bool get isEmpty =>
      text.trim().isEmpty &&
      (poll == null || poll!.choices.every((c) => c.trim().isEmpty));

  ComposerDraft copyWith({
    String? text,
    DraftPoll? poll,
    bool clearPoll = false,
    DraftPlan? plan,
    bool clearPlan = false,
    ReplyAudience? replyAudience,
    bool? paidPartnership,
    bool? madeWithAi,
    PostContentLabel? contentLabel,
    String? communityId,
    DateTime? updatedAt,
  }) => ComposerDraft(
    id: id,
    uid: uid,
    text: text ?? this.text,
    poll: clearPoll ? null : (poll ?? this.poll),
    plan: clearPlan ? null : (plan ?? this.plan),
    replyAudience: replyAudience ?? this.replyAudience,
    paidPartnership: paidPartnership ?? this.paidPartnership,
    madeWithAi: madeWithAi ?? this.madeWithAi,
    contentLabel: contentLabel ?? this.contentLabel,
    communityId: communityId ?? this.communityId,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  @override
  bool operator ==(Object other) =>
      other is ComposerDraft &&
      other.id == id &&
      other.uid == uid &&
      other.text == text &&
      other.poll == poll &&
      other.plan == plan &&
      other.replyAudience == replyAudience &&
      other.paidPartnership == paidPartnership &&
      other.madeWithAi == madeWithAi &&
      other.contentLabel == contentLabel &&
      other.communityId == communityId &&
      other.createdAt == createdAt &&
      other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(
    id,
    uid,
    text,
    poll,
    plan,
    replyAudience,
    paidPartnership,
    madeWithAi,
    contentLabel,
    communityId,
    createdAt,
    updatedAt,
  );
}
