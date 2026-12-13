//
//  Generated code. Do not modify.
//  source: dzeroth/communities/v1/communities.proto
//

import "package:connectrpc/connect.dart" as connect;
import "communities.pb.dart" as dzerothcommunitiesv1communities;
import "communities.connect.spec.dart" as specs;

extension type CommunityServiceClient (connect.Transport _transport) {
  /// Create a community owned by the caller, who becomes its first member. In allowlist mode (COMMUNITY_CREATION, the
  /// default) it needs the caller in COMMUNITY_CREATORS, checked first (FORBIDDEN "not_creator", before any lookup), then
  /// the text rules. In open mode the text rules come first, then one cached profile read: a protected account =>
  /// PROTECTED_ACCOUNT; an account younger than COMMUNITY_CREATE_MIN_ACCOUNT_AGE => FORBIDDEN "account_too_new" (creators
  /// skip it); and in the transaction, a create less than 24 h after the caller's last one => LIMIT_REACHED
  /// "communities_created_daily" (creators skip it). The owned cap is exact and lifetime (there is no delete).
  /// One transaction: idempotency doc, the caller's communityMemberships (the owned and joined caps), then Create
  /// communities/{id} with a fresh Snowflake id (status ACTIVE, the requested visibility, memberCount 1), the owner's member
  /// doc (JOINED) and the memberships doc (owned and joined += id). At COMMUNITIES_MAX_OWNED (2) => LIMIT_REACHED
  /// "communities_owned"; at COMMUNITIES_MAX_JOINED (50) => LIMIT_REACHED "communities_joined"; both write nothing.
  Future<dzerothcommunitiesv1communities.CreateCommunityResponse> createCommunity(
    dzerothcommunitiesv1communities.CreateCommunityRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.CommunityService.createCommunity,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Change a community's name, description, rules, category or avatar. Owner only, whether or not the owner is in
  /// COMMUNITY_CREATORS (an owner by hand-over edits like the creator did): anyone else => FORBIDDEN "not_owner";
  /// ARCHIVED => COMMUNITY_STATE "community_archived". Only the
  /// fields that are set change; the text rules are CreateCommunity's.
  /// A rename does not rewrite the label of earlier posts (Post.community is a snapshot at post time); the community's
  /// own page and feed header show the current name.
  /// One transaction: idempotency doc, the community (fresh), the owner's memberships (modlogged), then the community
  /// with an EDIT moderation-log entry. A request that changes nothing writes only the idempotency doc.
  /// A new avatar adds one read and one write of media/{id} (communityId set, orphanCheckAt removed) in the same
  /// transaction; after the commit a replaced or removed avatar is handed to the profile_media_retired job.
  Future<dzerothcommunitiesv1communities.UpdateCommunityResponse> updateCommunity(
    dzerothcommunitiesv1communities.UpdateCommunityRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.CommunityService.updateCommunity,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// One community: the header, its rules, its owner and its moderators. NOT_FOUND for every cause in Status (a SUSPENDED
  /// community is shown to its owner only). viewer_role comes from the community doc and the caller's member doc.
  /// owner and moderators are live rows (identity.Directory, up to 60 s stale) with the caller's relationship to each
  /// (from the caller's graph); every role holder is shown to every viewer whatever the blocks (D7).
  /// A role holder whose account is not ACTIVE is left out for every viewer.
  /// Cached: the community doc 60 s per instance (CACHE_COMMUNITIES_ENTRIES), the member doc 60 s
  /// (CACHE_COMMUNITY_MEMBERS_ENTRIES), profiles through identity.Directory.
  Future<dzerothcommunitiesv1communities.GetCommunityResponse> getCommunity(
    dzerothcommunitiesv1communities.GetCommunityRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.CommunityService.getCommunity,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// The directory (F10): ACTIVE communities in pages of at most 50, in the order `sort` names, in one `category` or all
  /// of them. No search.
  /// No block filtering (D7). viewer_role per row comes from the caller's communityMemberships and each doc's moderatorIds.
  /// - TOP (and UNSPECIFIED): member_count descending, ties by id descending. Query `communities ORDER BY memberCount DESC,
  ///   __name__ DESC LIMIT 50` on the automatic index.
  /// - NEW: newest first, by created_at descending (ties by id descending). Query `communities ORDER BY createdAt DESC,
  ///   __name__ DESC LIMIT 50` on the automatic index.
  /// - With a category, each query adds `category == <name>` on the composite indexes (category ASC, memberCount DESC,
  ///   __name__ DESC) and (category ASC, createdAt DESC, __name__ DESC).
  /// Non-ACTIVE rows are dropped in memory, so a page may hold fewer than 50 while next_page_token is set. page_size is
  /// ignored (every page is one query of 50). next_page_token is set whenever the query returned a full 50; it is sealed
  /// to the caller, the sort and the category. A tampered, expired or foreign token, or one of another sort or
  /// category => VALIDATION "page_token" before any lookup. A sort or category this server does not know => VALIDATION
  /// "sort" or "category".
  /// Cached: the first page of each sort and category is one shared entry per instance, 5 min; later pages are read on
  /// each call. The caller's memberships 60 s.
  Future<dzerothcommunitiesv1communities.ListCommunitiesResponse> listCommunities(
    dzerothcommunitiesv1communities.ListCommunitiesRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.CommunityService.listCommunities,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// The caller's communities: every community the caller is a JOINED member of (owned and moderated ones included),
  /// most recently joined first, read from communityMemberships/{caller} and the community docs (cache-first). ARCHIVED
  /// ones are included with status ARCHIVED. SUSPENDED ones are left out, except the caller's own (status SUSPENDED).
  /// Communities the caller is banned from are not listed. can_create: allowlist mode, the caller is in COMMUNITY_CREATORS (config, no lookup); open
  /// mode, the caller is not protected and is old enough or a creator (one cached profile read). The owned cap and the 24 h
  /// spacing are CreateCommunity's to answer.
  /// Not paged at Stage 0 (at most COMMUNITIES_MAX_JOINED, 50): one response, next_page_token "", whatever page_size
  /// is; a non-empty page_token => VALIDATION "page_token".
  Future<dzerothcommunitiesv1communities.ListMyCommunitiesResponse> listMyCommunities(
    dzerothcommunitiesv1communities.ListMyCommunitiesRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.CommunityService.listMyCommunities,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Join a community. A block in either direction with the owner or a moderator does not refuse it (D7). A protected
  /// account may join (F6). BANNED => FORBIDDEN "banned", writing nothing; ARCHIVED => COMMUNITY_STATE "community_archived".
  /// Already a member (owner and moderators included) => success, the idempotency doc only.
  /// One transaction: idempotency doc, the caller's member doc, the caller's communityMemberships (the joined cap,
  /// exact), then the member doc (JOINED), memberships (joined += id) and a blind Increment
  /// of memberCount. The transaction never reads the community doc (its status comes from the 60 s cache),
  /// so a join burst cannot abort other joins on a read lock; member_count in the response may lag by up to 60 s.
  /// At COMMUNITIES_MAX_JOINED (50) => LIMIT_REACHED "communities_joined".
  /// A PRIVATE community: the join is a request (Join requests above). The transaction also reads the community (the
  /// pending cap) and answers with viewer_role REQUESTED; an existing request => success, unchanged.
  Future<dzerothcommunitiesv1communities.JoinCommunityResponse> joinCommunity(
    dzerothcommunitiesv1communities.JoinCommunityRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.CommunityService.joinCommunity,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Leave a community. The owner => COMMUNITY_STATE "owner", writing nothing. A moderator also leaves moderator_ids, logged as
  /// MODERATOR_LEFT. Not a member (a banned user included: the ban stays) => success, the idempotency doc only.
  /// Allowed in an ARCHIVED community. Leaving does not unpin a Home tab of the community.
  /// One transaction: idempotency doc, the member doc, the caller's memberships (+ the community fresh for a moderator),
  /// then delete the member doc, memberships (joined -= id), memberCount -1 (for a moderator the community write that
  /// also removes the id and appends the log entry), idempotency.
  Future<dzerothcommunitiesv1communities.LeaveCommunityResponse> leaveCommunity(
    dzerothcommunitiesv1communities.LeaveCommunityRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.CommunityService.leaveCommunity,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// A community's member page. filter JOINED (or UNSPECIFIED): its members, owner and moderators included, most recently
  /// joined first (`communityMembers ORDER BY joinedAt DESC, __name__ DESC`, the presence of joinedAt is the filter).
  /// filter BANNED: its banned users, most recently banned first (`ORDER BY bannedAt DESC, __name__ DESC`), for the
  /// owner and moderators only, else FORBIDDEN "not_moderator" after the community read. Both run on the automatic
  /// index (D3). filter MODERATORS: the owner and the moderators (at most 1 + COMMUNITY_MAX_MODERATORS rows, read from the
  /// community document and one batch read of their member docs; no query, no index), owner first then moderators by
  /// user id, for the owner and moderators only, else FORBIDDEN "not_moderator" after the community read; a listed user
  /// whose member doc is not JOINED is left out. Any other filter value => VALIDATION "filter" (after the flag gate,
  /// before any lookup). Each row carries the user's role and UserListItem.since = joinedAt (JOINED, MODERATORS) or
  /// bannedAt (BANNED).
  /// Rows whose account is not ACTIVE are left out, and so are the D7 drops for the caller (header comment: a block
  /// either way drops the row unless the caller is the owner or a moderator, who see every member; a muted member is
  /// shown). A protected member (user.is_private) is left out for a caller who is not the owner, a moderator, that
  /// member or an approved follower of it (a pending request is not approval); a protected owner or moderator is
  /// always listed, and member_count still counts every member. So a page may be
  /// short while next_page_token is set: keep following it. user.is_private is set (live row).
  /// Paging: page_size 0 => 20, max 50 (clamped); page_token is sealed, bound to the caller, the community and the
  /// effective filter (UNSPECIFIED and JOINED bind the same), and expires after 24 h (expired, foreign or tampered =>
  /// VALIDATION "page_token", before any lookup).
  Future<dzerothcommunitiesv1communities.ListCommunityMembersResponse> listCommunityMembers(
    dzerothcommunitiesv1communities.ListCommunityMembersRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.CommunityService.listCommunityMembers,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Find members of one community by handle prefix (F36). Flags: communities, then community_member_search (header).
  /// prefix: one optional leading "@", then 2-15 characters of [A-Za-z0-9_] (matched lower-cased), else VALIDATION
  /// "prefix", before any lookup. limit: 0 => 20, clamped to 1..20 (never a validation error). filter: UNSPECIFIED or
  /// JOINED searches the members (anyone who may list them); BANNED the banned users, for the owner and moderators only,
  /// else FORBIDDEN "not_moderator" after the community read (as on the Banned page); any other value => VALIDATION
  /// "filter". A missing or SUSPENDED community is the one NOT_FOUND.
  /// How: the first `limit` handles of the WHOLE platform that start with the prefix (identity's handle-prefix query,
  /// through the same 60 s per-instance (prefix, limit) cache SearchPeople uses), then one batch read of those users'
  /// member docs in this community, keeping the ones in the filter's state. So it answers at most `limit` rows and a
  /// member whose handle shares a very common prefix with many non-members can be missed: the client says "No members
  /// found for that handle. Try more of their handle.", never "not a member". Display names are not searched. Rows are
  /// built exactly as on ListCommunityMembers (live row, role, since, account not ACTIVE left out, the D7 block drops
  /// for a caller who is not the owner or a moderator), in handle order. There is no page_token: the owner approved this
  /// exception to the cursor rule (2026-11-09), because the answer is a bounded top-N, not a list to page through.
  Future<dzerothcommunitiesv1communities.SearchCommunityMembersResponse> searchCommunityMembers(
    dzerothcommunitiesv1communities.SearchCommunityMembersRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.CommunityService.searchCommunityMembers,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Hide a post from this community's view, or a reply from its conversations.
  /// Owner or moderator, else FORBIDDEN "not_moderator"; ARCHIVED => COMMUNITY_STATE "community_archived".
  /// post_id must be a root post created into this community (Post.community.id == community_id) or a reply at any
  /// depth of a conversation whose root was. Anything else (a reply in another community's conversation or in one with
  /// no community, a REPOST, a missing post) and a post or reply the platform removed (taken down, or hidden with its
  /// suspended author) => NOT_FOUND "post not found", writing nothing; so a hide and restore can never erase a platform
  /// removal (L-2). A moderator who is not the owner cannot act on a post or reply whose author is the owner or
  /// another moderator now => FORBIDDEN "not_owner", writing nothing; the owner acts on every one, a moderator on their own and
  /// on everyone else's (F16).
  /// A root post leaves the community's feed and loses its label on every surface. A reply leaves the community's
  /// threads: GetThread drops it for every caller but its author, and as a parent returns it unavailable. Both stay on
  /// the author's profile, in search and on a direct link (GetPost), with their likes and reposts, and a hide is never
  /// a takedown. Already hidden => success, the idempotency doc only. A block either way does not refuse it
  /// (F14).
  /// One transaction (posts.CommunityModerator): idempotency doc, the community (fresh), the actor's memberships, the
  /// post (fresh), then the post (field-level: communityHidden and the hide time set; a root also loses communityId),
  /// the community (a HIDE log entry, at most 100 kept; for a root also recentRemovals += {post, now}, at most 50 kept;
  /// a reply adds no recentRemovals entry) and idempotency. Feeds on this instance drop a root at once; other devices
  /// drop it at their next refresh (GetCommunityTimeline removed_ids, within 60 s). A device keeps a reply in a thread
  /// it already loaded until it loads the thread again.
  Future<dzerothcommunitiesv1communities.HideCommunityPostResponse> hideCommunityPost(
    dzerothcommunitiesv1communities.HideCommunityPostRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.CommunityService.hideCommunityPost,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Restore a post or reply a moderator hid in this community: the reverse of HideCommunityPost, with the same roles,
  /// rules (the F16 "not_owner" and the platform-removal NOT_FOUND included) and errors. A root re-enters the
  /// community's feed and gets its label back; its recentRemovals entry is deleted, so it is never listed in
  /// removed_ids (a device that dropped it gets it back at its next cold open). A reply returns to GetThread for every
  /// caller. A post that is not hidden => success, the idempotency doc only. A RESTORE log entry is appended.
  Future<dzerothcommunitiesv1communities.RestoreCommunityPostResponse> restoreCommunityPost(
    dzerothcommunitiesv1communities.RestoreCommunityPostRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.CommunityService.restoreCommunityPost,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Change one user's standing in a community. user_id: [A-Za-z0-9-]{1,128}; a target that is missing or
  /// not ACTIVE => NOT_FOUND "user not found", whatever the blocks (F14). ARCHIVED => COMMUNITY_STATE
  /// "community_archived".
  /// - BAN, UNBAN: owner or moderator, else FORBIDDEN "not_moderator". The target must be a plain member or a non-member
  ///   (a ban of a raider who already left is allowed): a moderator target => COMMUNITY_STATE "moderator" for the owner
  ///   (remove the role first) and FORBIDDEN "not_owner" for a moderator; the owner as target => FORBIDDEN "not_owner"
  ///   for a moderator and VALIDATION "user_id" for the owner (themselves). A ban makes the member doc BANNED, moves the
  ///   community from the target's joined to banned and lowers memberCount by 1 if the target was JOINED; it never hides
  ///   earlier posts. UNBAN deletes the record; the user may join again.
  /// - MAKE_MODERATOR, REMOVE_MODERATOR: the owner only, else FORBIDDEN "not_owner". The target must be a JOINED member
  ///   other than the owner, else VALIDATION "user_id". At COMMUNITY_MAX_MODERATORS (10) => LIMIT_REACHED
  ///   "community_moderators". Moderators are kept in appointment order (the first is the longest serving, F12).
  /// - REMOVE_MEMBER: owner or moderator, with BAN's rules for the target. A JOINED target leaves (the member doc is
  ///   deleted, memberCount drops by 1, the community leaves the target's joined) and may join again at once; nothing
  ///   is banned. A target that is not JOINED (never joined, already left, or BANNED) changes nothing.
  /// - TRANSFER_OWNERSHIP: the owner only, else FORBIDDEN "not_owner". The target must be a moderator, else
  ///   VALIDATION "user_id". The target becomes the owner (leaving moderator_ids; the community moves to their owned)
  ///   and the former owner becomes the newest moderator (the community leaves their owned), so the moderator count is
  ///   unchanged. The former owner may then leave or be removed as moderator by the new owner.
  /// A request that changes nothing (a repeated ban, an unban of a user not banned, appointing a moderator again)
  /// writes the idempotency doc only. Every change appends one log entry (BAN, UNBAN, MAKE_MODERATOR,
  /// REMOVE_MODERATOR, REMOVE_MEMBER, or OWNER_HANDOVER for a transfer) naming the actor and the target, and adds the
  /// community to both users' memberships modlogged. The target is notified of every change (notifications
  /// COMMUNITY_* types); a replay or a request that changes nothing notifies nobody.
  /// action UNSPECIFIED => VALIDATION "action".
  /// One transaction: idempotency doc, the community (fresh), the target's member doc and memberships, the actor's
  /// memberships; the target's profile through identity.Directory.
  Future<dzerothcommunitiesv1communities.SetMemberRoleResponse> setMemberRole(
    dzerothcommunitiesv1communities.SetMemberRoleRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.CommunityService.setMemberRole,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// The community's moderation log, newest first: what the owner and moderators did. Owner and moderators
  /// only, else FORBIDDEN "not_moderator". The community keeps its newest COMMUNITY_MODLOG_MAX (100) entries, so older
  /// ones are gone. Entries never name a post's author; a user who deleted the account reads as actor_deleted or
  /// target_deleted (the action and time stay); an entry written by the platform has no actor and actor_deleted false
  /// (ModerationLogEntry.actor).
  /// Paging: page_size 0 => 25, max 25 (clamped); page_token is sealed, bound to the caller and the community, carries
  /// the last seq returned, and expires after 24 h (expired, foreign or tampered => VALIDATION "page_token", before any lookup).
  Future<dzerothcommunitiesv1communities.ListModerationLogResponse> listModerationLog(
    dzerothcommunitiesv1communities.ListModerationLogRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.CommunityService.listModerationLog,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// The posts and replies the owner or a moderator hid in this community and that are still hidden: the review queue
  /// behind "Hidden posts". Owner and moderators only, else FORBIDDEN "not_moderator" (the role is read cache-first,
  /// up to 60 s stale, like ListModerationLog); missing or SUSPENDED => NOT_FOUND. ARCHIVED is readable.
  /// Rows carry ids and the hide time only (no text): the client shows each post through PostService.GetPost and offers
  /// RestoreCommunityPost. A post the platform removed (taken down, or its author suspended), a REPOST and a root labelled
  /// with another community are never listed: a moderator cannot restore them. Order: post id ascending (oldest post
  /// first), one query on the posts collection's automatic indexes (no composite index).
  /// Paging: page_size 0 => 20, max 50 (clamped); a page may be short (rows that are never listed are skipped);
  /// page_token is sealed, bound to the caller and the community, and expires after 24 h (expired, foreign or tampered =>
  /// VALIDATION "page_token", before any lookup). "" => no more.
  Future<dzerothcommunitiesv1communities.ListHiddenCommunityPostsResponse> listHiddenCommunityPosts(
    dzerothcommunitiesv1communities.ListHiddenCommunityPostsRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.CommunityService.listHiddenCommunityPosts,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Pin (pinned=true) or unpin a root post or quote at the top of the community's feed. Owner and moderators only, else
  /// FORBIDDEN "not_moderator"; missing or SUSPENDED => NOT_FOUND; ARCHIVED => COMMUNITY_STATE "community_archived".
  /// A pin needs a root post or quote created into this community and listed there now (not hidden, not removed by the
  /// platform), else NOT_FOUND "post not found"; an unpin accepts any id on the list (the post may be gone). At most
  /// COMMUNITY_MAX_PINS (3) pins, newest first: a fourth => LIMIT_REACHED "community_pins". Already in the wanted state =>
  /// success, the idempotency doc only. One transaction: idempotency doc, the community (fresh), the actor's
  /// memberships, the post (fresh, pins only), then the community (pinned_post_ids and a PIN or UNPIN log entry) and
  /// idempotency. A hide of a pinned post unpins it in the hide's own write. Counts toward
  /// "community_mod_actions_daily". Returns the community as stored.
  Future<dzerothcommunitiesv1communities.SetCommunityPinResponse> setCommunityPin(
    dzerothcommunitiesv1communities.SetCommunityPinRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.CommunityService.setCommunityPin,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// The posts waiting for approval in this community (Post approval): the queue behind "Posts to review". Owner and
  /// moderators only, else FORBIDDEN "not_moderator" (role cache-first, up to 60 s stale); missing or SUSPENDED =>
  /// NOT_FOUND; ARCHIVED is readable. Rows carry the post's text, author and media count, because a waiting post is
  /// withheld from everyone but its author (GetPost answers "post not found" to a moderator too). Order: post id
  /// ascending (oldest first), one equality query on the posts collection's automatic indexes (no composite index).
  /// Paging as ListHiddenCommunityPosts: page_size 0 => 20, max 50; page_token sealed to the caller and the community,
  /// 24 h; "" => no more.
  Future<dzerothcommunitiesv1communities.ListPendingCommunityPostsResponse> listPendingCommunityPosts(
    dzerothcommunitiesv1communities.ListPendingCommunityPostsRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.CommunityService.listPendingCommunityPosts,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Approve (approve=true) or decline a waiting post. Owner and moderators only, else FORBIDDEN "not_moderator";
  /// missing or SUSPENDED => NOT_FOUND; ARCHIVED => COMMUNITY_STATE "community_archived". A post that is not waiting in
  /// this community (never was, or already decided, or deleted) => success, the idempotency doc only. Approve lists the
  /// post in the community feed (at its creation time); decline keeps it withheld for good (its author still sees it,
  /// marked declined, and may delete it). Both write an APPROVE_POST or DECLINE_POST log entry and notify the author
  /// (community_post_approved, community_post_declined). One transaction: idempotency doc, the community (fresh), the
  /// actor's memberships, the post (fresh), then the post, the community (log) and idempotency. Counts toward
  /// "community_mod_actions_daily".
  Future<dzerothcommunitiesv1communities.DecideCommunityPostResponse> decideCommunityPost(
    dzerothcommunitiesv1communities.DecideCommunityPostRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.CommunityService.decideCommunityPost,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }
}
