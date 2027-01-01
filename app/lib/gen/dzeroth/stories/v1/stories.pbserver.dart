// This is a generated file - do not edit.
//
// Generated from dzeroth/stories/v1/stories.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:async' as $async;
import 'dart:core' as $core;

import 'package:protobuf/protobuf.dart' as $pb;

import 'stories.pb.dart' as $2;
import 'stories.pbjson.dart';

export 'stories.pb.dart';

abstract class StoryServiceBase extends $pb.GeneratedService {
  $async.Future<$2.GetStoryResponse> getStory(
      $pb.ServerContext ctx, $2.GetStoryRequest request);
  $async.Future<$2.AddStoryNodeResponse> addStoryNode(
      $pb.ServerContext ctx, $2.AddStoryNodeRequest request);
  $async.Future<$2.VoteStoryNodeResponse> voteStoryNode(
      $pb.ServerContext ctx, $2.VoteStoryNodeRequest request);
  $async.Future<$2.ReportStoryNodeResponse> reportStoryNode(
      $pb.ServerContext ctx, $2.ReportStoryNodeRequest request);
  $async.Future<$2.GetContributorStatsResponse> getContributorStats(
      $pb.ServerContext ctx, $2.GetContributorStatsRequest request);
  $async.Future<$2.ListMyStoryNodesResponse> listMyStoryNodes(
      $pb.ServerContext ctx, $2.ListMyStoryNodesRequest request);
  $async.Future<$2.RecordStoryReadResponse> recordStoryRead(
      $pb.ServerContext ctx, $2.RecordStoryReadRequest request);
  $async.Future<$2.ListNotesToRateResponse> listNotesToRate(
      $pb.ServerContext ctx, $2.ListNotesToRateRequest request);

  $pb.GeneratedMessage createRequest($core.String methodName) {
    switch (methodName) {
      case 'GetStory':
        return $2.GetStoryRequest();
      case 'AddStoryNode':
        return $2.AddStoryNodeRequest();
      case 'VoteStoryNode':
        return $2.VoteStoryNodeRequest();
      case 'ReportStoryNode':
        return $2.ReportStoryNodeRequest();
      case 'GetContributorStats':
        return $2.GetContributorStatsRequest();
      case 'ListMyStoryNodes':
        return $2.ListMyStoryNodesRequest();
      case 'RecordStoryRead':
        return $2.RecordStoryReadRequest();
      case 'ListNotesToRate':
        return $2.ListNotesToRateRequest();
      default:
        throw $core.ArgumentError('Unknown method: $methodName');
    }
  }

  $async.Future<$pb.GeneratedMessage> handleCall($pb.ServerContext ctx,
      $core.String methodName, $pb.GeneratedMessage request) {
    switch (methodName) {
      case 'GetStory':
        return getStory(ctx, request as $2.GetStoryRequest);
      case 'AddStoryNode':
        return addStoryNode(ctx, request as $2.AddStoryNodeRequest);
      case 'VoteStoryNode':
        return voteStoryNode(ctx, request as $2.VoteStoryNodeRequest);
      case 'ReportStoryNode':
        return reportStoryNode(ctx, request as $2.ReportStoryNodeRequest);
      case 'GetContributorStats':
        return getContributorStats(
            ctx, request as $2.GetContributorStatsRequest);
      case 'ListMyStoryNodes':
        return listMyStoryNodes(ctx, request as $2.ListMyStoryNodesRequest);
      case 'RecordStoryRead':
        return recordStoryRead(ctx, request as $2.RecordStoryReadRequest);
      case 'ListNotesToRate':
        return listNotesToRate(ctx, request as $2.ListNotesToRateRequest);
      default:
        throw $core.ArgumentError('Unknown method: $methodName');
    }
  }

  $core.Map<$core.String, $core.dynamic> get $json => StoryServiceBase$json;
  $core.Map<$core.String, $core.Map<$core.String, $core.dynamic>>
      get $messageJson => StoryServiceBase$messageJson;
}
