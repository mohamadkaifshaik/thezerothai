import '../../../gen/dzeroth/moderation/v1/challenges.pb.dart' as pb;
import '../../../gen/dzeroth/posts/v1/posts.pbenum.dart';
import '../../posts/domain/content_label.dart';

/// What a step of a post's log is drawn as.
enum PostLogMark { label, challenge, author, moderator, waiting }

/// One step of a post's log in plain words. A role, never a person.
class PostLogStep {
  const PostLogStep(this.mark, this.title, {this.detail = '', this.at});

  final PostLogMark mark;
  final String title;

  /// Empty when the entry says no more.
  final String detail;

  /// Null for what is still to come.
  final DateTime? at;
}

/// The log as a timeline, oldest first; an open challenge ends it with who is
/// asked now. The server's own English line is never shown.
List<PostLogStep> postLogSteps(pb.GetPostModLogResponse log) => [
  for (final entry in log.entries.reversed) _step(entry),
  if (log.hasActiveChallenge()) ?_waiting(log.activeChallenge.stage),
];

String _name(ContentLabel label) =>
    PostContentLabel.fromWire(label).displayLabel;

PostLogStep _step(pb.ModLogEntry e) {
  final at = e.hasCreatedAt() ? e.createdAt.toDateTime().toLocal() : null;
  final labelled = e.label != ContentLabel.CONTENT_LABEL_UNSPECIFIED;
  final by = _by(e);
  return switch (e.kind) {
    pb.ModLogKind.MOD_LOG_KIND_LABEL_SET => PostLogStep(
      PostLogMark.label,
      labelled ? 'Label set to ${_name(e.label)}' : 'Label set',
      at: at,
    ),
    pb.ModLogKind.MOD_LOG_KIND_CHALLENGE_OPENED => PostLogStep(
      PostLogMark.challenge,
      'Challenged by a reader',
      detail: labelled ? 'They say it should be ${_name(e.label)}' : '',
      at: at,
    ),
    pb.ModLogKind.MOD_LOG_KIND_AUTHOR_REPLIED => PostLogStep(
      PostLogMark.author,
      'Author replied',
      detail: e.text.isEmpty ? 'They stand by the label' : e.text,
      at: at,
    ),
    pb.ModLogKind.MOD_LOG_KIND_CHALLENGE_RESOLVED => PostLogStep(
      PostLogMark.label,
      !labelled
          ? 'Challenge settled'
          : e.labelChanged
          ? 'Label changed to ${_name(e.label)}'
          : 'Label stays ${_name(e.label)}',
      detail: by,
      at: at,
    ),
    pb.ModLogKind.MOD_LOG_KIND_LOCKDOWN => PostLogStep(
      PostLogMark.moderator,
      'Held back while it is checked',
      detail: 'Decided by a moderator',
      at: at,
    ),
    pb.ModLogKind.MOD_LOG_KIND_TAKEDOWN => PostLogStep(
      PostLogMark.moderator,
      'Post removed',
      detail: 'Decided by a moderator',
      at: at,
    ),
    pb.ModLogKind.MOD_LOG_KIND_RESTORED => PostLogStep(
      PostLogMark.moderator,
      'Post restored',
      detail: 'Decided by a moderator',
      at: at,
    ),
    _ => PostLogStep(PostLogMark.moderator, 'Something changed', at: at),
  };
}

String _by(pb.ModLogEntry e) => switch (e.decidedBy) {
  pb.ModLogDecider.MOD_LOG_DECIDER_AUTHOR => 'Accepted by the author',
  // The winning side first.
  pb.ModLogDecider.MOD_LOG_DECIDER_READERS =>
    e.labelChanged
        ? 'By reader vote, ${e.upholdVotes} to ${e.rejectVotes}'
        : 'By reader vote, ${e.rejectVotes} to ${e.upholdVotes}',
  pb.ModLogDecider.MOD_LOG_DECIDER_MODERATOR => 'Decided by a moderator',
  _ => '',
};

PostLogStep? _waiting(pb.ChallengeStage stage) => switch (stage) {
  pb.ChallengeStage.CHALLENGE_STAGE_AUTHOR_RESPONSE => const PostLogStep(
    PostLogMark.waiting,
    'Waiting for the author',
    detail: 'They can accept the change or reply',
  ),
  pb.ChallengeStage.CHALLENGE_STAGE_PEER_VALIDATION => const PostLogStep(
    PostLogMark.waiting,
    'Readers are voting',
    detail: 'A few readers were asked',
  ),
  pb.ChallengeStage.CHALLENGE_STAGE_OPERATOR_REVIEW => const PostLogStep(
    PostLogMark.waiting,
    'A moderator will decide',
  ),
  _ => null,
};
