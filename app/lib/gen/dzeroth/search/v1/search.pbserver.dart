// This is a generated file - do not edit.
//
// Generated from dzeroth/search/v1/search.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:async' as $async;
import 'dart:core' as $core;

import 'package:protobuf/protobuf.dart' as $pb;

import 'search.pb.dart' as $7;
import 'search.pbjson.dart';

export 'search.pb.dart';

abstract class SearchServiceBase extends $pb.GeneratedService {
  $async.Future<$7.SearchPeopleResponse> searchPeople(
      $pb.ServerContext ctx, $7.SearchPeopleRequest request);
  $async.Future<$7.SearchPostsResponse> searchPosts(
      $pb.ServerContext ctx, $7.SearchPostsRequest request);
  $async.Future<$7.GetTrendsResponse> getTrends(
      $pb.ServerContext ctx, $7.GetTrendsRequest request);
  $async.Future<$7.SearchListsResponse> searchLists(
      $pb.ServerContext ctx, $7.SearchListsRequest request);
  $async.Future<$7.SearchCommunitiesResponse> searchCommunities(
      $pb.ServerContext ctx, $7.SearchCommunitiesRequest request);
  $async.Future<$7.ExploreMediaResponse> exploreMedia(
      $pb.ServerContext ctx, $7.ExploreMediaRequest request);
  $async.Future<$7.ExplorePostsResponse> explorePosts(
      $pb.ServerContext ctx, $7.ExplorePostsRequest request);
  $async.Future<$7.ExploreFeedResponse> exploreFeed(
      $pb.ServerContext ctx, $7.ExploreFeedRequest request);
  $async.Future<$7.MarkNotInterestedResponse> markNotInterested(
      $pb.ServerContext ctx, $7.MarkNotInterestedRequest request);

  $pb.GeneratedMessage createRequest($core.String methodName) {
    switch (methodName) {
      case 'SearchPeople':
        return $7.SearchPeopleRequest();
      case 'SearchPosts':
        return $7.SearchPostsRequest();
      case 'GetTrends':
        return $7.GetTrendsRequest();
      case 'SearchLists':
        return $7.SearchListsRequest();
      case 'SearchCommunities':
        return $7.SearchCommunitiesRequest();
      case 'ExploreMedia':
        return $7.ExploreMediaRequest();
      case 'ExplorePosts':
        return $7.ExplorePostsRequest();
      case 'ExploreFeed':
        return $7.ExploreFeedRequest();
      case 'MarkNotInterested':
        return $7.MarkNotInterestedRequest();
      default:
        throw $core.ArgumentError('Unknown method: $methodName');
    }
  }

  $async.Future<$pb.GeneratedMessage> handleCall($pb.ServerContext ctx,
      $core.String methodName, $pb.GeneratedMessage request) {
    switch (methodName) {
      case 'SearchPeople':
        return searchPeople(ctx, request as $7.SearchPeopleRequest);
      case 'SearchPosts':
        return searchPosts(ctx, request as $7.SearchPostsRequest);
      case 'GetTrends':
        return getTrends(ctx, request as $7.GetTrendsRequest);
      case 'SearchLists':
        return searchLists(ctx, request as $7.SearchListsRequest);
      case 'SearchCommunities':
        return searchCommunities(ctx, request as $7.SearchCommunitiesRequest);
      case 'ExploreMedia':
        return exploreMedia(ctx, request as $7.ExploreMediaRequest);
      case 'ExplorePosts':
        return explorePosts(ctx, request as $7.ExplorePostsRequest);
      case 'ExploreFeed':
        return exploreFeed(ctx, request as $7.ExploreFeedRequest);
      case 'MarkNotInterested':
        return markNotInterested(ctx, request as $7.MarkNotInterestedRequest);
      default:
        throw $core.ArgumentError('Unknown method: $methodName');
    }
  }

  $core.Map<$core.String, $core.dynamic> get $json => SearchServiceBase$json;
  $core.Map<$core.String, $core.Map<$core.String, $core.dynamic>>
      get $messageJson => SearchServiceBase$messageJson;
}
