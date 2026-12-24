//
//  Generated code. Do not modify.
//  source: dzeroth/search/v1/search.proto
//

import "package:connectrpc/connect.dart" as connect;
import "search.pb.dart" as dzerothsearchv1search;
import "search.connect.spec.dart" as specs;

extension type SearchServiceClient (connect.Transport _transport) {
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
  Future<dzerothsearchv1search.SearchPeopleResponse> searchPeople(
    dzerothsearchv1search.SearchPeopleRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.SearchService.searchPeople,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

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
  Future<dzerothsearchv1search.SearchPostsResponse> searchPosts(
    dzerothsearchv1search.SearchPostsRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.SearchService.searchPosts,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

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
  Future<dzerothsearchv1search.GetTrendsResponse> getTrends(
    dzerothsearchv1search.GetTrendsRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.SearchService.getTrends,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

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
  Future<dzerothsearchv1search.SearchListsResponse> searchLists(
    dzerothsearchv1search.SearchListsRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.SearchService.searchLists,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// ACTIVE communities whose folded name starts with the folded query (F21), in folded-name order, then community id.
  /// query: the SearchLists rules. A SUSPENDED (taken offline by an operator) or ARCHIVED community is never returned (the
  /// query has status == ACTIVE, the directory rule). As in ListCommunities there is no block filtering (D7); viewer_role
  /// is the caller's role (memberships cached 60 s). page_size and page_token: the SearchLists rules (the token is bound
  /// to this RPC). A page is short only at the end.
  /// Flags: "search", "search_lists", "communities". Rate limit: the SearchLists bucket. Cost: one query of at most
  /// page_size documents and the caller's memberships (cached 60 s). Writes nothing.
  Future<dzerothsearchv1search.SearchCommunitiesResponse> searchCommunities(
    dzerothsearchv1search.SearchCommunitiesRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.SearchService.searchCommunities,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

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
  Future<dzerothsearchv1search.ExploreMediaResponse> exploreMedia(
    dzerothsearchv1search.ExploreMediaRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.SearchService.exploreMedia,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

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
  Future<dzerothsearchv1search.ExplorePostsResponse> explorePosts(
    dzerothsearchv1search.ExplorePostsRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.SearchService.explorePosts,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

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
  Future<dzerothsearchv1search.ExploreFeedResponse> exploreFeed(
    dzerothsearchv1search.ExploreFeedRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.SearchService.exploreFeed,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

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
  Future<dzerothsearchv1search.MarkNotInterestedResponse> markNotInterested(
    dzerothsearchv1search.MarkNotInterestedRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.SearchService.markNotInterested,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }
}
