// This is a generated file - do not edit.
//
// Generated from dzeroth/moderation/v1/challenges.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:async' as $async;
import 'dart:core' as $core;

import 'package:protobuf/protobuf.dart' as $pb;

import 'challenges.pb.dart' as $2;
import 'challenges.pbjson.dart';

export 'challenges.pb.dart';

abstract class ChallengeServiceBase extends $pb.GeneratedService {
  $async.Future<$2.CreateChallengeResponse> createChallenge(
      $pb.ServerContext ctx, $2.CreateChallengeRequest request);
  $async.Future<$2.RespondToChallengeResponse> respondToChallenge(
      $pb.ServerContext ctx, $2.RespondToChallengeRequest request);
  $async.Future<$2.VoteChallengeResponse> voteChallenge(
      $pb.ServerContext ctx, $2.VoteChallengeRequest request);
  $async.Future<$2.GetPostModLogResponse> getPostModLog(
      $pb.ServerContext ctx, $2.GetPostModLogRequest request);
  $async.Future<$2.ListPendingChallengesResponse> listPendingChallenges(
      $pb.ServerContext ctx, $2.ListPendingChallengesRequest request);

  $pb.GeneratedMessage createRequest($core.String methodName) {
    switch (methodName) {
      case 'CreateChallenge':
        return $2.CreateChallengeRequest();
      case 'RespondToChallenge':
        return $2.RespondToChallengeRequest();
      case 'VoteChallenge':
        return $2.VoteChallengeRequest();
      case 'GetPostModLog':
        return $2.GetPostModLogRequest();
      case 'ListPendingChallenges':
        return $2.ListPendingChallengesRequest();
      default:
        throw $core.ArgumentError('Unknown method: $methodName');
    }
  }

  $async.Future<$pb.GeneratedMessage> handleCall($pb.ServerContext ctx,
      $core.String methodName, $pb.GeneratedMessage request) {
    switch (methodName) {
      case 'CreateChallenge':
        return createChallenge(ctx, request as $2.CreateChallengeRequest);
      case 'RespondToChallenge':
        return respondToChallenge(ctx, request as $2.RespondToChallengeRequest);
      case 'VoteChallenge':
        return voteChallenge(ctx, request as $2.VoteChallengeRequest);
      case 'GetPostModLog':
        return getPostModLog(ctx, request as $2.GetPostModLogRequest);
      case 'ListPendingChallenges':
        return listPendingChallenges(
            ctx, request as $2.ListPendingChallengesRequest);
      default:
        throw $core.ArgumentError('Unknown method: $methodName');
    }
  }

  $core.Map<$core.String, $core.dynamic> get $json => ChallengeServiceBase$json;
  $core.Map<$core.String, $core.Map<$core.String, $core.dynamic>>
      get $messageJson => ChallengeServiceBase$messageJson;
}
