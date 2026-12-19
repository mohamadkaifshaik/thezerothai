//
//  Generated code. Do not modify.
//  source: dzeroth/moderation/v1/challenges.proto
//

import "package:connectrpc/connect.dart" as connect;
import "challenges.pb.dart" as dzerothmoderationv1challenges;
import "challenges.connect.spec.dart" as specs;

extension type ChallengeServiceClient (connect.Transport _transport) {
  /// Open a classification challenge on a visible post (FEATURE_CONTENT_CHALLENGES).
  /// Rate limited to 2 challenges/day per user and at most 1 active challenge per post.
  Future<dzerothmoderationv1challenges.CreateChallengeResponse> createChallenge(
    dzerothmoderationv1challenges.CreateChallengeRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.ChallengeService.createChallenge,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Post author responds during AUTHOR_RESPONSE: accepting proposed_label upholds immediately;
  /// disputing advances the challenge to PEER_VALIDATION.
  Future<dzerothmoderationv1challenges.RespondToChallengeResponse> respondToChallenge(
    dzerothmoderationv1challenges.RespondToChallengeRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.ChallengeService.respondToChallenge,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Sampled high-reliability peer reviewer votes during PEER_VALIDATION.
  /// Quorum (3 votes) either resolves on >= 2/3 consensus or escalates to OPERATOR_REVIEW.
  Future<dzerothmoderationv1challenges.VoteChallengeResponse> voteChallenge(
    dzerothmoderationv1challenges.VoteChallengeRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.ChallengeService.voteChallenge,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// User-visible open moderation log for one post (reports summary, challenges, labels, outcomes).
  /// Sanitized: never exposes reporter, challenger, or voter UIDs.
  Future<dzerothmoderationv1challenges.GetPostModLogResponse> getPostModLog(
    dzerothmoderationv1challenges.GetPostModLogRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.ChallengeService.getPostModLog,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Pending PEER_VALIDATION challenges assigned to the caller.
  Future<dzerothmoderationv1challenges.ListPendingChallengesResponse> listPendingChallenges(
    dzerothmoderationv1challenges.ListPendingChallengesRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.ChallengeService.listPendingChallenges,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }
}
