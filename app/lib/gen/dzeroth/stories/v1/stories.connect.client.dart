//
//  Generated code. Do not modify.
//  source: dzeroth/stories/v1/stories.proto
//

import "package:connectrpc/connect.dart" as connect;
import "stories.pb.dart" as dzerothstoriesv1stories;
import "stories.connect.spec.dart" as specs;

/// Full Story: a shared, sourced three-act timeline (Before -> this post -> After) attached to posts that need context.
/// Many posts of the same incident (re-uploads, cropped clips) point at one story, so the context is written once.
/// Invisible by default. A post carries no story until someone adds context to it. Once it does,
/// dzeroth.posts.v1.Post.story carries the StorySummary, but clients draw the pill only once the story has at least one
/// PUBLISHED node (published_node_count > 0) or is SCAM_WARNING; until then the title is sent empty and the story is
/// reached from the post's menu, so the community can rate its pending context. Feeds never read nodes: Post.story is
/// read for a whole page in one batch. Nodes are read only by GetStory, when the reader opens the Full Story sheet.
/// Every RPC acts on a story through a post the caller can see (post_id): NOT_FOUND, the same bytes, when the post is
/// not visible to the caller (missing, deleted, withheld, a block in either direction, followers-only, a community the
/// caller may not read) or does not belong to the story.
/// Feature flag: FEATURE_FULL_STORY (wire name "full_story"), off by default in every environment. Every RPC answers
/// FEATURE_DISABLED (feature=full_story) while it is off for the caller, before any read; Post.story is stripped from every
/// surface while it is globally off (the kill switch). Clients show the pill, the sheet and the "Add Missing Context"
/// row only when GetMe.enabled_features lists "full_story".
/// Community review (the state machine, decided in one Firestore transaction per vote or report):
/// - A new node is PENDING. Any signed-in account may vote on another account's pending or published node: HELPFUL,
///   UNHELPFUL or NO_CONTEXT_NEEDED, one vote per account per node (a new vote replaces the old one).
/// - Promotion: a PENDING node with a source link, helpful_count >= 5 and helpful / (helpful + unhelpful) >= 0.75, its
///   counted helpful votes from at least 3 networks, becomes PUBLISHED, and the story's published_node_count goes up by
///   one. A node without a source link needs more: 10 votes, 0.8 and 4 networks. A node
///   that reports would already freeze is held as FLAGGED_FOR_REVIEW instead, and a node of a SCAM_WARNING story is never
///   published by votes.
/// - Dismissal: a PENDING node with no_context_needed_count >= 3, and no-context votes at least two thirds of the
///   helpful and no-context votes together, becomes REJECTED (trolls on harmless posts). REJECTED is final and is never
///   returned by GetStory.
/// - Reports: one report per account per node. A PUBLISHED node with report_count >= 3 is frozen back to PENDING, the
///   story's published_node_count goes down by one, and the story becomes DISPUTED. It stays DISPUTED while any frozen
///   node waits for an operator.
/// - Story status after a promotion: VERIFIED once it has a published AFTER node that says how it ended (its reason is
///   LATER_UPDATE or unset), DEVELOPING otherwise.
/// Contributor recognition (FEATURE_STORY_REWARDS, wire name "story_rewards", off by default): a note earns context points
/// only while it is PUBLISHED (10, or 15 with a source link), never for being submitted, and loses them when reports freeze
/// it or an operator rejects it. Tiers need both a number of published notes and an accuracy. GetContributorStats,
/// ListMyStoryNodes and RecordStoryRead answer FEATURE_DISABLED (feature=story_rewards) while it is off for the caller.
/// Scam, fake promo and phishing protection: operators mark a story SCAM_WARNING with the links it is about (stored as
/// normalized keys: host and parent domains, and host + path, without scheme, www., query or fragment, so ?utm_ tracking
/// variants match). A post created with a matching link in its text is linked to that story at creation (no later scan),
/// shows the red pill at once and is left out of Explore's Viral and Recommended sources.
extension type StoryServiceClient (connect.Transport _transport) {
  /// The story, its PUBLISHED nodes (by phase, then helpful_count descending) and its PENDING nodes (the Pending Review
  /// tab, newest first), each with the caller's own vote. NOT_FOUND for a story that does not exist, or when post_id is
  /// not visible to the caller or does not belong to the story. At most 100 nodes of each status are returned.
  Future<dzerothstoriesv1stories.GetStoryResponse> getStory(
    dzerothstoriesv1stories.GetStoryRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.StoryService.getStory,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Adds one PENDING node to the story of post_id. When the post has no story yet, the call links it: to a new story
  /// named title, or, for the post's own author only, to story_id (an existing story of the same incident; never a
  /// SCAM_WARNING story, which only operators link). The link and the node are written in one transaction.
  /// Errors: VALIDATION for a bad field (field = "summary" (15-280 code points), "source_url" (empty, or an absolute http
  /// or https URL, at most 2048 bytes), "title" (1-160 code points, required when a new story is created without a reason), "phase", "story_id",
  /// "post_id"); NOT_FOUND when the post is not visible to the caller or story_id does not exist; FAILED_PRECONDITION with
  /// metadata["reason"] = "account_too_new" (accounts younger than 7 days that are not verified),
  /// "story_mismatch" (the post already belongs to another story), "link_not_allowed" (story_id on a post the caller did
  /// not write, or a SCAM_WARNING story), "story_locked" (the post's story is a SCAM_WARNING: it takes no community
  /// context), "post_kind" (a REPOST row: add context to the
  /// original), "already_added" (the caller already has a node in this phase of this story; in AFTER, one that says how it ended
  /// and one that does not), "daily_limit" (the account's recent notes were mostly not helpful, so it may add 5 a day),
  /// "story_full" (100 nodes),
  /// "circular_source" (source_url is on the same root domain as a link in the post itself) or "source_too_new" (the
  /// source's root domain was registered less than 90 days ago, by its registry's RDAP record; a failed lookup allows it),
  /// "url_shortener" (source_url, or the page it redirects to, is a known link shortener) or "source_redirects" (more
  /// than 3 redirects, or a redirect that leaves the public web), "source_unreachable" (the site could not be reached
  /// within 3 seconds) or "scam_source" (the link, or the page it lands on, is flagged by a SCAM_WARNING story). The
  /// source is followed through its redirects (3 at most, 3 seconds) and the node stores the final page, which the
  /// circular-source, scam and domain-age rules judge.
  /// A replay of the same request with the same idempotency_key answers the node it created.
  Future<dzerothstoriesv1stories.AddStoryNodeResponse> addStoryNode(
    dzerothstoriesv1stories.AddStoryNodeRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.StoryService.addStoryNode,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Records the caller's vote on a node (an upsert: a new vote replaces the caller's previous one) and applies the
  /// promotion and dismissal rules. FAILED_PRECONDITION reason "own_node" for the caller's own node, "node_closed" for a
  /// REJECTED node; NOT_FOUND for an unknown node, or when post_id is not visible to the caller or does not belong to the
  /// node's story.
  /// Only earned votes move the counters: an account older than 30 days with a verified email or a Google or Apple sign-in,
  /// not muted, not following the node's author or the post's author, the first counted vote on the node from its
  /// device, and one of the first 3 counted votes on the node from its network (/24 IPv4, /48 IPv6). Every other vote is
  /// recorded and answered the same way (the caller's own vote is reflected in the counts the caller sees), so an
  /// excluded voter cannot tell. 15 or more accounts voting helpful within 2 minutes on a PENDING node hold it as
  /// FLAGGED_FOR_REVIEW instead of promoting it (an account switching its vote back and forth counts once).
  /// Dismissal needs no_context_needed_count >= 3 and at least two thirds of the helpful and no-context votes together,
  /// so a few accounts cannot dismiss context the community finds helpful.
  Future<dzerothstoriesv1stories.VoteStoryNodeResponse> voteStoryNode(
    dzerothstoriesv1stories.VoteStoryNodeRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.StoryService.voteStoryNode,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Reports a node as wrong or abusive. One report per account per node (a repeat is a no-op, as is a report on a
  /// REJECTED node). Applies the freeze rule: a node frozen by reports is not promoted again by votes. A report counts
  /// toward the freeze under the same earned-vote rule as a vote (so reports cannot mass-remove a debunk); every other
  /// report is recorded and answered the same way. FAILED_PRECONDITION reason "own_node" for the caller's own node;
  /// NOT_FOUND for an unknown node, or when post_id is not visible to the caller or does not belong to the node's story.
  /// Reported nodes are listed for operators (opsctl story queue).
  Future<dzerothstoriesv1stories.ReportStoryNodeResponse> reportStoryNode(
    dzerothstoriesv1stories.ReportStoryNodeRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.StoryService.reportStoryNode,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// An account's Full Story impact. The caller's own answer counts every note they wrote. Another account's counts only
  /// the notes it chose to put its name on, so a public number never hints at who wrote an anonymous note; it is empty
  /// for an account that has none, does not exist, or is blocked in either direction.
  Future<dzerothstoriesv1stories.GetContributorStatsResponse> getContributorStats(
    dzerothstoriesv1stories.GetContributorStatsRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.StoryService.getContributorStats,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// The caller's own notes, newest first, in every status (REJECTED ones included).
  Future<dzerothstoriesv1stories.ListMyStoryNodesResponse> listMyStoryNodes(
    dzerothstoriesv1stories.ListMyStoryNodesRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.StoryService.listMyStoryNodes,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Records that the caller was shown a story's published timeline ("people helped" of its notes' authors). Best effort:
  /// a repeat by the same account within a day usually counts once, the authors of its notes never count, and nothing about
  /// who read what is stored. NOT_FOUND as GetStory.
  Future<dzerothstoriesv1stories.RecordStoryReadResponse> recordStoryRead(
    dzerothstoriesv1stories.RecordStoryReadRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.StoryService.recordStoryRead,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }
}
