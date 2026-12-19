//
//  Generated code. Do not modify.
//  source: dzeroth/moderation/v1/challenges.proto
//

import "package:connectrpc/connect.dart" as connect;
import "challenges.pb.dart" as dzerothmoderationv1challenges;

abstract final class ChallengeService {
  /// Fully-qualified name of the ChallengeService service.
  static const name = 'dzeroth.moderation.v1.ChallengeService';

  /// Open a classification challenge on a visible post (FEATURE_CONTENT_CHALLENGES).
  /// Rate limited to 2 challenges/day per user and at most 1 active challenge per post.
  static const createChallenge = connect.Spec(
    '/$name/CreateChallenge',
    connect.StreamType.unary,
    dzerothmoderationv1challenges.CreateChallengeRequest.new,
    dzerothmoderationv1challenges.CreateChallengeResponse.new,
  );

  /// Post author responds during AUTHOR_RESPONSE: accepting proposed_label upholds immediately;
  /// disputing advances the challenge to PEER_VALIDATION.
  static const respondToChallenge = connect.Spec(
    '/$name/RespondToChallenge',
    connect.StreamType.unary,
    dzerothmoderationv1challenges.RespondToChallengeRequest.new,
    dzerothmoderationv1challenges.RespondToChallengeResponse.new,
  );

  /// Sampled high-reliability peer reviewer votes during PEER_VALIDATION.
  /// Quorum (3 votes) either resolves on >= 2/3 consensus or escalates to OPERATOR_REVIEW.
  static const voteChallenge = connect.Spec(
    '/$name/VoteChallenge',
    connect.StreamType.unary,
    dzerothmoderationv1challenges.VoteChallengeRequest.new,
    dzerothmoderationv1challenges.VoteChallengeResponse.new,
  );

  /// User-visible open moderation log for one post (reports summary, challenges, labels, outcomes).
  /// Sanitized: never exposes reporter, challenger, or voter UIDs.
  static const getPostModLog = connect.Spec(
    '/$name/GetPostModLog',
    connect.StreamType.unary,
    dzerothmoderationv1challenges.GetPostModLogRequest.new,
    dzerothmoderationv1challenges.GetPostModLogResponse.new,
    idempotency: connect.Idempotency.noSideEffects,
  );

  /// Pending PEER_VALIDATION challenges assigned to the caller.
  static const listPendingChallenges = connect.Spec(
    '/$name/ListPendingChallenges',
    connect.StreamType.unary,
    dzerothmoderationv1challenges.ListPendingChallengesRequest.new,
    dzerothmoderationv1challenges.ListPendingChallengesResponse.new,
    idempotency: connect.Idempotency.noSideEffects,
  );
}
