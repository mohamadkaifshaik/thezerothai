// This is a generated file - do not edit.
//
// Generated from dzeroth/engagement/v1/engagement.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:async' as $async;
import 'dart:core' as $core;

import 'package:protobuf/protobuf.dart' as $pb;

import 'engagement.pb.dart' as $4;
import 'engagement.pbjson.dart';

export 'engagement.pb.dart';

abstract class EngagementServiceBase extends $pb.GeneratedService {
  $async.Future<$4.LikePostResponse> likePost(
      $pb.ServerContext ctx, $4.LikePostRequest request);
  $async.Future<$4.UnlikePostResponse> unlikePost(
      $pb.ServerContext ctx, $4.UnlikePostRequest request);
  $async.Future<$4.RepostPostResponse> repostPost(
      $pb.ServerContext ctx, $4.RepostPostRequest request);
  $async.Future<$4.UndoRepostResponse> undoRepost(
      $pb.ServerContext ctx, $4.UndoRepostRequest request);
  $async.Future<$4.AddBookmarkResponse> addBookmark(
      $pb.ServerContext ctx, $4.AddBookmarkRequest request);
  $async.Future<$4.RemoveBookmarkResponse> removeBookmark(
      $pb.ServerContext ctx, $4.RemoveBookmarkRequest request);
  $async.Future<$4.ListBookmarksResponse> listBookmarks(
      $pb.ServerContext ctx, $4.ListBookmarksRequest request);
  $async.Future<$4.ListLikedPostsResponse> listLikedPosts(
      $pb.ServerContext ctx, $4.ListLikedPostsRequest request);
  $async.Future<$4.VotePollResponse> votePoll(
      $pb.ServerContext ctx, $4.VotePollRequest request);
  $async.Future<$4.RecordPostShareResponse> recordPostShare(
      $pb.ServerContext ctx, $4.RecordPostShareRequest request);
  $async.Future<$4.RecordImpressionsResponse> recordImpressions(
      $pb.ServerContext ctx, $4.RecordImpressionsRequest request);

  $pb.GeneratedMessage createRequest($core.String methodName) {
    switch (methodName) {
      case 'LikePost':
        return $4.LikePostRequest();
      case 'UnlikePost':
        return $4.UnlikePostRequest();
      case 'RepostPost':
        return $4.RepostPostRequest();
      case 'UndoRepost':
        return $4.UndoRepostRequest();
      case 'AddBookmark':
        return $4.AddBookmarkRequest();
      case 'RemoveBookmark':
        return $4.RemoveBookmarkRequest();
      case 'ListBookmarks':
        return $4.ListBookmarksRequest();
      case 'ListLikedPosts':
        return $4.ListLikedPostsRequest();
      case 'VotePoll':
        return $4.VotePollRequest();
      case 'RecordPostShare':
        return $4.RecordPostShareRequest();
      case 'RecordImpressions':
        return $4.RecordImpressionsRequest();
      default:
        throw $core.ArgumentError('Unknown method: $methodName');
    }
  }

  $async.Future<$pb.GeneratedMessage> handleCall($pb.ServerContext ctx,
      $core.String methodName, $pb.GeneratedMessage request) {
    switch (methodName) {
      case 'LikePost':
        return likePost(ctx, request as $4.LikePostRequest);
      case 'UnlikePost':
        return unlikePost(ctx, request as $4.UnlikePostRequest);
      case 'RepostPost':
        return repostPost(ctx, request as $4.RepostPostRequest);
      case 'UndoRepost':
        return undoRepost(ctx, request as $4.UndoRepostRequest);
      case 'AddBookmark':
        return addBookmark(ctx, request as $4.AddBookmarkRequest);
      case 'RemoveBookmark':
        return removeBookmark(ctx, request as $4.RemoveBookmarkRequest);
      case 'ListBookmarks':
        return listBookmarks(ctx, request as $4.ListBookmarksRequest);
      case 'ListLikedPosts':
        return listLikedPosts(ctx, request as $4.ListLikedPostsRequest);
      case 'VotePoll':
        return votePoll(ctx, request as $4.VotePollRequest);
      case 'RecordPostShare':
        return recordPostShare(ctx, request as $4.RecordPostShareRequest);
      case 'RecordImpressions':
        return recordImpressions(ctx, request as $4.RecordImpressionsRequest);
      default:
        throw $core.ArgumentError('Unknown method: $methodName');
    }
  }

  $core.Map<$core.String, $core.dynamic> get $json =>
      EngagementServiceBase$json;
  $core.Map<$core.String, $core.Map<$core.String, $core.dynamic>>
      get $messageJson => EngagementServiceBase$messageJson;
}
