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

import 'package:fixnum/fixnum.dart' as $fixnum;
import 'package:protobuf/protobuf.dart' as $pb;
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as $3;

import '../../common/v1/common.pb.dart' as $2;
import '../../communities/v1/communities.pb.dart' as $5;
import '../../graph/v1/graph.pb.dart' as $0;
import '../../lists/v1/lists.pb.dart' as $4;
import '../../posts/v1/posts.pb.dart' as $1;
import 'search.pbenum.dart';

export 'package:protobuf/protobuf.dart' show GeneratedMessageGenericExtensions;

export 'search.pbenum.dart';

class SearchPeopleRequest extends $pb.GeneratedMessage {
  factory SearchPeopleRequest({
    $core.String? query,
    $core.int? limit,
  }) {
    final result = SearchPeopleRequest._();
    if (query != null) result.query = query;
    if (limit != null) result.limit = limit;
    return result;
  }

  SearchPeopleRequest._();

  factory SearchPeopleRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SearchPeopleRequest()..mergeFromBuffer(data, registry);
  factory SearchPeopleRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SearchPeopleRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SearchPeopleRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.search.v1'),
      createEmptyInstance: SearchPeopleRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'query')
    ..aI(2, _omitFieldNames ? '' : 'limit')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SearchPeopleRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SearchPeopleRequest copyWith(void Function(SearchPeopleRequest) updates) =>
      super.copyWith((message) => updates(message as SearchPeopleRequest))
          as SearchPeopleRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use SearchPeopleRequest() / SearchPeopleRequest.new instead')
  static SearchPeopleRequest create() => SearchPeopleRequest._();
  static $pb.GeneratedMessage $_createMessage() => SearchPeopleRequest._();
  @$core.override
  SearchPeopleRequest createEmptyInstance() => SearchPeopleRequest._();
  @$core.pragma('dart2js:noInline')
  static SearchPeopleRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SearchPeopleRequest>(
          SearchPeopleRequest.$_createMessage);
  static SearchPeopleRequest? _defaultInstance;

  /// A handle prefix, with or without '@' (grammar in the file comment).
  @$pb.TagNumber(1)
  $core.String get query => $_getSZ(0);
  @$pb.TagNumber(1)
  set query($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasQuery() => $_has(0);
  @$pb.TagNumber(1)
  void clearQuery() => $_clearField(1);

  /// 0 => 10; max 20 (clamped); negative => VALIDATION "limit".
  @$pb.TagNumber(2)
  $core.int get limit => $_getIZ(1);
  @$pb.TagNumber(2)
  set limit($core.int value) => $_setSignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasLimit() => $_has(1);
  @$pb.TagNumber(2)
  void clearLimit() => $_clearField(2);
}

class SearchPeopleResponse extends $pb.GeneratedMessage {
  factory SearchPeopleResponse({
    $core.Iterable<$0.UserListItem>? users,
    $core.bool? unsupportedQuery,
  }) {
    final result = SearchPeopleResponse._();
    if (users != null) result.users.addAll(users);
    if (unsupportedQuery != null) result.unsupportedQuery = unsupportedQuery;
    return result;
  }

  SearchPeopleResponse._();

  factory SearchPeopleResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SearchPeopleResponse()..mergeFromBuffer(data, registry);
  factory SearchPeopleResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SearchPeopleResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SearchPeopleResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.search.v1'),
      createEmptyInstance: SearchPeopleResponse.$_createMessage)
    ..pPM<$0.UserListItem>(1, _omitFieldNames ? '' : 'users',
        subBuilder: $0.UserListItem.$_createMessage)
    ..aOB(2, _omitFieldNames ? '' : 'unsupportedQuery')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SearchPeopleResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SearchPeopleResponse copyWith(void Function(SearchPeopleResponse) updates) =>
      super.copyWith((message) => updates(message as SearchPeopleResponse))
          as SearchPeopleResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use SearchPeopleResponse() / SearchPeopleResponse.new instead')
  static SearchPeopleResponse create() => SearchPeopleResponse._();
  static $pb.GeneratedMessage $_createMessage() => SearchPeopleResponse._();
  @$core.override
  SearchPeopleResponse createEmptyInstance() => SearchPeopleResponse._();
  @$core.pragma('dart2js:noInline')
  static SearchPeopleResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SearchPeopleResponse>(
          SearchPeopleResponse.$_createMessage);
  static SearchPeopleResponse? _defaultInstance;

  /// Handle order; at most limit. Each row has user (a live row: is_private is set) and relationship; since is unset.
  @$pb.TagNumber(1)
  $pb.PbList<$0.UserListItem> get users => $_getList(0);

  /// True when the query is not a handle prefix (users is then empty and nothing was read). Not an error.
  @$pb.TagNumber(2)
  $core.bool get unsupportedQuery => $_getBF(1);
  @$pb.TagNumber(2)
  set unsupportedQuery($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasUnsupportedQuery() => $_has(1);
  @$pb.TagNumber(2)
  void clearUnsupportedQuery() => $_clearField(2);
}

class SearchPostsRequest extends $pb.GeneratedMessage {
  factory SearchPostsRequest({
    $core.String? query,
    SearchTab? tab,
    $core.int? pageSize,
    $core.String? pageToken,
    $core.bool? fromFollowing,
  }) {
    final result = SearchPostsRequest._();
    if (query != null) result.query = query;
    if (tab != null) result.tab = tab;
    if (pageSize != null) result.pageSize = pageSize;
    if (pageToken != null) result.pageToken = pageToken;
    if (fromFollowing != null) result.fromFollowing = fromFollowing;
    return result;
  }

  SearchPostsRequest._();

  factory SearchPostsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SearchPostsRequest()..mergeFromBuffer(data, registry);
  factory SearchPostsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SearchPostsRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SearchPostsRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.search.v1'),
      createEmptyInstance: SearchPostsRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'query')
    ..aE<SearchTab>(2, _omitFieldNames ? '' : 'tab',
        enumValues: SearchTab.values)
    ..aI(3, _omitFieldNames ? '' : 'pageSize')
    ..aOS(4, _omitFieldNames ? '' : 'pageToken')
    ..aOB(5, _omitFieldNames ? '' : 'fromFollowing')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SearchPostsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SearchPostsRequest copyWith(void Function(SearchPostsRequest) updates) =>
      super.copyWith((message) => updates(message as SearchPostsRequest))
          as SearchPostsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use SearchPostsRequest() / SearchPostsRequest.new instead')
  static SearchPostsRequest create() => SearchPostsRequest._();
  static $pb.GeneratedMessage $_createMessage() => SearchPostsRequest._();
  @$core.override
  SearchPostsRequest createEmptyInstance() => SearchPostsRequest._();
  @$core.pragma('dart2js:noInline')
  static SearchPostsRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SearchPostsRequest>(
          SearchPostsRequest.$_createMessage);
  static SearchPostsRequest? _defaultInstance;

  /// One hashtag, with or without '#' (grammar in the file comment).
  @$pb.TagNumber(1)
  $core.String get query => $_getSZ(0);
  @$pb.TagNumber(1)
  set query($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasQuery() => $_has(0);
  @$pb.TagNumber(1)
  void clearQuery() => $_clearField(1);

  /// UNSPECIFIED => TOP.
  @$pb.TagNumber(2)
  SearchTab get tab => $_getN(1);
  @$pb.TagNumber(2)
  set tab(SearchTab value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasTab() => $_has(1);
  @$pb.TagNumber(2)
  void clearTab() => $_clearField(2);

  /// 0 => 20; max 50 (clamped); negative => VALIDATION "page_size". TOP returns at most 20.
  @$pb.TagNumber(3)
  $core.int get pageSize => $_getIZ(2);
  @$pb.TagNumber(3)
  set pageSize($core.int value) => $_setSignedInt32(2, value);
  @$pb.TagNumber(3)
  $core.bool hasPageSize() => $_has(2);
  @$pb.TagNumber(3)
  void clearPageSize() => $_clearField(3);

  /// next_page_token of the previous page for the same query and tab.
  @$pb.TagNumber(4)
  $core.String get pageToken => $_getSZ(3);
  @$pb.TagNumber(4)
  set pageToken($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasPageToken() => $_has(3);
  @$pb.TagNumber(4)
  void clearPageToken() => $_clearField(4);

  /// "People you follow" (F22): keep only posts whose row author the caller follows (a REPOST row counts for the
  /// account that reposted). The caller's own posts are left out. Needs FEATURE_SEARCH_FILTERS (see the file comment).
  /// The following set is the caller's 60 s graph snapshot (at most 5,000 accounts). Every other filter still applies.
  /// Recall limit: TOP filters its one 30-post entry. LATEST and MEDIA scan at most 3 of the tab's query windows per
  /// call, stopping once page_size rows are kept, so a page may be SHORT or EMPTY while next_page_token is non-empty:
  /// keep following it. A page token is bound to this value too: a token from a call with the other value =>
  /// VALIDATION "page_token".
  @$pb.TagNumber(5)
  $core.bool get fromFollowing => $_getBF(4);
  @$pb.TagNumber(5)
  set fromFollowing($core.bool value) => $_setBool(4, value);
  @$pb.TagNumber(5)
  $core.bool hasFromFollowing() => $_has(4);
  @$pb.TagNumber(5)
  void clearFromFollowing() => $_clearField(5);
}

class SearchPostsResponse extends $pb.GeneratedMessage {
  factory SearchPostsResponse({
    $core.Iterable<$1.PostView>? posts,
    $core.String? nextPageToken,
    $core.String? normalizedTag,
    $core.bool? unsupportedQuery,
  }) {
    final result = SearchPostsResponse._();
    if (posts != null) result.posts.addAll(posts);
    if (nextPageToken != null) result.nextPageToken = nextPageToken;
    if (normalizedTag != null) result.normalizedTag = normalizedTag;
    if (unsupportedQuery != null) result.unsupportedQuery = unsupportedQuery;
    return result;
  }

  SearchPostsResponse._();

  factory SearchPostsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SearchPostsResponse()..mergeFromBuffer(data, registry);
  factory SearchPostsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SearchPostsResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SearchPostsResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.search.v1'),
      createEmptyInstance: SearchPostsResponse.$_createMessage)
    ..pPM<$1.PostView>(1, _omitFieldNames ? '' : 'posts',
        subBuilder: $1.PostView.$_createMessage)
    ..aOS(2, _omitFieldNames ? '' : 'nextPageToken')
    ..aOS(3, _omitFieldNames ? '' : 'normalizedTag')
    ..aOB(4, _omitFieldNames ? '' : 'unsupportedQuery')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SearchPostsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SearchPostsResponse copyWith(void Function(SearchPostsResponse) updates) =>
      super.copyWith((message) => updates(message as SearchPostsResponse))
          as SearchPostsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use SearchPostsResponse() / SearchPostsResponse.new instead')
  static SearchPostsResponse create() => SearchPostsResponse._();
  static $pb.GeneratedMessage $_createMessage() => SearchPostsResponse._();
  @$core.override
  SearchPostsResponse createEmptyInstance() => SearchPostsResponse._();
  @$core.pragma('dart2js:noInline')
  static SearchPostsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SearchPostsResponse>(
          SearchPostsResponse.$_createMessage);
  static SearchPostsResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<$1.PostView> get posts => $_getList(0);

  /// "" => no more. Always "" for TOP and for an unsupported query.
  @$pb.TagNumber(2)
  $core.String get nextPageToken => $_getSZ(1);
  @$pb.TagNumber(2)
  set nextPageToken($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasNextPageToken() => $_has(1);
  @$pb.TagNumber(2)
  void clearNextPageToken() => $_clearField(2);

  /// The tag searched, as posts store it (lower-case, NFC, no '#'), e.g. "#Go" and "go" both give "go". Empty when
  /// unsupported_query is true.
  @$pb.TagNumber(3)
  $core.String get normalizedTag => $_getSZ(2);
  @$pb.TagNumber(3)
  set normalizedTag($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasNormalizedTag() => $_has(2);
  @$pb.TagNumber(3)
  void clearNormalizedTag() => $_clearField(3);

  /// True when the query is not a single hashtag (posts is then empty and nothing was read). Not an error.
  @$pb.TagNumber(4)
  $core.bool get unsupportedQuery => $_getBF(3);
  @$pb.TagNumber(4)
  set unsupportedQuery($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasUnsupportedQuery() => $_has(3);
  @$pb.TagNumber(4)
  void clearUnsupportedQuery() => $_clearField(4);
}

class ExploreMediaRequest extends $pb.GeneratedMessage {
  factory ExploreMediaRequest({
    $core.int? pageSize,
    $core.String? pageToken,
  }) {
    final result = ExploreMediaRequest._();
    if (pageSize != null) result.pageSize = pageSize;
    if (pageToken != null) result.pageToken = pageToken;
    return result;
  }

  ExploreMediaRequest._();

  factory ExploreMediaRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ExploreMediaRequest()..mergeFromBuffer(data, registry);
  factory ExploreMediaRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ExploreMediaRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ExploreMediaRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.search.v1'),
      createEmptyInstance: ExploreMediaRequest.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'pageSize')
    ..aOS(2, _omitFieldNames ? '' : 'pageToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ExploreMediaRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ExploreMediaRequest copyWith(void Function(ExploreMediaRequest) updates) =>
      super.copyWith((message) => updates(message as ExploreMediaRequest))
          as ExploreMediaRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use ExploreMediaRequest() / ExploreMediaRequest.new instead')
  static ExploreMediaRequest create() => ExploreMediaRequest._();
  static $pb.GeneratedMessage $_createMessage() => ExploreMediaRequest._();
  @$core.override
  ExploreMediaRequest createEmptyInstance() => ExploreMediaRequest._();
  @$core.pragma('dart2js:noInline')
  static ExploreMediaRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ExploreMediaRequest>(
          ExploreMediaRequest.$_createMessage);
  static ExploreMediaRequest? _defaultInstance;

  /// 0 => 20; max 50 (clamped); negative => VALIDATION "page_size".
  @$pb.TagNumber(1)
  $core.int get pageSize => $_getIZ(0);
  @$pb.TagNumber(1)
  set pageSize($core.int value) => $_setSignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPageSize() => $_has(0);
  @$pb.TagNumber(1)
  void clearPageSize() => $_clearField(1);

  /// next_page_token of the previous page (any page of this RPC for this caller).
  @$pb.TagNumber(2)
  $core.String get pageToken => $_getSZ(1);
  @$pb.TagNumber(2)
  set pageToken($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPageToken() => $_has(1);
  @$pb.TagNumber(2)
  void clearPageToken() => $_clearField(2);
}

class ExploreMediaResponse extends $pb.GeneratedMessage {
  factory ExploreMediaResponse({
    $core.Iterable<$1.PostView>? posts,
    $core.String? nextPageToken,
  }) {
    final result = ExploreMediaResponse._();
    if (posts != null) result.posts.addAll(posts);
    if (nextPageToken != null) result.nextPageToken = nextPageToken;
    return result;
  }

  ExploreMediaResponse._();

  factory ExploreMediaResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ExploreMediaResponse()..mergeFromBuffer(data, registry);
  factory ExploreMediaResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ExploreMediaResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ExploreMediaResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.search.v1'),
      createEmptyInstance: ExploreMediaResponse.$_createMessage)
    ..pPM<$1.PostView>(1, _omitFieldNames ? '' : 'posts',
        subBuilder: $1.PostView.$_createMessage)
    ..aOS(2, _omitFieldNames ? '' : 'nextPageToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ExploreMediaResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ExploreMediaResponse copyWith(void Function(ExploreMediaResponse) updates) =>
      super.copyWith((message) => updates(message as ExploreMediaResponse))
          as ExploreMediaResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ExploreMediaResponse() / ExploreMediaResponse.new instead')
  static ExploreMediaResponse create() => ExploreMediaResponse._();
  static $pb.GeneratedMessage $_createMessage() => ExploreMediaResponse._();
  @$core.override
  ExploreMediaResponse createEmptyInstance() => ExploreMediaResponse._();
  @$core.pragma('dart2js:noInline')
  static ExploreMediaResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ExploreMediaResponse>(
          ExploreMediaResponse.$_createMessage);
  static ExploreMediaResponse? _defaultInstance;

  /// Newest first. May be short or empty while next_page_token is set.
  @$pb.TagNumber(1)
  $pb.PbList<$1.PostView> get posts => $_getList(0);

  /// "" => no more.
  @$pb.TagNumber(2)
  $core.String get nextPageToken => $_getSZ(1);
  @$pb.TagNumber(2)
  set nextPageToken($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasNextPageToken() => $_has(1);
  @$pb.TagNumber(2)
  void clearNextPageToken() => $_clearField(2);
}

class ExplorePostsRequest extends $pb.GeneratedMessage {
  factory ExplorePostsRequest({
    $core.int? pageSize,
    $core.String? pageToken,
  }) {
    final result = ExplorePostsRequest._();
    if (pageSize != null) result.pageSize = pageSize;
    if (pageToken != null) result.pageToken = pageToken;
    return result;
  }

  ExplorePostsRequest._();

  factory ExplorePostsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ExplorePostsRequest()..mergeFromBuffer(data, registry);
  factory ExplorePostsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ExplorePostsRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ExplorePostsRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.search.v1'),
      createEmptyInstance: ExplorePostsRequest.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'pageSize')
    ..aOS(2, _omitFieldNames ? '' : 'pageToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ExplorePostsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ExplorePostsRequest copyWith(void Function(ExplorePostsRequest) updates) =>
      super.copyWith((message) => updates(message as ExplorePostsRequest))
          as ExplorePostsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use ExplorePostsRequest() / ExplorePostsRequest.new instead')
  static ExplorePostsRequest create() => ExplorePostsRequest._();
  static $pb.GeneratedMessage $_createMessage() => ExplorePostsRequest._();
  @$core.override
  ExplorePostsRequest createEmptyInstance() => ExplorePostsRequest._();
  @$core.pragma('dart2js:noInline')
  static ExplorePostsRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ExplorePostsRequest>(
          ExplorePostsRequest.$_createMessage);
  static ExplorePostsRequest? _defaultInstance;

  /// 0 => 20; max 50 (clamped); negative => VALIDATION "page_size".
  @$pb.TagNumber(1)
  $core.int get pageSize => $_getIZ(0);
  @$pb.TagNumber(1)
  set pageSize($core.int value) => $_setSignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPageSize() => $_has(0);
  @$pb.TagNumber(1)
  void clearPageSize() => $_clearField(1);

  /// next_page_token of the previous page (any page of this RPC for this caller).
  @$pb.TagNumber(2)
  $core.String get pageToken => $_getSZ(1);
  @$pb.TagNumber(2)
  set pageToken($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPageToken() => $_has(1);
  @$pb.TagNumber(2)
  void clearPageToken() => $_clearField(2);
}

class ExplorePostsResponse extends $pb.GeneratedMessage {
  factory ExplorePostsResponse({
    $core.Iterable<$1.PostView>? posts,
    $core.String? nextPageToken,
  }) {
    final result = ExplorePostsResponse._();
    if (posts != null) result.posts.addAll(posts);
    if (nextPageToken != null) result.nextPageToken = nextPageToken;
    return result;
  }

  ExplorePostsResponse._();

  factory ExplorePostsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ExplorePostsResponse()..mergeFromBuffer(data, registry);
  factory ExplorePostsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ExplorePostsResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ExplorePostsResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.search.v1'),
      createEmptyInstance: ExplorePostsResponse.$_createMessage)
    ..pPM<$1.PostView>(1, _omitFieldNames ? '' : 'posts',
        subBuilder: $1.PostView.$_createMessage)
    ..aOS(2, _omitFieldNames ? '' : 'nextPageToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ExplorePostsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ExplorePostsResponse copyWith(void Function(ExplorePostsResponse) updates) =>
      super.copyWith((message) => updates(message as ExplorePostsResponse))
          as ExplorePostsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ExplorePostsResponse() / ExplorePostsResponse.new instead')
  static ExplorePostsResponse create() => ExplorePostsResponse._();
  static $pb.GeneratedMessage $_createMessage() => ExplorePostsResponse._();
  @$core.override
  ExplorePostsResponse createEmptyInstance() => ExplorePostsResponse._();
  @$core.pragma('dart2js:noInline')
  static ExplorePostsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ExplorePostsResponse>(
          ExplorePostsResponse.$_createMessage);
  static ExplorePostsResponse? _defaultInstance;

  /// Newest first. May be short or empty while next_page_token is set.
  @$pb.TagNumber(1)
  $pb.PbList<$1.PostView> get posts => $_getList(0);

  /// "" => no more.
  @$pb.TagNumber(2)
  $core.String get nextPageToken => $_getSZ(1);
  @$pb.TagNumber(2)
  set nextPageToken($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasNextPageToken() => $_has(1);
  @$pb.TagNumber(2)
  void clearNextPageToken() => $_clearField(2);
}

class ExploreFeedRequest extends $pb.GeneratedMessage {
  factory ExploreFeedRequest({
    $core.int? pageSize,
    $core.String? pageToken,
  }) {
    final result = ExploreFeedRequest._();
    if (pageSize != null) result.pageSize = pageSize;
    if (pageToken != null) result.pageToken = pageToken;
    return result;
  }

  ExploreFeedRequest._();

  factory ExploreFeedRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ExploreFeedRequest()..mergeFromBuffer(data, registry);
  factory ExploreFeedRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ExploreFeedRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ExploreFeedRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.search.v1'),
      createEmptyInstance: ExploreFeedRequest.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'pageSize')
    ..aOS(2, _omitFieldNames ? '' : 'pageToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ExploreFeedRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ExploreFeedRequest copyWith(void Function(ExploreFeedRequest) updates) =>
      super.copyWith((message) => updates(message as ExploreFeedRequest))
          as ExploreFeedRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ExploreFeedRequest() / ExploreFeedRequest.new instead')
  static ExploreFeedRequest create() => ExploreFeedRequest._();
  static $pb.GeneratedMessage $_createMessage() => ExploreFeedRequest._();
  @$core.override
  ExploreFeedRequest createEmptyInstance() => ExploreFeedRequest._();
  @$core.pragma('dart2js:noInline')
  static ExploreFeedRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ExploreFeedRequest>(
          ExploreFeedRequest.$_createMessage);
  static ExploreFeedRequest? _defaultInstance;

  /// 0 => 24; max 50 (clamped); negative => VALIDATION "page_size".
  @$pb.TagNumber(1)
  $core.int get pageSize => $_getIZ(0);
  @$pb.TagNumber(1)
  set pageSize($core.int value) => $_setSignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPageSize() => $_has(0);
  @$pb.TagNumber(1)
  void clearPageSize() => $_clearField(1);

  /// next_page_token of the previous page (any page of this RPC for this caller). Empty for the first page.
  @$pb.TagNumber(2)
  $core.String get pageToken => $_getSZ(1);
  @$pb.TagNumber(2)
  set pageToken($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPageToken() => $_has(1);
  @$pb.TagNumber(2)
  void clearPageToken() => $_clearField(2);
}

class ExploreFeedItem extends $pb.GeneratedMessage {
  factory ExploreFeedItem({
    $1.PostView? post,
    ExploreFeedSource? source,
  }) {
    final result = ExploreFeedItem._();
    if (post != null) result.post = post;
    if (source != null) result.source = source;
    return result;
  }

  ExploreFeedItem._();

  factory ExploreFeedItem.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ExploreFeedItem()..mergeFromBuffer(data, registry);
  factory ExploreFeedItem.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ExploreFeedItem()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ExploreFeedItem',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.search.v1'),
      createEmptyInstance: ExploreFeedItem.$_createMessage)
    ..aOM<$1.PostView>(1, _omitFieldNames ? '' : 'post',
        subBuilder: $1.PostView.$_createMessage)
    ..aE<ExploreFeedSource>(2, _omitFieldNames ? '' : 'source',
        enumValues: ExploreFeedSource.values)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ExploreFeedItem clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ExploreFeedItem copyWith(void Function(ExploreFeedItem) updates) =>
      super.copyWith((message) => updates(message as ExploreFeedItem))
          as ExploreFeedItem;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ExploreFeedItem() / ExploreFeedItem.new instead')
  static ExploreFeedItem create() => ExploreFeedItem._();
  static $pb.GeneratedMessage $_createMessage() => ExploreFeedItem._();
  @$core.override
  ExploreFeedItem createEmptyInstance() => ExploreFeedItem._();
  @$core.pragma('dart2js:noInline')
  static ExploreFeedItem getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<ExploreFeedItem>(
          ExploreFeedItem.$_createMessage);
  static ExploreFeedItem? _defaultInstance;

  /// The post as on the other post lists (viewer flags, wire visibility; view_count only where the caller may see it).
  @$pb.TagNumber(1)
  $1.PostView get post => $_getN(0);
  @$pb.TagNumber(1)
  set post($1.PostView value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasPost() => $_has(0);
  @$pb.TagNumber(1)
  void clearPost() => $_clearField(1);
  @$pb.TagNumber(1)
  $1.PostView ensurePost() => $_ensure(0);

  /// The source that supplied the post (after dedupe: FOLLOWING > VIRAL > RECOMMENDED).
  @$pb.TagNumber(2)
  ExploreFeedSource get source => $_getN(1);
  @$pb.TagNumber(2)
  set source(ExploreFeedSource value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasSource() => $_has(1);
  @$pb.TagNumber(2)
  void clearSource() => $_clearField(2);
}

class ExploreFeedResponse extends $pb.GeneratedMessage {
  factory ExploreFeedResponse({
    $core.Iterable<ExploreFeedItem>? items,
    $core.String? nextPageToken,
  }) {
    final result = ExploreFeedResponse._();
    if (items != null) result.items.addAll(items);
    if (nextPageToken != null) result.nextPageToken = nextPageToken;
    return result;
  }

  ExploreFeedResponse._();

  factory ExploreFeedResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ExploreFeedResponse()..mergeFromBuffer(data, registry);
  factory ExploreFeedResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ExploreFeedResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ExploreFeedResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.search.v1'),
      createEmptyInstance: ExploreFeedResponse.$_createMessage)
    ..pPM<ExploreFeedItem>(1, _omitFieldNames ? '' : 'items',
        subBuilder: ExploreFeedItem.$_createMessage)
    ..aOS(2, _omitFieldNames ? '' : 'nextPageToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ExploreFeedResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ExploreFeedResponse copyWith(void Function(ExploreFeedResponse) updates) =>
      super.copyWith((message) => updates(message as ExploreFeedResponse))
          as ExploreFeedResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use ExploreFeedResponse() / ExploreFeedResponse.new instead')
  static ExploreFeedResponse create() => ExploreFeedResponse._();
  static $pb.GeneratedMessage $_createMessage() => ExploreFeedResponse._();
  @$core.override
  ExploreFeedResponse createEmptyInstance() => ExploreFeedResponse._();
  @$core.pragma('dart2js:noInline')
  static ExploreFeedResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ExploreFeedResponse>(
          ExploreFeedResponse.$_createMessage);
  static ExploreFeedResponse? _defaultInstance;

  /// In feed order. May be short while next_page_token is set.
  @$pb.TagNumber(1)
  $pb.PbList<ExploreFeedItem> get items => $_getList(0);

  /// "" => end of the feed.
  @$pb.TagNumber(2)
  $core.String get nextPageToken => $_getSZ(1);
  @$pb.TagNumber(2)
  set nextPageToken($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasNextPageToken() => $_has(1);
  @$pb.TagNumber(2)
  void clearNextPageToken() => $_clearField(2);
}

class MarkNotInterestedRequest extends $pb.GeneratedMessage {
  factory MarkNotInterestedRequest({
    $core.String? postId,
  }) {
    final result = MarkNotInterestedRequest._();
    if (postId != null) result.postId = postId;
    return result;
  }

  MarkNotInterestedRequest._();

  factory MarkNotInterestedRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MarkNotInterestedRequest()..mergeFromBuffer(data, registry);
  factory MarkNotInterestedRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MarkNotInterestedRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MarkNotInterestedRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.search.v1'),
      createEmptyInstance: MarkNotInterestedRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'postId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MarkNotInterestedRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MarkNotInterestedRequest copyWith(
          void Function(MarkNotInterestedRequest) updates) =>
      super.copyWith((message) => updates(message as MarkNotInterestedRequest))
          as MarkNotInterestedRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use MarkNotInterestedRequest() / MarkNotInterestedRequest.new instead')
  static MarkNotInterestedRequest create() => MarkNotInterestedRequest._();
  static $pb.GeneratedMessage $_createMessage() => MarkNotInterestedRequest._();
  @$core.override
  MarkNotInterestedRequest createEmptyInstance() =>
      MarkNotInterestedRequest._();
  @$core.pragma('dart2js:noInline')
  static MarkNotInterestedRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<MarkNotInterestedRequest>(
          MarkNotInterestedRequest.$_createMessage);
  static MarkNotInterestedRequest? _defaultInstance;

  /// The post to hide from the caller's Explore feed. Must be viewable by the caller.
  @$pb.TagNumber(1)
  $core.String get postId => $_getSZ(0);
  @$pb.TagNumber(1)
  set postId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPostId() => $_has(0);
  @$pb.TagNumber(1)
  void clearPostId() => $_clearField(1);
}

class MarkNotInterestedResponse extends $pb.GeneratedMessage {
  factory MarkNotInterestedResponse() => MarkNotInterestedResponse._();

  MarkNotInterestedResponse._();

  factory MarkNotInterestedResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MarkNotInterestedResponse()..mergeFromBuffer(data, registry);
  factory MarkNotInterestedResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MarkNotInterestedResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MarkNotInterestedResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.search.v1'),
      createEmptyInstance: MarkNotInterestedResponse.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MarkNotInterestedResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MarkNotInterestedResponse copyWith(
          void Function(MarkNotInterestedResponse) updates) =>
      super.copyWith((message) => updates(message as MarkNotInterestedResponse))
          as MarkNotInterestedResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use MarkNotInterestedResponse() / MarkNotInterestedResponse.new instead')
  static MarkNotInterestedResponse create() => MarkNotInterestedResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      MarkNotInterestedResponse._();
  @$core.override
  MarkNotInterestedResponse createEmptyInstance() =>
      MarkNotInterestedResponse._();
  @$core.pragma('dart2js:noInline')
  static MarkNotInterestedResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<MarkNotInterestedResponse>(
          MarkNotInterestedResponse.$_createMessage);
  static MarkNotInterestedResponse? _defaultInstance;
}

class GetTrendsRequest extends $pb.GeneratedMessage {
  factory GetTrendsRequest({
    $core.int? limit,
    $core.String? prefix,
  }) {
    final result = GetTrendsRequest._();
    if (limit != null) result.limit = limit;
    if (prefix != null) result.prefix = prefix;
    return result;
  }

  GetTrendsRequest._();

  factory GetTrendsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetTrendsRequest()..mergeFromBuffer(data, registry);
  factory GetTrendsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetTrendsRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetTrendsRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.search.v1'),
      createEmptyInstance: GetTrendsRequest.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'limit')
    ..aOS(2, _omitFieldNames ? '' : 'prefix')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetTrendsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetTrendsRequest copyWith(void Function(GetTrendsRequest) updates) =>
      super.copyWith((message) => updates(message as GetTrendsRequest))
          as GetTrendsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use GetTrendsRequest() / GetTrendsRequest.new instead')
  static GetTrendsRequest create() => GetTrendsRequest._();
  static $pb.GeneratedMessage $_createMessage() => GetTrendsRequest._();
  @$core.override
  GetTrendsRequest createEmptyInstance() => GetTrendsRequest._();
  @$core.pragma('dart2js:noInline')
  static GetTrendsRequest getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<GetTrendsRequest>(
          GetTrendsRequest.$_createMessage);
  static GetTrendsRequest? _defaultInstance;

  /// 0 => 10; max 30 (clamped); negative => VALIDATION "limit".
  @$pb.TagNumber(1)
  $core.int get limit => $_getIZ(0);
  @$pb.TagNumber(1)
  set limit($core.int value) => $_setSignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasLimit() => $_has(0);
  @$pb.TagNumber(1)
  void clearLimit() => $_clearField(1);

  /// Optional tag prefix for suggestions (see GetTrends).
  @$pb.TagNumber(2)
  $core.String get prefix => $_getSZ(1);
  @$pb.TagNumber(2)
  set prefix($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPrefix() => $_has(1);
  @$pb.TagNumber(2)
  void clearPrefix() => $_clearField(2);
}

/// One trending hashtag.
class Trend extends $pb.GeneratedMessage {
  factory Trend({
    $core.String? tag,
    $fixnum.Int64? postCount,
    $core.int? rank,
    $core.int? previousRank,
    $core.Iterable<$2.AuthorSnapshot>? people,
  }) {
    final result = Trend._();
    if (tag != null) result.tag = tag;
    if (postCount != null) result.postCount = postCount;
    if (rank != null) result.rank = rank;
    if (previousRank != null) result.previousRank = previousRank;
    if (people != null) result.people.addAll(people);
    return result;
  }

  Trend._();

  factory Trend.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Trend()..mergeFromBuffer(data, registry);
  factory Trend.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Trend()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Trend',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.search.v1'),
      createEmptyInstance: Trend.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'tag')
    ..aInt64(2, _omitFieldNames ? '' : 'postCount')
    ..aI(3, _omitFieldNames ? '' : 'rank')
    ..aI(4, _omitFieldNames ? '' : 'previousRank')
    ..pPM<$2.AuthorSnapshot>(5, _omitFieldNames ? '' : 'people',
        subBuilder: $2.AuthorSnapshot.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Trend clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Trend copyWith(void Function(Trend) updates) =>
      super.copyWith((message) => updates(message as Trend)) as Trend;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Trend() / Trend.new instead')
  static Trend create() => Trend._();
  static $pb.GeneratedMessage $_createMessage() => Trend._();
  @$core.override
  Trend createEmptyInstance() => Trend._();
  @$core.pragma('dart2js:noInline')
  static Trend getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Trend>(Trend.$_createMessage);
  static Trend? _defaultInstance;

  /// Lower-case, NFC, without '#'.
  @$pb.TagNumber(1)
  $core.String get tag => $_getSZ(0);
  @$pb.TagNumber(1)
  set tag($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasTag() => $_has(0);
  @$pb.TagNumber(1)
  void clearTag() => $_clearField(1);

  /// Posts that carried the tag in the window (hidden posts, reposts and protected accounts' posts excluded).
  @$pb.TagNumber(2)
  $fixnum.Int64 get postCount => $_getI64(1);
  @$pb.TagNumber(2)
  set postCount($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPostCount() => $_has(1);
  @$pb.TagNumber(2)
  void clearPostCount() => $_clearField(2);

  /// 1-based rank in the whole served list (denylisted and hidden tags are already removed, so a removal leaves no gap);
  /// with a prefix the ranks keep their gaps.
  @$pb.TagNumber(3)
  $core.int get rank => $_getIZ(2);
  @$pb.TagNumber(3)
  set rank($core.int value) => $_setSignedInt32(2, value);
  @$pb.TagNumber(3)
  $core.bool hasRank() => $_has(2);
  @$pb.TagNumber(3)
  void clearRank() => $_clearField(3);

  /// The rank in the list before this one (yesterday's, with the daily sweep), 0 when the tag was not on it: new today.
  /// Unset when there is no whole list of the last two days to compare with, and on the latest row.
  @$pb.TagNumber(4)
  $core.int get previousRank => $_getIZ(3);
  @$pb.TagNumber(4)
  set previousRank($core.int value) => $_setSignedInt32(3, value);
  @$pb.TagNumber(4)
  $core.bool hasPreviousRank() => $_has(3);
  @$pb.TagNumber(4)
  void clearPreviousRank() => $_clearField(4);

  /// Up to 3 people who used the tag lately, newest first, for the first 10 trends of an answer without a prefix. Only
  /// ACTIVE accounts that are not protected; never anyone the caller blocks, mutes or is blocked by.
  @$pb.TagNumber(5)
  $pb.PbList<$2.AuthorSnapshot> get people => $_getList(4);
}

class GetTrendsResponse extends $pb.GeneratedMessage {
  factory GetTrendsResponse({
    $core.Iterable<Trend>? trends,
    $3.Timestamp? computedAt,
    Trend? latest,
  }) {
    final result = GetTrendsResponse._();
    if (trends != null) result.trends.addAll(trends);
    if (computedAt != null) result.computedAt = computedAt;
    if (latest != null) result.latest = latest;
    return result;
  }

  GetTrendsResponse._();

  factory GetTrendsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetTrendsResponse()..mergeFromBuffer(data, registry);
  factory GetTrendsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetTrendsResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetTrendsResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.search.v1'),
      createEmptyInstance: GetTrendsResponse.$_createMessage)
    ..pPM<Trend>(1, _omitFieldNames ? '' : 'trends',
        subBuilder: Trend.$_createMessage)
    ..aOM<$3.Timestamp>(2, _omitFieldNames ? '' : 'computedAt',
        subBuilder: $3.Timestamp.$_createMessage)
    ..aOM<Trend>(3, _omitFieldNames ? '' : 'latest',
        subBuilder: Trend.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetTrendsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetTrendsResponse copyWith(void Function(GetTrendsResponse) updates) =>
      super.copyWith((message) => updates(message as GetTrendsResponse))
          as GetTrendsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use GetTrendsResponse() / GetTrendsResponse.new instead')
  static GetTrendsResponse create() => GetTrendsResponse._();
  static $pb.GeneratedMessage $_createMessage() => GetTrendsResponse._();
  @$core.override
  GetTrendsResponse createEmptyInstance() => GetTrendsResponse._();
  @$core.pragma('dart2js:noInline')
  static GetTrendsResponse getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<GetTrendsResponse>(
          GetTrendsResponse.$_createMessage);
  static GetTrendsResponse? _defaultInstance;

  /// Best first; at most limit.
  @$pb.TagNumber(1)
  $pb.PbList<Trend> get trends => $_getList(0);

  /// When the list was computed. Unset when there is no list yet.
  @$pb.TagNumber(2)
  $3.Timestamp get computedAt => $_getN(1);
  @$pb.TagNumber(2)
  set computedAt($3.Timestamp value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasComputedAt() => $_has(1);
  @$pb.TagNumber(2)
  void clearComputedAt() => $_clearField(2);
  @$pb.TagNumber(2)
  $3.Timestamp ensureComputedAt() => $_ensure(1);

  /// The newest hashtag, read when the answer is loaded (a tag used by an ACTIVE account's newest visible post, not denied
  /// or hidden; no minimum author count, no account-age rule). Unset when there is none, and unset for a prefix answer.
  /// post_count is 0 here. Not counted in limit.
  @$pb.TagNumber(3)
  Trend get latest => $_getN(2);
  @$pb.TagNumber(3)
  set latest(Trend value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasLatest() => $_has(2);
  @$pb.TagNumber(3)
  void clearLatest() => $_clearField(3);
  @$pb.TagNumber(3)
  Trend ensureLatest() => $_ensure(2);
}

class SearchListsRequest extends $pb.GeneratedMessage {
  factory SearchListsRequest({
    $core.String? query,
    $core.int? pageSize,
    $core.String? pageToken,
  }) {
    final result = SearchListsRequest._();
    if (query != null) result.query = query;
    if (pageSize != null) result.pageSize = pageSize;
    if (pageToken != null) result.pageToken = pageToken;
    return result;
  }

  SearchListsRequest._();

  factory SearchListsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SearchListsRequest()..mergeFromBuffer(data, registry);
  factory SearchListsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SearchListsRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SearchListsRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.search.v1'),
      createEmptyInstance: SearchListsRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'query')
    ..aI(2, _omitFieldNames ? '' : 'pageSize')
    ..aOS(3, _omitFieldNames ? '' : 'pageToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SearchListsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SearchListsRequest copyWith(void Function(SearchListsRequest) updates) =>
      super.copyWith((message) => updates(message as SearchListsRequest))
          as SearchListsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use SearchListsRequest() / SearchListsRequest.new instead')
  static SearchListsRequest create() => SearchListsRequest._();
  static $pb.GeneratedMessage $_createMessage() => SearchListsRequest._();
  @$core.override
  SearchListsRequest createEmptyInstance() => SearchListsRequest._();
  @$core.pragma('dart2js:noInline')
  static SearchListsRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SearchListsRequest>(
          SearchListsRequest.$_createMessage);
  static SearchListsRequest? _defaultInstance;

  /// A name prefix (rules on SearchLists).
  @$pb.TagNumber(1)
  $core.String get query => $_getSZ(0);
  @$pb.TagNumber(1)
  set query($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasQuery() => $_has(0);
  @$pb.TagNumber(1)
  void clearQuery() => $_clearField(1);

  /// 0 => 20; max 20 (clamped); negative => VALIDATION "page_size".
  @$pb.TagNumber(2)
  $core.int get pageSize => $_getIZ(1);
  @$pb.TagNumber(2)
  set pageSize($core.int value) => $_setSignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPageSize() => $_has(1);
  @$pb.TagNumber(2)
  void clearPageSize() => $_clearField(2);

  /// next_page_token of the previous page for the same query.
  @$pb.TagNumber(3)
  $core.String get pageToken => $_getSZ(2);
  @$pb.TagNumber(3)
  set pageToken($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasPageToken() => $_has(2);
  @$pb.TagNumber(3)
  void clearPageToken() => $_clearField(3);
}

class SearchListsResponse extends $pb.GeneratedMessage {
  factory SearchListsResponse({
    $core.Iterable<$4.ListInfo>? lists,
    $core.String? nextPageToken,
  }) {
    final result = SearchListsResponse._();
    if (lists != null) result.lists.addAll(lists);
    if (nextPageToken != null) result.nextPageToken = nextPageToken;
    return result;
  }

  SearchListsResponse._();

  factory SearchListsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SearchListsResponse()..mergeFromBuffer(data, registry);
  factory SearchListsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SearchListsResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SearchListsResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.search.v1'),
      createEmptyInstance: SearchListsResponse.$_createMessage)
    ..pPM<$4.ListInfo>(1, _omitFieldNames ? '' : 'lists',
        subBuilder: $4.ListInfo.$_createMessage)
    ..aOS(2, _omitFieldNames ? '' : 'nextPageToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SearchListsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SearchListsResponse copyWith(void Function(SearchListsResponse) updates) =>
      super.copyWith((message) => updates(message as SearchListsResponse))
          as SearchListsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use SearchListsResponse() / SearchListsResponse.new instead')
  static SearchListsResponse create() => SearchListsResponse._();
  static $pb.GeneratedMessage $_createMessage() => SearchListsResponse._();
  @$core.override
  SearchListsResponse createEmptyInstance() => SearchListsResponse._();
  @$core.pragma('dart2js:noInline')
  static SearchListsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SearchListsResponse>(
          SearchListsResponse.$_createMessage);
  static SearchListsResponse? _defaultInstance;

  /// Folded-name order; at most page_size; may be short while next_page_token is set.
  @$pb.TagNumber(1)
  $pb.PbList<$4.ListInfo> get lists => $_getList(0);

  /// "" => no more.
  @$pb.TagNumber(2)
  $core.String get nextPageToken => $_getSZ(1);
  @$pb.TagNumber(2)
  set nextPageToken($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasNextPageToken() => $_has(1);
  @$pb.TagNumber(2)
  void clearNextPageToken() => $_clearField(2);
}

class SearchCommunitiesRequest extends $pb.GeneratedMessage {
  factory SearchCommunitiesRequest({
    $core.String? query,
    $core.int? pageSize,
    $core.String? pageToken,
  }) {
    final result = SearchCommunitiesRequest._();
    if (query != null) result.query = query;
    if (pageSize != null) result.pageSize = pageSize;
    if (pageToken != null) result.pageToken = pageToken;
    return result;
  }

  SearchCommunitiesRequest._();

  factory SearchCommunitiesRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SearchCommunitiesRequest()..mergeFromBuffer(data, registry);
  factory SearchCommunitiesRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SearchCommunitiesRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SearchCommunitiesRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.search.v1'),
      createEmptyInstance: SearchCommunitiesRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'query')
    ..aI(2, _omitFieldNames ? '' : 'pageSize')
    ..aOS(3, _omitFieldNames ? '' : 'pageToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SearchCommunitiesRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SearchCommunitiesRequest copyWith(
          void Function(SearchCommunitiesRequest) updates) =>
      super.copyWith((message) => updates(message as SearchCommunitiesRequest))
          as SearchCommunitiesRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use SearchCommunitiesRequest() / SearchCommunitiesRequest.new instead')
  static SearchCommunitiesRequest create() => SearchCommunitiesRequest._();
  static $pb.GeneratedMessage $_createMessage() => SearchCommunitiesRequest._();
  @$core.override
  SearchCommunitiesRequest createEmptyInstance() =>
      SearchCommunitiesRequest._();
  @$core.pragma('dart2js:noInline')
  static SearchCommunitiesRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SearchCommunitiesRequest>(
          SearchCommunitiesRequest.$_createMessage);
  static SearchCommunitiesRequest? _defaultInstance;

  /// A name prefix (rules on SearchLists).
  @$pb.TagNumber(1)
  $core.String get query => $_getSZ(0);
  @$pb.TagNumber(1)
  set query($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasQuery() => $_has(0);
  @$pb.TagNumber(1)
  void clearQuery() => $_clearField(1);

  /// 0 => 20; max 20 (clamped); negative => VALIDATION "page_size".
  @$pb.TagNumber(2)
  $core.int get pageSize => $_getIZ(1);
  @$pb.TagNumber(2)
  set pageSize($core.int value) => $_setSignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPageSize() => $_has(1);
  @$pb.TagNumber(2)
  void clearPageSize() => $_clearField(2);

  /// next_page_token of the previous page for the same query.
  @$pb.TagNumber(3)
  $core.String get pageToken => $_getSZ(2);
  @$pb.TagNumber(3)
  set pageToken($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasPageToken() => $_has(2);
  @$pb.TagNumber(3)
  void clearPageToken() => $_clearField(3);
}

class SearchCommunitiesResponse extends $pb.GeneratedMessage {
  factory SearchCommunitiesResponse({
    $core.Iterable<$5.Community>? communities,
    $core.String? nextPageToken,
  }) {
    final result = SearchCommunitiesResponse._();
    if (communities != null) result.communities.addAll(communities);
    if (nextPageToken != null) result.nextPageToken = nextPageToken;
    return result;
  }

  SearchCommunitiesResponse._();

  factory SearchCommunitiesResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SearchCommunitiesResponse()..mergeFromBuffer(data, registry);
  factory SearchCommunitiesResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SearchCommunitiesResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SearchCommunitiesResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'dzeroth.search.v1'),
      createEmptyInstance: SearchCommunitiesResponse.$_createMessage)
    ..pPM<$5.Community>(1, _omitFieldNames ? '' : 'communities',
        subBuilder: $5.Community.$_createMessage)
    ..aOS(2, _omitFieldNames ? '' : 'nextPageToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SearchCommunitiesResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SearchCommunitiesResponse copyWith(
          void Function(SearchCommunitiesResponse) updates) =>
      super.copyWith((message) => updates(message as SearchCommunitiesResponse))
          as SearchCommunitiesResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use SearchCommunitiesResponse() / SearchCommunitiesResponse.new instead')
  static SearchCommunitiesResponse create() => SearchCommunitiesResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      SearchCommunitiesResponse._();
  @$core.override
  SearchCommunitiesResponse createEmptyInstance() =>
      SearchCommunitiesResponse._();
  @$core.pragma('dart2js:noInline')
  static SearchCommunitiesResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SearchCommunitiesResponse>(
          SearchCommunitiesResponse.$_createMessage);
  static SearchCommunitiesResponse? _defaultInstance;

  /// Folded-name order; at most page_size. Each row is the light header with the caller's viewer_role.
  @$pb.TagNumber(1)
  $pb.PbList<$5.Community> get communities => $_getList(0);

  /// "" => no more.
  @$pb.TagNumber(2)
  $core.String get nextPageToken => $_getSZ(1);
  @$pb.TagNumber(2)
  set nextPageToken($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasNextPageToken() => $_has(1);
  @$pb.TagNumber(2)
  void clearNextPageToken() => $_clearField(2);
}

class SearchServiceApi {
  final $pb.RpcClient _client;

  SearchServiceApi(this._client);

  /// People whose handle starts with the query, in handle order. At most limit rows (0 => 10, max 20)
  /// and NO PAGINATION: there is no page token, by design (handle enumeration costs one call per 20 handles).
  /// Rows: accounts that are not ACTIVE and accounts that block the caller are left out (the answer is then the same
  /// as for a handle nobody has); accounts the caller blocks or mutes stay, with relationship.blocking / muting set.
  /// Protected accounts are listed, with user.is_private set. Each row carries the caller's relationship (follow
  /// state incl. REQUESTED, from the caller's graph); since is unset. The caller appears when matched.
  /// A caller whose blocked-by list overflowed sees only accounts they follow and themselves.
  /// Staleness: matches are cached per instance for 60 s and shared across callers, so a new handle or a rename shows
  /// within 60 s; block and relationship filtering is per caller, from the 60 s graph snapshot.
  /// Flag: "search". Rate limits: RATE_LIMIT_SEARCH_PEOPLE_PER_MIN 30/min/uid per instance (180/min at 6 instances);
  /// SEARCH_PEOPLE_CALLS_PER_DAY calls/uid/IST day per instance (SearchPeople only) => RATE_LIMITED,
  /// metadata["limit"] = "search_people_daily".
  /// The prefix entry is cached. A grammar rejection or an unsupported query does no lookup. Writes nothing.
  $async.Future<SearchPeopleResponse> searchPeople(
          $pb.ClientContext? ctx, SearchPeopleRequest request) =>
      _client.invoke<SearchPeopleResponse>(ctx, 'SearchService', 'SearchPeople',
          request, SearchPeopleResponse());

  /// Posts carrying one hashtag. The tab picks the order:
  /// - TOP (also UNSPECIFIED): the newest 30 tagged posts, those from the last 7 days ranked by likes + 2 x reposts +
  ///   2 x quotes + replies, ties newest first. One page of at most 20; next_page_token is always "" (show "See
  ///   latest").
  /// - LATEST: newest first, paged with next_page_token. The query windows are fixed tiers, independent of page_size
  ///   (page 1: the 30-post entry, or 50 rows at page_size 31..50; an older page: 20 rows at page_size <= 20, else 50).
  ///   A window is filtered whole and then cut to page_size, so a page can be SHORT while next_page_token is non-empty.
  ///   A window that came back not full is the end of the tag; its token (only when the page was cut) is a tail token and
  ///   the next call reads the whole rest of the tag. The token position is the last returned row when the page was cut,
  ///   else the last row of the window.
  /// - MEDIA: posts with their own images (a quote's embedded images do not count), newest first. Each older call scans
  ///   30 older tagged posts and returns the ones with images, so a page may be short or EMPTY while next_page_token is
  ///   non-empty: keep following it until it is "".
  /// Filtering (every tab, per caller): hidden posts (moderation) are dropped; posts by accounts the caller blocks,
  /// who block the caller, or whom the caller mutes are dropped, including a quote whose embedded author is one of
  /// them. Protected accounts: a post by a protected account the caller is not and does not
  /// follow is dropped; a QUOTE of such a post is kept with embed_viewer_state = PROTECTED and its embed stripped. A
  /// caller whose blocked-by list overflowed sees only their own posts and posts by accounts they follow. A page may
  /// therefore be short. Whether next_page_token is set and how many rows come back depend only on the posts the caller
  /// can see and on whether the query window was full, never on how many were dropped (LATEST; MEDIA scans a fixed 30).
  /// Viewer flags (liked, reposted, bookmarked) follow FEATURE_ENGAGEMENT and FEATURE_BOOKMARKS as on timelines.
  /// page_size 0 => 20, max 50 (clamped); TOP returns at most 20 whatever page_size says.
  /// page_token: opaque, sealed, bound to the caller, the tag and the tab, 24 h TTL. Expired, foreign, tampered, or
  /// sent with another query or tab => INVALID_ARGUMENT + VALIDATION, metadata["field"] = "page_token", before any lookup: drop it
  /// and search again with no token.
  /// Staleness: the newest 30 posts per tag are cached per instance for 60 s and shared across callers (a new tagged
  /// post shows on Top, Latest page 1 and Media page 1 within 60 s); every filter above is applied per caller after the
  /// cache, so a takedown or a new block applies at once on that instance.
  /// Flag: "search". Rate limits: RATE_LIMIT_SEARCH_POSTS_PER_MIN 20/min/uid per instance (120/min at 6 instances); no daily cap.
  /// LATEST pages use fixed windows of 20 rows (page_size <= 20) or 50 (21..50); MEDIA scans at most 30 rows. An
  /// unsupported query or a grammar rejection does no lookup. Writes nothing.
  $async.Future<SearchPostsResponse> searchPosts(
          $pb.ClientContext? ctx, SearchPostsRequest request) =>
      _client.invoke<SearchPostsResponse>(
          ctx, 'SearchService', 'SearchPosts', request, SearchPostsResponse());

  /// Trending hashtags (founder defaults F1 and F6). A tag trends when at least TRENDS_MIN_AUTHORS (3; 5 in prod)
  /// distinct established accounts (ACTIVE, at least TRENDS_MIN_ACCOUNT_AGE = 72 h old; at most TRENDS_MAX_AUTHOR_CHECKS = 500
  /// authors are checked per sweep, the rest are not counted) used it in the window; tags are ranked by distinct
  /// established accounts, then their posts, then tag. Hidden posts,
  /// reposts and posts by protected accounts are not counted; tags on the operator denylist (TRENDS_DENYLIST) or the
  /// operator hide list (opsctl trends hide) and the trends flag remove tags. Tags are matched by a folded key (NFKC,
  /// lower-case, U+200C, U+200D and '_' removed), so a spelling variant of a removed tag goes with it.
  /// The list is computed by a scheduled sweep (daily at Stage 0: "Trending today"); computed_at says when.
  /// limit 0 => 10, max 30 (clamped). prefix (optional; one leading '#' ignored; at most 50 code points after it; a control or
  /// bidi formatting character => VALIDATION "prefix") keeps only tags that start with it, in rank order, for typeahead
  /// hashtag suggestions without an extra lookup. No list yet => an empty answer and computed_at unset.
  /// Staleness: the list is cached per instance for 10 min; a tag can be up to one sweep interval plus 10 min old. A tag
  /// hidden by an operator leaves every server within 10 min (the client copy lives 5 more).
  /// Flag: "trends". Rate limit: the 60/min/uid default bucket per instance (360/min at 6 instances); no daily cap.
  /// The list is loaded at most once per instance per 10 min, whatever the number of callers. The people beside the
  /// trends come from the newest posts of the first 10 tags (at most 100 posts per instance and hour) and the caller's graph
  /// (cached 60 s); when they cannot be read, the trends come without them. Writes nothing.
  $async.Future<GetTrendsResponse> getTrends(
          $pb.ClientContext? ctx, GetTrendsRequest request) =>
      _client.invoke<GetTrendsResponse>(
          ctx, 'SearchService', 'GetTrends', request, GetTrendsResponse());

  /// Public lists whose folded name starts with the folded query (F20), in folded-name order, then list id.
  /// query: NFC, trimmed, lower-cased; 1 to 30 code points after that, no control or bidi formatting character, else
  /// VALIDATION "query" before any lookup. No sigil is stripped.
  /// Rows: public lists only (a private list is never read: the query has isPrivate == false). Then the GetList rules for
  /// the caller drop a list hidden by an operator, a list whose owner is not ACTIVE, a list whose owner blocks the caller
  /// or that the caller blocks, a protected owner's list the caller does not follow, an owner past the blockedBy cap, and
  /// the caller's own lists (they are on the Lists tab), exactly as DiscoverLists does. A dropped row is never
  /// replaced, so a page may be SHORT or EMPTY while next_page_token is non-empty: keep following it until it is "".
  /// follower_count and followed_by_viewer are set only when FEATURE_LIST_FOLLOWS is on for the caller (as on GetList).
  /// page_size 0 => 20, max 20 (clamped); negative => VALIDATION "page_size". page_token: opaque, sealed, bound to the
  /// caller and the folded query, 24 h TTL; expired, foreign, tampered or sent with another query => VALIDATION
  /// "page_token", before any lookup.
  /// Staleness: the query reads Firestore on every call; the per-row rules use the 60 s caches GetList uses.
  /// Flags: "search", "search_lists", "lists". Rate limit: RATE_LIMIT_SEARCH_DIRECTORY_PER_MIN 20/min/uid per instance,
  /// shared with SearchCommunities; no daily cap. Cost: one query of at most page_size documents, then per row the
  /// owner's profile and graph (cache-first) and one batched follow-marker read when list_follows is on. Writes nothing.
  $async.Future<SearchListsResponse> searchLists(
          $pb.ClientContext? ctx, SearchListsRequest request) =>
      _client.invoke<SearchListsResponse>(
          ctx, 'SearchService', 'SearchLists', request, SearchListsResponse());

  /// ACTIVE communities whose folded name starts with the folded query (F21), in folded-name order, then community id.
  /// query: the SearchLists rules. A SUSPENDED (taken offline by an operator) or ARCHIVED community is never returned (the
  /// query has status == ACTIVE, the directory rule). As in ListCommunities there is no block filtering (D7); viewer_role
  /// is the caller's role (memberships cached 60 s). page_size and page_token: the SearchLists rules (the token is bound
  /// to this RPC). A page is short only at the end.
  /// Flags: "search", "search_lists", "communities". Rate limit: the SearchLists bucket. Cost: one query of at most
  /// page_size documents and the caller's memberships (cached 60 s). Writes nothing.
  $async.Future<SearchCommunitiesResponse> searchCommunities(
          $pb.ClientContext? ctx, SearchCommunitiesRequest request) =>
      _client.invoke<SearchCommunitiesResponse>(ctx, 'SearchService',
          'SearchCommunities', request, SearchCommunitiesResponse());

  /// The global media feed (Trending): posts from every public author that carry their own images, newest first. Rows:
  /// root posts and quotes with images (a reply, a REPOST and a quote's embedded images do not count); the SearchPosts
  /// MEDIA rules per caller: hidden posts, blocked or muted authors (either way), a protected author's post the caller
  /// does not follow (a quote of one is kept with embed_viewer_state = PROTECTED), and an author that is not ACTIVE are
  /// dropped. A page may be SHORT or EMPTY while next_page_token is non-empty: keep following it until it is "".
  /// Flags: "search", then "trending_media" (FEATURE_TRENDING_MEDIA), both before any read. The feed reads posts.hasMedia
  /// (the composite index posts(hasMedia ASC, createdAt DESC)); a legacy post written before the hasMedia backfill is
  /// missing from it until `opsctl backfill-has-media` has run. page_size 0 => 20, max 50 (clamped); negative =>
  /// VALIDATION "page_size". page_token: opaque, sealed, bound to the caller, 24 h TTL; expired, foreign or tampered =>
  /// VALIDATION "page_token" before any lookup. Staleness: the feed reads Firestore on every call; every filter runs per
  /// call. Rate limit: the SearchPosts bucket (RATE_LIMIT_SEARCH_POSTS_PER_MIN per uid per instance). Writes nothing.
  $async.Future<ExploreMediaResponse> exploreMedia(
          $pb.ClientContext? ctx, ExploreMediaRequest request) =>
      _client.invoke<ExploreMediaResponse>(ctx, 'SearchService', 'ExploreMedia',
          request, ExploreMediaResponse());

  /// The global newest-posts feed (Trending, Posts section): posts from every public author, newest first, as standard
  /// post cards (the viewer's liked / reposted / bookmarked flags, plan cards and wire visibility as on the other post
  /// lists). Rows: root posts and quotes, with or without images; a reply and a REPOST never list (a REPOST would repeat
  /// an older post as new). The ExploreMedia rules per caller: hidden posts, blocked or muted authors (either way, a
  /// quote's embedded author too), a protected author's post the caller does not follow (a quote of one is kept with
  /// embed_viewer_state = PROTECTED), and an author that is not ACTIVE are dropped. A page may be SHORT or EMPTY while
  /// next_page_token is non-empty: keep following it until it is "". Flags: "search", then "trending_posts"
  /// (FEATURE_TRENDING_POSTS), both before any read. The feed reads posts ORDER BY createdAt DESC on the automatic
  /// single-field index (no composite index). page_size 0 => 20, max 50 (clamped); negative => VALIDATION "page_size".
  /// page_token: opaque, sealed, bound to the caller and to this RPC, 24 h TTL; expired, foreign, tampered or an
  /// ExploreMedia token => VALIDATION "page_token" before any lookup. Staleness: the feed reads Firestore on every call;
  /// every filter runs per call. Rate limit: the SearchPosts bucket (RATE_LIMIT_SEARCH_POSTS_PER_MIN per uid per
  /// instance). Writes nothing.
  $async.Future<ExplorePostsResponse> explorePosts(
          $pb.ClientContext? ctx, ExplorePostsRequest request) =>
      _client.invoke<ExplorePostsResponse>(ctx, 'SearchService', 'ExplorePosts',
          request, ExplorePostsResponse());

  /// The blended Explore grid feed: posts with their own images, mixed from three sources and tagged with the source
  /// that supplied each (ExploreFeedItem.source). Sources: FOLLOWING (root posts and quotes with their own images by
  /// accounts the caller follows, newest first, over the caller's newest 30 followees), VIRAL (the newest ~200 media
  /// posts, ranked by (likeCount + 2*repostCount + replyCount) / (ageHours + 2)^1.5, ties by post id), RECOMMENDED
  /// (posts matching the authors and hashtags of the caller's last 50 likes and last 50 bookmarks, minus a penalty per
  /// MarkNotInterested on that author; posts the caller already liked, bookmarked or hid are left out). Posts by the
  /// caller's newest 30 followees are only ever FOLLOWING, never VIRAL or RECOMMENDED. A caller with no likes or
  /// bookmarks gets no RECOMMENDED items (its slots go to the next source); it is never filled with newest posts
  /// labelled RECOMMENDED. Composition: the pattern RECOMMENDED,
  /// VIRAL, FOLLOWING repeats; a post found by several sources is listed once, with the priority FOLLOWING > VIRAL >
  /// RECOMMENDED; an exhausted source's slot goes to the next source. Rows per caller: hidden posts (MarkNotInterested),
  /// blocked or muted authors (either way), a protected author's post the caller does not follow, an author that is not
  /// ACTIVE, moderated posts and the caller's own posts are dropped from every source. A page may be SHORT while
  /// next_page_token is non-empty: keep following it until it is "". A page is never empty with a non-empty token: when
  /// one call reaches its hard read bound (10 reads, 500 rows) with nothing visible to serve, the feed ends there with an
  /// empty page and next_page_token "". Flags: "search", then "explore_feed" (FEATURE_EXPLORE_FEED), both before any read; "trending_media" and
  /// "trending_posts" do not gate this RPC. page_size 0 => 24; max 50 (clamped); negative => VALIDATION "page_size".
  /// page_token: opaque, sealed, bound to the caller and to this RPC, 24 h TTL; it holds each source's last position and
  /// the instant the viral score was taken, never an offset; expired, foreign, tampered or an ExploreMedia or
  /// ExplorePosts token => VALIDATION "page_token" before any lookup. next_page_token "" => end of the feed. Staleness:
  /// the candidate window (shared by callers), the caller's likes and bookmarks and the hidden set are cached 60 s per
  /// instance; every per-viewer filter runs per call, so counts may drift between pages. Rate limit: the SearchPosts
  /// bucket (RATE_LIMIT_SEARCH_POSTS_PER_MIN per uid per instance). Cost: bounded reads, none that grows with followers
  /// or with the caller's total likes. Writes nothing.
  $async.Future<ExploreFeedResponse> exploreFeed(
          $pb.ClientContext? ctx, ExploreFeedRequest request) =>
      _client.invoke<ExploreFeedResponse>(
          ctx, 'SearchService', 'ExploreFeed', request, ExploreFeedResponse());

  /// Tells the Explore feed to stop showing one post to the caller ("Not interested"). Writes
  /// users/{uid}/exploreHidden/{postId} with the post's author id, createdAt and expireAt (createdAt + 90 days, a
  /// Firestore TTL field); the hidden post then disappears from every ExploreFeed source (the feed reads the newest 500
  /// hidden ids, cached 60 s per uid and normally refreshed by the caller's own write on the same instance, best effort),
  /// and the author's affinity for RECOMMENDED goes down. Idempotent: hiding the same post again is OK and changes
  /// nothing (the first record is kept; its 90-day expiry is not extended). The post must be viewable by the caller, else
  /// it is refused like other post writes (NOT_FOUND-style, never revealing a blocked or protected post). Flags:
  /// "search", then "explore_feed", both before any read. Rate limit: the AddBookmark / RemoveBookmark per-minute bucket
  /// (RATE_LIMIT_BOOKMARKS_PER_MIN, shared with them, per uid per instance) and its own per-uid daily call cap
  /// (EXPLORE_HIDDEN_PER_DAY, default 300, counting every call) => RESOURCE_EXHAUSTED + RATE_LIMITED, metadata["limit"]
  /// = "explore_hidden_daily". Writes one document; touches no counter and sends no notification. When the author
  /// deletes their account, the records naming them are erased from every user's hidden set.
  $async.Future<MarkNotInterestedResponse> markNotInterested(
          $pb.ClientContext? ctx, MarkNotInterestedRequest request) =>
      _client.invoke<MarkNotInterestedResponse>(ctx, 'SearchService',
          'MarkNotInterested', request, MarkNotInterestedResponse());
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
