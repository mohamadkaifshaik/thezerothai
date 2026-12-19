// This is a generated file - do not edit.
//
// Generated from dzeroth/posts/v1/posts.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:async' as $async;
import 'dart:core' as $core;

import 'package:protobuf/protobuf.dart' as $pb;

import 'posts.pb.dart' as $4;
import 'posts.pbjson.dart';

export 'posts.pb.dart';

abstract class PostServiceBase extends $pb.GeneratedService {
  $async.Future<$4.CreatePostResponse> createPost(
      $pb.ServerContext ctx, $4.CreatePostRequest request);
  $async.Future<$4.DeletePostResponse> deletePost(
      $pb.ServerContext ctx, $4.DeletePostRequest request);
  $async.Future<$4.GetPostResponse> getPost(
      $pb.ServerContext ctx, $4.GetPostRequest request);
  $async.Future<$4.GetThreadResponse> getThread(
      $pb.ServerContext ctx, $4.GetThreadRequest request);
  $async.Future<$4.ListSubRepliesResponse> listSubReplies(
      $pb.ServerContext ctx, $4.ListSubRepliesRequest request);
  $async.Future<$4.SchedulePostResponse> schedulePost(
      $pb.ServerContext ctx, $4.SchedulePostRequest request);
  $async.Future<$4.ListScheduledPostsResponse> listScheduledPosts(
      $pb.ServerContext ctx, $4.ListScheduledPostsRequest request);
  $async.Future<$4.CancelScheduledPostResponse> cancelScheduledPost(
      $pb.ServerContext ctx, $4.CancelScheduledPostRequest request);
  $async.Future<$4.PublishScheduledPostNowResponse> publishScheduledPostNow(
      $pb.ServerContext ctx, $4.PublishScheduledPostNowRequest request);
  $async.Future<$4.UpdateScheduledPostResponse> updateScheduledPost(
      $pb.ServerContext ctx, $4.UpdateScheduledPostRequest request);
  $async.Future<$4.GetPostCountersResponse> getPostCounters(
      $pb.ServerContext ctx, $4.GetPostCountersRequest request);
  $async.Future<$4.SetReplyHiddenResponse> setReplyHidden(
      $pb.ServerContext ctx, $4.SetReplyHiddenRequest request);

  $pb.GeneratedMessage createRequest($core.String methodName) {
    switch (methodName) {
      case 'CreatePost':
        return $4.CreatePostRequest();
      case 'DeletePost':
        return $4.DeletePostRequest();
      case 'GetPost':
        return $4.GetPostRequest();
      case 'GetThread':
        return $4.GetThreadRequest();
      case 'ListSubReplies':
        return $4.ListSubRepliesRequest();
      case 'SchedulePost':
        return $4.SchedulePostRequest();
      case 'ListScheduledPosts':
        return $4.ListScheduledPostsRequest();
      case 'CancelScheduledPost':
        return $4.CancelScheduledPostRequest();
      case 'PublishScheduledPostNow':
        return $4.PublishScheduledPostNowRequest();
      case 'UpdateScheduledPost':
        return $4.UpdateScheduledPostRequest();
      case 'GetPostCounters':
        return $4.GetPostCountersRequest();
      case 'SetReplyHidden':
        return $4.SetReplyHiddenRequest();
      default:
        throw $core.ArgumentError('Unknown method: $methodName');
    }
  }

  $async.Future<$pb.GeneratedMessage> handleCall($pb.ServerContext ctx,
      $core.String methodName, $pb.GeneratedMessage request) {
    switch (methodName) {
      case 'CreatePost':
        return createPost(ctx, request as $4.CreatePostRequest);
      case 'DeletePost':
        return deletePost(ctx, request as $4.DeletePostRequest);
      case 'GetPost':
        return getPost(ctx, request as $4.GetPostRequest);
      case 'GetThread':
        return getThread(ctx, request as $4.GetThreadRequest);
      case 'ListSubReplies':
        return listSubReplies(ctx, request as $4.ListSubRepliesRequest);
      case 'SchedulePost':
        return schedulePost(ctx, request as $4.SchedulePostRequest);
      case 'ListScheduledPosts':
        return listScheduledPosts(ctx, request as $4.ListScheduledPostsRequest);
      case 'CancelScheduledPost':
        return cancelScheduledPost(
            ctx, request as $4.CancelScheduledPostRequest);
      case 'PublishScheduledPostNow':
        return publishScheduledPostNow(
            ctx, request as $4.PublishScheduledPostNowRequest);
      case 'UpdateScheduledPost':
        return updateScheduledPost(
            ctx, request as $4.UpdateScheduledPostRequest);
      case 'GetPostCounters':
        return getPostCounters(ctx, request as $4.GetPostCountersRequest);
      case 'SetReplyHidden':
        return setReplyHidden(ctx, request as $4.SetReplyHiddenRequest);
      default:
        throw $core.ArgumentError('Unknown method: $methodName');
    }
  }

  $core.Map<$core.String, $core.dynamic> get $json => PostServiceBase$json;
  $core.Map<$core.String, $core.Map<$core.String, $core.dynamic>>
      get $messageJson => PostServiceBase$messageJson;
}
