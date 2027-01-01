// This is a generated file - do not edit.
//
// Generated from dzeroth/search/v1/search.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports
// ignore_for_file: unused_import

import 'dart:convert' as $convert;
import 'dart:core' as $core;
import 'dart:typed_data' as $typed_data;

import 'package:protobuf/well_known_types/google/protobuf/timestamp.pbjson.dart'
    as $3;

import '../../common/v1/common.pbjson.dart' as $2;
import '../../communities/v1/communities.pbjson.dart' as $5;
import '../../graph/v1/graph.pbjson.dart' as $0;
import '../../lists/v1/lists.pbjson.dart' as $4;
import '../../posts/v1/posts.pbjson.dart' as $1;
import '../../stories/v1/stories.pbjson.dart' as $6;

@$core.Deprecated('Use searchTabDescriptor instead')
const SearchTab$json = {
  '1': 'SearchTab',
  '2': [
    {'1': 'SEARCH_TAB_UNSPECIFIED', '2': 0},
    {'1': 'SEARCH_TAB_TOP', '2': 1},
    {'1': 'SEARCH_TAB_LATEST', '2': 2},
    {'1': 'SEARCH_TAB_MEDIA', '2': 3},
  ],
};

/// Descriptor for `SearchTab`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List searchTabDescriptor = $convert.base64Decode(
    'CglTZWFyY2hUYWISGgoWU0VBUkNIX1RBQl9VTlNQRUNJRklFRBAAEhIKDlNFQVJDSF9UQUJfVE'
    '9QEAESFQoRU0VBUkNIX1RBQl9MQVRFU1QQAhIUChBTRUFSQ0hfVEFCX01FRElBEAM=');

@$core.Deprecated('Use exploreFeedSourceDescriptor instead')
const ExploreFeedSource$json = {
  '1': 'ExploreFeedSource',
  '2': [
    {'1': 'EXPLORE_FEED_SOURCE_UNSPECIFIED', '2': 0},
    {'1': 'EXPLORE_FEED_SOURCE_FOLLOWING', '2': 1},
    {'1': 'EXPLORE_FEED_SOURCE_VIRAL', '2': 2},
    {'1': 'EXPLORE_FEED_SOURCE_RECOMMENDED', '2': 3},
  ],
};

/// Descriptor for `ExploreFeedSource`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List exploreFeedSourceDescriptor = $convert.base64Decode(
    'ChFFeHBsb3JlRmVlZFNvdXJjZRIjCh9FWFBMT1JFX0ZFRURfU09VUkNFX1VOU1BFQ0lGSUVEEA'
    'ASIQodRVhQTE9SRV9GRUVEX1NPVVJDRV9GT0xMT1dJTkcQARIdChlFWFBMT1JFX0ZFRURfU09V'
    'UkNFX1ZJUkFMEAISIwofRVhQTE9SRV9GRUVEX1NPVVJDRV9SRUNPTU1FTkRFRBAD');

@$core.Deprecated('Use searchPeopleRequestDescriptor instead')
const SearchPeopleRequest$json = {
  '1': 'SearchPeopleRequest',
  '2': [
    {'1': 'query', '3': 1, '4': 1, '5': 9, '10': 'query'},
    {'1': 'limit', '3': 2, '4': 1, '5': 5, '10': 'limit'},
  ],
};

/// Descriptor for `SearchPeopleRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List searchPeopleRequestDescriptor = $convert.base64Decode(
    'ChNTZWFyY2hQZW9wbGVSZXF1ZXN0EhQKBXF1ZXJ5GAEgASgJUgVxdWVyeRIUCgVsaW1pdBgCIA'
    'EoBVIFbGltaXQ=');

@$core.Deprecated('Use searchPeopleResponseDescriptor instead')
const SearchPeopleResponse$json = {
  '1': 'SearchPeopleResponse',
  '2': [
    {
      '1': 'users',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.graph.v1.UserListItem',
      '10': 'users'
    },
    {
      '1': 'unsupported_query',
      '3': 2,
      '4': 1,
      '5': 8,
      '10': 'unsupportedQuery'
    },
  ],
};

/// Descriptor for `SearchPeopleResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List searchPeopleResponseDescriptor = $convert.base64Decode(
    'ChRTZWFyY2hQZW9wbGVSZXNwb25zZRI0CgV1c2VycxgBIAMoCzIeLmR6ZXJvdGguZ3JhcGgudj'
    'EuVXNlckxpc3RJdGVtUgV1c2VycxIrChF1bnN1cHBvcnRlZF9xdWVyeRgCIAEoCFIQdW5zdXBw'
    'b3J0ZWRRdWVyeQ==');

@$core.Deprecated('Use searchPostsRequestDescriptor instead')
const SearchPostsRequest$json = {
  '1': 'SearchPostsRequest',
  '2': [
    {'1': 'query', '3': 1, '4': 1, '5': 9, '10': 'query'},
    {
      '1': 'tab',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.search.v1.SearchTab',
      '10': 'tab'
    },
    {'1': 'page_size', '3': 3, '4': 1, '5': 5, '10': 'pageSize'},
    {'1': 'page_token', '3': 4, '4': 1, '5': 9, '10': 'pageToken'},
    {'1': 'from_following', '3': 5, '4': 1, '5': 8, '10': 'fromFollowing'},
  ],
};

/// Descriptor for `SearchPostsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List searchPostsRequestDescriptor = $convert.base64Decode(
    'ChJTZWFyY2hQb3N0c1JlcXVlc3QSFAoFcXVlcnkYASABKAlSBXF1ZXJ5Ei4KA3RhYhgCIAEoDj'
    'IcLmR6ZXJvdGguc2VhcmNoLnYxLlNlYXJjaFRhYlIDdGFiEhsKCXBhZ2Vfc2l6ZRgDIAEoBVII'
    'cGFnZVNpemUSHQoKcGFnZV90b2tlbhgEIAEoCVIJcGFnZVRva2VuEiUKDmZyb21fZm9sbG93aW'
    '5nGAUgASgIUg1mcm9tRm9sbG93aW5n');

@$core.Deprecated('Use searchPostsResponseDescriptor instead')
const SearchPostsResponse$json = {
  '1': 'SearchPostsResponse',
  '2': [
    {
      '1': 'posts',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.posts.v1.PostView',
      '10': 'posts'
    },
    {'1': 'next_page_token', '3': 2, '4': 1, '5': 9, '10': 'nextPageToken'},
    {'1': 'normalized_tag', '3': 3, '4': 1, '5': 9, '10': 'normalizedTag'},
    {
      '1': 'unsupported_query',
      '3': 4,
      '4': 1,
      '5': 8,
      '10': 'unsupportedQuery'
    },
  ],
};

/// Descriptor for `SearchPostsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List searchPostsResponseDescriptor = $convert.base64Decode(
    'ChNTZWFyY2hQb3N0c1Jlc3BvbnNlEjAKBXBvc3RzGAEgAygLMhouZHplcm90aC5wb3N0cy52MS'
    '5Qb3N0Vmlld1IFcG9zdHMSJgoPbmV4dF9wYWdlX3Rva2VuGAIgASgJUg1uZXh0UGFnZVRva2Vu'
    'EiUKDm5vcm1hbGl6ZWRfdGFnGAMgASgJUg1ub3JtYWxpemVkVGFnEisKEXVuc3VwcG9ydGVkX3'
    'F1ZXJ5GAQgASgIUhB1bnN1cHBvcnRlZFF1ZXJ5');

@$core.Deprecated('Use exploreMediaRequestDescriptor instead')
const ExploreMediaRequest$json = {
  '1': 'ExploreMediaRequest',
  '2': [
    {'1': 'page_size', '3': 1, '4': 1, '5': 5, '10': 'pageSize'},
    {'1': 'page_token', '3': 2, '4': 1, '5': 9, '10': 'pageToken'},
  ],
};

/// Descriptor for `ExploreMediaRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List exploreMediaRequestDescriptor = $convert.base64Decode(
    'ChNFeHBsb3JlTWVkaWFSZXF1ZXN0EhsKCXBhZ2Vfc2l6ZRgBIAEoBVIIcGFnZVNpemUSHQoKcG'
    'FnZV90b2tlbhgCIAEoCVIJcGFnZVRva2Vu');

@$core.Deprecated('Use exploreMediaResponseDescriptor instead')
const ExploreMediaResponse$json = {
  '1': 'ExploreMediaResponse',
  '2': [
    {
      '1': 'posts',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.posts.v1.PostView',
      '10': 'posts'
    },
    {'1': 'next_page_token', '3': 2, '4': 1, '5': 9, '10': 'nextPageToken'},
  ],
};

/// Descriptor for `ExploreMediaResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List exploreMediaResponseDescriptor = $convert.base64Decode(
    'ChRFeHBsb3JlTWVkaWFSZXNwb25zZRIwCgVwb3N0cxgBIAMoCzIaLmR6ZXJvdGgucG9zdHMudj'
    'EuUG9zdFZpZXdSBXBvc3RzEiYKD25leHRfcGFnZV90b2tlbhgCIAEoCVINbmV4dFBhZ2VUb2tl'
    'bg==');

@$core.Deprecated('Use explorePostsRequestDescriptor instead')
const ExplorePostsRequest$json = {
  '1': 'ExplorePostsRequest',
  '2': [
    {'1': 'page_size', '3': 1, '4': 1, '5': 5, '10': 'pageSize'},
    {'1': 'page_token', '3': 2, '4': 1, '5': 9, '10': 'pageToken'},
  ],
};

/// Descriptor for `ExplorePostsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List explorePostsRequestDescriptor = $convert.base64Decode(
    'ChNFeHBsb3JlUG9zdHNSZXF1ZXN0EhsKCXBhZ2Vfc2l6ZRgBIAEoBVIIcGFnZVNpemUSHQoKcG'
    'FnZV90b2tlbhgCIAEoCVIJcGFnZVRva2Vu');

@$core.Deprecated('Use explorePostsResponseDescriptor instead')
const ExplorePostsResponse$json = {
  '1': 'ExplorePostsResponse',
  '2': [
    {
      '1': 'posts',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.posts.v1.PostView',
      '10': 'posts'
    },
    {'1': 'next_page_token', '3': 2, '4': 1, '5': 9, '10': 'nextPageToken'},
  ],
};

/// Descriptor for `ExplorePostsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List explorePostsResponseDescriptor = $convert.base64Decode(
    'ChRFeHBsb3JlUG9zdHNSZXNwb25zZRIwCgVwb3N0cxgBIAMoCzIaLmR6ZXJvdGgucG9zdHMudj'
    'EuUG9zdFZpZXdSBXBvc3RzEiYKD25leHRfcGFnZV90b2tlbhgCIAEoCVINbmV4dFBhZ2VUb2tl'
    'bg==');

@$core.Deprecated('Use exploreFeedRequestDescriptor instead')
const ExploreFeedRequest$json = {
  '1': 'ExploreFeedRequest',
  '2': [
    {'1': 'page_size', '3': 1, '4': 1, '5': 5, '10': 'pageSize'},
    {'1': 'page_token', '3': 2, '4': 1, '5': 9, '10': 'pageToken'},
  ],
};

/// Descriptor for `ExploreFeedRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List exploreFeedRequestDescriptor = $convert.base64Decode(
    'ChJFeHBsb3JlRmVlZFJlcXVlc3QSGwoJcGFnZV9zaXplGAEgASgFUghwYWdlU2l6ZRIdCgpwYW'
    'dlX3Rva2VuGAIgASgJUglwYWdlVG9rZW4=');

@$core.Deprecated('Use exploreFeedItemDescriptor instead')
const ExploreFeedItem$json = {
  '1': 'ExploreFeedItem',
  '2': [
    {
      '1': 'post',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.posts.v1.PostView',
      '10': 'post'
    },
    {
      '1': 'source',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.search.v1.ExploreFeedSource',
      '10': 'source'
    },
  ],
};

/// Descriptor for `ExploreFeedItem`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List exploreFeedItemDescriptor = $convert.base64Decode(
    'Cg9FeHBsb3JlRmVlZEl0ZW0SLgoEcG9zdBgBIAEoCzIaLmR6ZXJvdGgucG9zdHMudjEuUG9zdF'
    'ZpZXdSBHBvc3QSPAoGc291cmNlGAIgASgOMiQuZHplcm90aC5zZWFyY2gudjEuRXhwbG9yZUZl'
    'ZWRTb3VyY2VSBnNvdXJjZQ==');

@$core.Deprecated('Use exploreFeedResponseDescriptor instead')
const ExploreFeedResponse$json = {
  '1': 'ExploreFeedResponse',
  '2': [
    {
      '1': 'items',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.search.v1.ExploreFeedItem',
      '10': 'items'
    },
    {'1': 'next_page_token', '3': 2, '4': 1, '5': 9, '10': 'nextPageToken'},
  ],
};

/// Descriptor for `ExploreFeedResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List exploreFeedResponseDescriptor = $convert.base64Decode(
    'ChNFeHBsb3JlRmVlZFJlc3BvbnNlEjgKBWl0ZW1zGAEgAygLMiIuZHplcm90aC5zZWFyY2gudj'
    'EuRXhwbG9yZUZlZWRJdGVtUgVpdGVtcxImCg9uZXh0X3BhZ2VfdG9rZW4YAiABKAlSDW5leHRQ'
    'YWdlVG9rZW4=');

@$core.Deprecated('Use markNotInterestedRequestDescriptor instead')
const MarkNotInterestedRequest$json = {
  '1': 'MarkNotInterestedRequest',
  '2': [
    {'1': 'post_id', '3': 1, '4': 1, '5': 9, '10': 'postId'},
  ],
};

/// Descriptor for `MarkNotInterestedRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List markNotInterestedRequestDescriptor =
    $convert.base64Decode(
        'ChhNYXJrTm90SW50ZXJlc3RlZFJlcXVlc3QSFwoHcG9zdF9pZBgBIAEoCVIGcG9zdElk');

@$core.Deprecated('Use markNotInterestedResponseDescriptor instead')
const MarkNotInterestedResponse$json = {
  '1': 'MarkNotInterestedResponse',
};

/// Descriptor for `MarkNotInterestedResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List markNotInterestedResponseDescriptor =
    $convert.base64Decode('ChlNYXJrTm90SW50ZXJlc3RlZFJlc3BvbnNl');

@$core.Deprecated('Use getTrendsRequestDescriptor instead')
const GetTrendsRequest$json = {
  '1': 'GetTrendsRequest',
  '2': [
    {'1': 'limit', '3': 1, '4': 1, '5': 5, '10': 'limit'},
    {'1': 'prefix', '3': 2, '4': 1, '5': 9, '10': 'prefix'},
  ],
};

/// Descriptor for `GetTrendsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getTrendsRequestDescriptor = $convert.base64Decode(
    'ChBHZXRUcmVuZHNSZXF1ZXN0EhQKBWxpbWl0GAEgASgFUgVsaW1pdBIWCgZwcmVmaXgYAiABKA'
    'lSBnByZWZpeA==');

@$core.Deprecated('Use trendDescriptor instead')
const Trend$json = {
  '1': 'Trend',
  '2': [
    {'1': 'tag', '3': 1, '4': 1, '5': 9, '10': 'tag'},
    {'1': 'post_count', '3': 2, '4': 1, '5': 3, '10': 'postCount'},
    {'1': 'rank', '3': 3, '4': 1, '5': 5, '10': 'rank'},
    {
      '1': 'previous_rank',
      '3': 4,
      '4': 1,
      '5': 5,
      '9': 0,
      '10': 'previousRank',
      '17': true
    },
    {
      '1': 'people',
      '3': 5,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.common.v1.AuthorSnapshot',
      '10': 'people'
    },
  ],
  '8': [
    {'1': '_previous_rank'},
  ],
};

/// Descriptor for `Trend`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List trendDescriptor = $convert.base64Decode(
    'CgVUcmVuZBIQCgN0YWcYASABKAlSA3RhZxIdCgpwb3N0X2NvdW50GAIgASgDUglwb3N0Q291bn'
    'QSEgoEcmFuaxgDIAEoBVIEcmFuaxIoCg1wcmV2aW91c19yYW5rGAQgASgFSABSDHByZXZpb3Vz'
    'UmFua4gBARI5CgZwZW9wbGUYBSADKAsyIS5kemVyb3RoLmNvbW1vbi52MS5BdXRob3JTbmFwc2'
    'hvdFIGcGVvcGxlQhAKDl9wcmV2aW91c19yYW5r');

@$core.Deprecated('Use getTrendsResponseDescriptor instead')
const GetTrendsResponse$json = {
  '1': 'GetTrendsResponse',
  '2': [
    {
      '1': 'trends',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.search.v1.Trend',
      '10': 'trends'
    },
    {
      '1': 'computed_at',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'computedAt'
    },
    {
      '1': 'latest',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.search.v1.Trend',
      '10': 'latest'
    },
  ],
};

/// Descriptor for `GetTrendsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getTrendsResponseDescriptor = $convert.base64Decode(
    'ChFHZXRUcmVuZHNSZXNwb25zZRIwCgZ0cmVuZHMYASADKAsyGC5kemVyb3RoLnNlYXJjaC52MS'
    '5UcmVuZFIGdHJlbmRzEjsKC2NvbXB1dGVkX2F0GAIgASgLMhouZ29vZ2xlLnByb3RvYnVmLlRp'
    'bWVzdGFtcFIKY29tcHV0ZWRBdBIwCgZsYXRlc3QYAyABKAsyGC5kemVyb3RoLnNlYXJjaC52MS'
    '5UcmVuZFIGbGF0ZXN0');

@$core.Deprecated('Use searchListsRequestDescriptor instead')
const SearchListsRequest$json = {
  '1': 'SearchListsRequest',
  '2': [
    {'1': 'query', '3': 1, '4': 1, '5': 9, '10': 'query'},
    {'1': 'page_size', '3': 2, '4': 1, '5': 5, '10': 'pageSize'},
    {'1': 'page_token', '3': 3, '4': 1, '5': 9, '10': 'pageToken'},
  ],
};

/// Descriptor for `SearchListsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List searchListsRequestDescriptor = $convert.base64Decode(
    'ChJTZWFyY2hMaXN0c1JlcXVlc3QSFAoFcXVlcnkYASABKAlSBXF1ZXJ5EhsKCXBhZ2Vfc2l6ZR'
    'gCIAEoBVIIcGFnZVNpemUSHQoKcGFnZV90b2tlbhgDIAEoCVIJcGFnZVRva2Vu');

@$core.Deprecated('Use searchListsResponseDescriptor instead')
const SearchListsResponse$json = {
  '1': 'SearchListsResponse',
  '2': [
    {
      '1': 'lists',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.lists.v1.ListInfo',
      '10': 'lists'
    },
    {'1': 'next_page_token', '3': 2, '4': 1, '5': 9, '10': 'nextPageToken'},
  ],
};

/// Descriptor for `SearchListsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List searchListsResponseDescriptor = $convert.base64Decode(
    'ChNTZWFyY2hMaXN0c1Jlc3BvbnNlEjAKBWxpc3RzGAEgAygLMhouZHplcm90aC5saXN0cy52MS'
    '5MaXN0SW5mb1IFbGlzdHMSJgoPbmV4dF9wYWdlX3Rva2VuGAIgASgJUg1uZXh0UGFnZVRva2Vu');

@$core.Deprecated('Use searchCommunitiesRequestDescriptor instead')
const SearchCommunitiesRequest$json = {
  '1': 'SearchCommunitiesRequest',
  '2': [
    {'1': 'query', '3': 1, '4': 1, '5': 9, '10': 'query'},
    {'1': 'page_size', '3': 2, '4': 1, '5': 5, '10': 'pageSize'},
    {'1': 'page_token', '3': 3, '4': 1, '5': 9, '10': 'pageToken'},
  ],
};

/// Descriptor for `SearchCommunitiesRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List searchCommunitiesRequestDescriptor =
    $convert.base64Decode(
        'ChhTZWFyY2hDb21tdW5pdGllc1JlcXVlc3QSFAoFcXVlcnkYASABKAlSBXF1ZXJ5EhsKCXBhZ2'
        'Vfc2l6ZRgCIAEoBVIIcGFnZVNpemUSHQoKcGFnZV90b2tlbhgDIAEoCVIJcGFnZVRva2Vu');

@$core.Deprecated('Use searchCommunitiesResponseDescriptor instead')
const SearchCommunitiesResponse$json = {
  '1': 'SearchCommunitiesResponse',
  '2': [
    {
      '1': 'communities',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.communities.v1.Community',
      '10': 'communities'
    },
    {'1': 'next_page_token', '3': 2, '4': 1, '5': 9, '10': 'nextPageToken'},
  ],
};

/// Descriptor for `SearchCommunitiesResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List searchCommunitiesResponseDescriptor = $convert.base64Decode(
    'ChlTZWFyY2hDb21tdW5pdGllc1Jlc3BvbnNlEkMKC2NvbW11bml0aWVzGAEgAygLMiEuZHplcm'
    '90aC5jb21tdW5pdGllcy52MS5Db21tdW5pdHlSC2NvbW11bml0aWVzEiYKD25leHRfcGFnZV90'
    'b2tlbhgCIAEoCVINbmV4dFBhZ2VUb2tlbg==');

const $core.Map<$core.String, $core.dynamic> SearchServiceBase$json = {
  '1': 'SearchService',
  '2': [
    {
      '1': 'SearchPeople',
      '2': '.dzeroth.search.v1.SearchPeopleRequest',
      '3': '.dzeroth.search.v1.SearchPeopleResponse',
      '4': {'34': 1},
    },
    {
      '1': 'SearchPosts',
      '2': '.dzeroth.search.v1.SearchPostsRequest',
      '3': '.dzeroth.search.v1.SearchPostsResponse',
      '4': {'34': 1},
    },
    {
      '1': 'GetTrends',
      '2': '.dzeroth.search.v1.GetTrendsRequest',
      '3': '.dzeroth.search.v1.GetTrendsResponse',
      '4': {'34': 1},
    },
    {
      '1': 'SearchLists',
      '2': '.dzeroth.search.v1.SearchListsRequest',
      '3': '.dzeroth.search.v1.SearchListsResponse',
      '4': {'34': 1},
    },
    {
      '1': 'SearchCommunities',
      '2': '.dzeroth.search.v1.SearchCommunitiesRequest',
      '3': '.dzeroth.search.v1.SearchCommunitiesResponse',
      '4': {'34': 1},
    },
    {
      '1': 'ExploreMedia',
      '2': '.dzeroth.search.v1.ExploreMediaRequest',
      '3': '.dzeroth.search.v1.ExploreMediaResponse',
      '4': {'34': 1},
    },
    {
      '1': 'ExplorePosts',
      '2': '.dzeroth.search.v1.ExplorePostsRequest',
      '3': '.dzeroth.search.v1.ExplorePostsResponse',
      '4': {'34': 1},
    },
    {
      '1': 'ExploreFeed',
      '2': '.dzeroth.search.v1.ExploreFeedRequest',
      '3': '.dzeroth.search.v1.ExploreFeedResponse',
      '4': {'34': 1},
    },
    {
      '1': 'MarkNotInterested',
      '2': '.dzeroth.search.v1.MarkNotInterestedRequest',
      '3': '.dzeroth.search.v1.MarkNotInterestedResponse',
      '4': {'34': 2},
    },
  ],
};

@$core.Deprecated('Use searchServiceDescriptor instead')
const $core.Map<$core.String, $core.Map<$core.String, $core.dynamic>>
    SearchServiceBase$messageJson = {
  '.dzeroth.search.v1.SearchPeopleRequest': SearchPeopleRequest$json,
  '.dzeroth.search.v1.SearchPeopleResponse': SearchPeopleResponse$json,
  '.dzeroth.graph.v1.UserListItem': $0.UserListItem$json,
  '.dzeroth.common.v1.AuthorSnapshot': $2.AuthorSnapshot$json,
  '.google.protobuf.Timestamp': $3.Timestamp$json,
  '.dzeroth.graph.v1.Relationship': $0.Relationship$json,
  '.dzeroth.search.v1.SearchPostsRequest': SearchPostsRequest$json,
  '.dzeroth.search.v1.SearchPostsResponse': SearchPostsResponse$json,
  '.dzeroth.posts.v1.PostView': $1.PostView$json,
  '.dzeroth.posts.v1.Post': $1.Post$json,
  '.dzeroth.common.v1.MediaRef': $2.MediaRef$json,
  '.dzeroth.posts.v1.EmbeddedPost': $1.EmbeddedPost$json,
  '.dzeroth.posts.v1.Poll': $1.Poll$json,
  '.dzeroth.posts.v1.PollChoice': $1.PollChoice$json,
  '.dzeroth.posts.v1.ArticlePreview': $1.ArticlePreview$json,
  '.dzeroth.stories.v1.StorySummary': $6.StorySummary$json,
  '.dzeroth.stories.v1.LeadNote': $6.LeadNote$json,
  '.dzeroth.posts.v1.Mention': $1.Mention$json,
  '.dzeroth.posts.v1.CommunityRef': $1.CommunityRef$json,
  '.dzeroth.posts.v1.BeaconPreview': $1.BeaconPreview$json,
  '.dzeroth.search.v1.GetTrendsRequest': GetTrendsRequest$json,
  '.dzeroth.search.v1.GetTrendsResponse': GetTrendsResponse$json,
  '.dzeroth.search.v1.Trend': Trend$json,
  '.dzeroth.search.v1.SearchListsRequest': SearchListsRequest$json,
  '.dzeroth.search.v1.SearchListsResponse': SearchListsResponse$json,
  '.dzeroth.lists.v1.ListInfo': $4.ListInfo$json,
  '.dzeroth.search.v1.SearchCommunitiesRequest': SearchCommunitiesRequest$json,
  '.dzeroth.search.v1.SearchCommunitiesResponse':
      SearchCommunitiesResponse$json,
  '.dzeroth.communities.v1.Community': $5.Community$json,
  '.dzeroth.search.v1.ExploreMediaRequest': ExploreMediaRequest$json,
  '.dzeroth.search.v1.ExploreMediaResponse': ExploreMediaResponse$json,
  '.dzeroth.search.v1.ExplorePostsRequest': ExplorePostsRequest$json,
  '.dzeroth.search.v1.ExplorePostsResponse': ExplorePostsResponse$json,
  '.dzeroth.search.v1.ExploreFeedRequest': ExploreFeedRequest$json,
  '.dzeroth.search.v1.ExploreFeedResponse': ExploreFeedResponse$json,
  '.dzeroth.search.v1.ExploreFeedItem': ExploreFeedItem$json,
  '.dzeroth.search.v1.MarkNotInterestedRequest': MarkNotInterestedRequest$json,
  '.dzeroth.search.v1.MarkNotInterestedResponse':
      MarkNotInterestedResponse$json,
};

/// Descriptor for `SearchService`. Decode as a `google.protobuf.ServiceDescriptorProto`.
final $typed_data.Uint8List searchServiceDescriptor = $convert.base64Decode(
    'Cg1TZWFyY2hTZXJ2aWNlEmQKDFNlYXJjaFBlb3BsZRImLmR6ZXJvdGguc2VhcmNoLnYxLlNlYX'
    'JjaFBlb3BsZVJlcXVlc3QaJy5kemVyb3RoLnNlYXJjaC52MS5TZWFyY2hQZW9wbGVSZXNwb25z'
    'ZSIDkAIBEmEKC1NlYXJjaFBvc3RzEiUuZHplcm90aC5zZWFyY2gudjEuU2VhcmNoUG9zdHNSZX'
    'F1ZXN0GiYuZHplcm90aC5zZWFyY2gudjEuU2VhcmNoUG9zdHNSZXNwb25zZSIDkAIBElsKCUdl'
    'dFRyZW5kcxIjLmR6ZXJvdGguc2VhcmNoLnYxLkdldFRyZW5kc1JlcXVlc3QaJC5kemVyb3RoLn'
    'NlYXJjaC52MS5HZXRUcmVuZHNSZXNwb25zZSIDkAIBEmEKC1NlYXJjaExpc3RzEiUuZHplcm90'
    'aC5zZWFyY2gudjEuU2VhcmNoTGlzdHNSZXF1ZXN0GiYuZHplcm90aC5zZWFyY2gudjEuU2Vhcm'
    'NoTGlzdHNSZXNwb25zZSIDkAIBEnMKEVNlYXJjaENvbW11bml0aWVzEisuZHplcm90aC5zZWFy'
    'Y2gudjEuU2VhcmNoQ29tbXVuaXRpZXNSZXF1ZXN0GiwuZHplcm90aC5zZWFyY2gudjEuU2Vhcm'
    'NoQ29tbXVuaXRpZXNSZXNwb25zZSIDkAIBEmQKDEV4cGxvcmVNZWRpYRImLmR6ZXJvdGguc2Vh'
    'cmNoLnYxLkV4cGxvcmVNZWRpYVJlcXVlc3QaJy5kemVyb3RoLnNlYXJjaC52MS5FeHBsb3JlTW'
    'VkaWFSZXNwb25zZSIDkAIBEmQKDEV4cGxvcmVQb3N0cxImLmR6ZXJvdGguc2VhcmNoLnYxLkV4'
    'cGxvcmVQb3N0c1JlcXVlc3QaJy5kemVyb3RoLnNlYXJjaC52MS5FeHBsb3JlUG9zdHNSZXNwb2'
    '5zZSIDkAIBEmEKC0V4cGxvcmVGZWVkEiUuZHplcm90aC5zZWFyY2gudjEuRXhwbG9yZUZlZWRS'
    'ZXF1ZXN0GiYuZHplcm90aC5zZWFyY2gudjEuRXhwbG9yZUZlZWRSZXNwb25zZSIDkAIBEnMKEU'
    '1hcmtOb3RJbnRlcmVzdGVkEisuZHplcm90aC5zZWFyY2gudjEuTWFya05vdEludGVyZXN0ZWRS'
    'ZXF1ZXN0GiwuZHplcm90aC5zZWFyY2gudjEuTWFya05vdEludGVyZXN0ZWRSZXNwb25zZSIDkA'
    'IC');
