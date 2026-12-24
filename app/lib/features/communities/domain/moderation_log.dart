import 'package:material_ui/material_ui.dart' show IconData, Icons;

import '../../../gen/dzeroth/common/v1/common.pb.dart' as common;
import '../../../gen/dzeroth/communities/v1/communities.pb.dart' as pb;

typedef _Action = pb.ModerationLogAction;

/// What a line of the log is about, for its filter.
enum ModerationLogKind {
  posts('Posts'),
  people('People'),
  settings('Settings');

  const ModerationLogKind(this.label);

  final String label;
}

/// How much a line weighs. Always beside words, never colour alone.
enum ModerationLogTone { plain, warning, danger }

/// An action this build does not know is under Settings.
ModerationLogKind moderationLogKind(pb.ModerationLogAction action) =>
    switch (action) {
      _Action.MODERATION_LOG_ACTION_HIDE ||
      _Action.MODERATION_LOG_ACTION_RESTORE ||
      _Action.MODERATION_LOG_ACTION_PIN ||
      _Action.MODERATION_LOG_ACTION_UNPIN ||
      _Action.MODERATION_LOG_ACTION_APPROVE_POST ||
      _Action.MODERATION_LOG_ACTION_DECLINE_POST => ModerationLogKind.posts,
      _Action.MODERATION_LOG_ACTION_BAN ||
      _Action.MODERATION_LOG_ACTION_UNBAN ||
      _Action.MODERATION_LOG_ACTION_REMOVE_MEMBER ||
      _Action.MODERATION_LOG_ACTION_APPROVE_REQUEST ||
      _Action.MODERATION_LOG_ACTION_DECLINE_REQUEST ||
      _Action.MODERATION_LOG_ACTION_MAKE_MODERATOR ||
      _Action.MODERATION_LOG_ACTION_REMOVE_MODERATOR ||
      _Action.MODERATION_LOG_ACTION_MODERATOR_LEFT => ModerationLogKind.people,
      _ => ModerationLogKind.settings,
    };

ModerationLogTone moderationLogTone(pb.ModerationLogAction action) =>
    switch (action) {
      _Action.MODERATION_LOG_ACTION_HIDE ||
      _Action.MODERATION_LOG_ACTION_DECLINE_POST => ModerationLogTone.warning,
      _Action.MODERATION_LOG_ACTION_BAN ||
      _Action.MODERATION_LOG_ACTION_REMOVE_MEMBER => ModerationLogTone.danger,
      _ => ModerationLogTone.plain,
    };

IconData moderationLogIcon(pb.ModerationLogAction action) => switch (action) {
  _Action.MODERATION_LOG_ACTION_HIDE => Icons.visibility_off_outlined,
  _Action.MODERATION_LOG_ACTION_RESTORE => Icons.visibility_outlined,
  _Action.MODERATION_LOG_ACTION_BAN => Icons.block,
  _Action.MODERATION_LOG_ACTION_UNBAN ||
  _Action.MODERATION_LOG_ACTION_APPROVE_REQUEST => Icons.how_to_reg_outlined,
  _Action.MODERATION_LOG_ACTION_MAKE_MODERATOR => Icons.shield_outlined,
  _Action.MODERATION_LOG_ACTION_REMOVE_MODERATOR =>
    Icons.remove_moderator_outlined,
  _Action.MODERATION_LOG_ACTION_EDIT => Icons.edit_outlined,
  _Action.MODERATION_LOG_ACTION_MODERATOR_LEFT => Icons.logout,
  _Action.MODERATION_LOG_ACTION_OWNER_HANDOVER => Icons.swap_horiz,
  _Action.MODERATION_LOG_ACTION_REMOVE_MEMBER ||
  _Action.MODERATION_LOG_ACTION_DECLINE_REQUEST => Icons.person_remove_outlined,
  _Action.MODERATION_LOG_ACTION_PIN ||
  _Action.MODERATION_LOG_ACTION_UNPIN => Icons.push_pin_outlined,
  _Action.MODERATION_LOG_ACTION_APPROVE_POST => Icons.check,
  _Action.MODERATION_LOG_ACTION_DECLINE_POST => Icons.close,
  _ => Icons.shield_outlined,
};

/// "Meera hid a post" in pieces: each is its text and whether it is a name.
/// The viewer is "You", a deleted account says so, and what the platform did
/// reads as the platform, never as a person. The log never names a post's
/// author.
List<(String, bool)> moderationLogSegments(
  pb.ModerationLogEntry entry, {
  String? viewerUserId,
}) {
  String person(common.AuthorSnapshot who, {required String you}) =>
      viewerUserId != null && who.userId == viewerUserId
      ? you
      : who.displayName.isNotEmpty
      ? who.displayName
      : '@${who.handle}';
  final actor = entry.actorDeleted
      ? 'Deleted account'
      : entry.hasActor()
      ? person(entry.actor, you: 'You')
      : 'The platform';
  final target = entry.targetDeleted
      ? 'a deleted account'
      : entry.hasTarget()
      ? person(entry.target, you: 'you')
      : 'someone';
  List<(String, bool)> did(String what) => [(actor, true), (' $what', false)];
  List<(String, bool)> didTo(String what, [String after = '']) => [
    (actor, true),
    (' $what ', false),
    (target, true),
    if (after.isNotEmpty) (' $after', false),
  ];
  return switch (entry.action) {
    _Action.MODERATION_LOG_ACTION_HIDE => did('hid a post'),
    _Action.MODERATION_LOG_ACTION_RESTORE => did('restored a post'),
    _Action.MODERATION_LOG_ACTION_BAN => didTo('banned'),
    _Action.MODERATION_LOG_ACTION_UNBAN => didTo('unbanned'),
    _Action.MODERATION_LOG_ACTION_MAKE_MODERATOR => didTo(
      'made',
      'a moderator',
    ),
    _Action.MODERATION_LOG_ACTION_REMOVE_MODERATOR => didTo(
      'removed',
      'as moderator',
    ),
    _Action.MODERATION_LOG_ACTION_EDIT => did('edited the community'),
    _Action.MODERATION_LOG_ACTION_MODERATOR_LEFT => did('left as moderator'),
    _Action.MODERATION_LOG_ACTION_OWNER_HANDOVER =>
      entry.hasTarget() || entry.targetDeleted
          ? [('Ownership moved to ', false), (target, true)]
          : [('The community was archived', false)],
    _Action.MODERATION_LOG_ACTION_REMOVE_MEMBER => didTo('removed'),
    _Action.MODERATION_LOG_ACTION_PIN => did('pinned a post'),
    _Action.MODERATION_LOG_ACTION_UNPIN => did('unpinned a post'),
    _Action.MODERATION_LOG_ACTION_APPROVE_REQUEST => didTo('let in'),
    _Action.MODERATION_LOG_ACTION_DECLINE_REQUEST => didTo(
      'declined the request of',
    ),
    _Action.MODERATION_LOG_ACTION_APPROVE_POST => did('approved a post'),
    _Action.MODERATION_LOG_ACTION_DECLINE_POST => did('declined a post'),
    _ => [('Moderation action', false)],
  };
}
