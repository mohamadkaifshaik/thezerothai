// This is a generated file - do not edit.
//
// Generated from dzeroth/rankings/v1/rankings.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:async' as $async;
import 'dart:core' as $core;

import 'package:protobuf/protobuf.dart' as $pb;

import 'rankings.pb.dart' as $2;
import 'rankings.pbjson.dart';

export 'rankings.pb.dart';

abstract class RankingServiceBase extends $pb.GeneratedService {
  $async.Future<$2.GetLeaderboardResponse> getLeaderboard(
      $pb.ServerContext ctx, $2.GetLeaderboardRequest request);
  $async.Future<$2.GetCreatorBreakdownResponse> getCreatorBreakdown(
      $pb.ServerContext ctx, $2.GetCreatorBreakdownRequest request);
  $async.Future<$2.SetRankingRegionResponse> setRankingRegion(
      $pb.ServerContext ctx, $2.SetRankingRegionRequest request);
  $async.Future<$2.ClearRankingRegionResponse> clearRankingRegion(
      $pb.ServerContext ctx, $2.ClearRankingRegionRequest request);
  $async.Future<$2.RecordContentSignalResponse> recordContentSignal(
      $pb.ServerContext ctx, $2.RecordContentSignalRequest request);

  $pb.GeneratedMessage createRequest($core.String methodName) {
    switch (methodName) {
      case 'GetLeaderboard':
        return $2.GetLeaderboardRequest();
      case 'GetCreatorBreakdown':
        return $2.GetCreatorBreakdownRequest();
      case 'SetRankingRegion':
        return $2.SetRankingRegionRequest();
      case 'ClearRankingRegion':
        return $2.ClearRankingRegionRequest();
      case 'RecordContentSignal':
        return $2.RecordContentSignalRequest();
      default:
        throw $core.ArgumentError('Unknown method: $methodName');
    }
  }

  $async.Future<$pb.GeneratedMessage> handleCall($pb.ServerContext ctx,
      $core.String methodName, $pb.GeneratedMessage request) {
    switch (methodName) {
      case 'GetLeaderboard':
        return getLeaderboard(ctx, request as $2.GetLeaderboardRequest);
      case 'GetCreatorBreakdown':
        return getCreatorBreakdown(
            ctx, request as $2.GetCreatorBreakdownRequest);
      case 'SetRankingRegion':
        return setRankingRegion(ctx, request as $2.SetRankingRegionRequest);
      case 'ClearRankingRegion':
        return clearRankingRegion(ctx, request as $2.ClearRankingRegionRequest);
      case 'RecordContentSignal':
        return recordContentSignal(
            ctx, request as $2.RecordContentSignalRequest);
      default:
        throw $core.ArgumentError('Unknown method: $methodName');
    }
  }

  $core.Map<$core.String, $core.dynamic> get $json => RankingServiceBase$json;
  $core.Map<$core.String, $core.Map<$core.String, $core.dynamic>>
      get $messageJson => RankingServiceBase$messageJson;
}
