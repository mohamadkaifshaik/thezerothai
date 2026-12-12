// This is a generated file - do not edit.
//
// Generated from dzeroth/articles/v1/articles.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:async' as $async;
import 'dart:core' as $core;

import 'package:protobuf/protobuf.dart' as $pb;

import 'articles.pb.dart' as $4;
import 'articles.pbjson.dart';

export 'articles.pb.dart';

abstract class ArticleServiceBase extends $pb.GeneratedService {
  $async.Future<$4.GetArticleResponse> getArticle(
      $pb.ServerContext ctx, $4.GetArticleRequest request);
  $async.Future<$4.ListArticlesResponse> listArticles(
      $pb.ServerContext ctx, $4.ListArticlesRequest request);
  $async.Future<$4.SaveArticleResponse> saveArticle(
      $pb.ServerContext ctx, $4.SaveArticleRequest request);
  $async.Future<$4.DeleteArticleResponse> deleteArticle(
      $pb.ServerContext ctx, $4.DeleteArticleRequest request);
  $async.Future<$4.PublishArticleResponse> publishArticle(
      $pb.ServerContext ctx, $4.PublishArticleRequest request);
  $async.Future<$4.UpdateArticleResponse> updateArticle(
      $pb.ServerContext ctx, $4.UpdateArticleRequest request);

  $pb.GeneratedMessage createRequest($core.String methodName) {
    switch (methodName) {
      case 'GetArticle':
        return $4.GetArticleRequest();
      case 'ListArticles':
        return $4.ListArticlesRequest();
      case 'SaveArticle':
        return $4.SaveArticleRequest();
      case 'DeleteArticle':
        return $4.DeleteArticleRequest();
      case 'PublishArticle':
        return $4.PublishArticleRequest();
      case 'UpdateArticle':
        return $4.UpdateArticleRequest();
      default:
        throw $core.ArgumentError('Unknown method: $methodName');
    }
  }

  $async.Future<$pb.GeneratedMessage> handleCall($pb.ServerContext ctx,
      $core.String methodName, $pb.GeneratedMessage request) {
    switch (methodName) {
      case 'GetArticle':
        return getArticle(ctx, request as $4.GetArticleRequest);
      case 'ListArticles':
        return listArticles(ctx, request as $4.ListArticlesRequest);
      case 'SaveArticle':
        return saveArticle(ctx, request as $4.SaveArticleRequest);
      case 'DeleteArticle':
        return deleteArticle(ctx, request as $4.DeleteArticleRequest);
      case 'PublishArticle':
        return publishArticle(ctx, request as $4.PublishArticleRequest);
      case 'UpdateArticle':
        return updateArticle(ctx, request as $4.UpdateArticleRequest);
      default:
        throw $core.ArgumentError('Unknown method: $methodName');
    }
  }

  $core.Map<$core.String, $core.dynamic> get $json => ArticleServiceBase$json;
  $core.Map<$core.String, $core.Map<$core.String, $core.dynamic>>
      get $messageJson => ArticleServiceBase$messageJson;
}
