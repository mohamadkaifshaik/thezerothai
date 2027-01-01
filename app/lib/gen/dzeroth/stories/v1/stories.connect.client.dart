//
//  Generated code. Do not modify.
//  source: dzeroth/stories/v1/stories.proto
//

import "package:connectrpc/connect.dart" as connect;
import "stories.pb.dart" as dzerothstoriesv1stories;
import "stories.connect.spec.dart" as specs;

/// Full Story: shared, sourced notes attached to posts that need context. Each says what came before or after the post
/// (phase, which clients keep but no longer draw as a timeline) and why it was added (reason).
/// Many posts of the same incident (re-uploads, cropped clips) point at one story, so the context is written once.
/// Invisible by default. A post carries no story until someone adds context to it. Once it does,
/// dzeroth.posts.v1.Post.story carries the StorySummary. Under the post clients draw lead_note, the most helpful PUBLISHED
/// node, and before anything is published one line that invites people to rate the pending ones (pending_node_count > 0),
/// never their words; until then the title is sent empty. Feeds never read nodes: the story keeps a copy of its lead
/// note, and Post.story is read for a whole page in one batch. Nodes are read only by GetStory, when the reader opens the
/// Full Story sheet, and by ListNotesToRate.
/// Every RPC acts on a story through a post the caller can see (post_id): NOT_FOUND, the same bytes, when the post is
/// not visible to the caller (missing, deleted, withheld, a block in either direction, followers-only, a community the
/// caller may not read) or does not belong to the story.
/// Feature flag: FEATURE_FULL_STORY (wire name "full_story"), off by default in every environment. Every RPC answers
/// FEATURE_DISABLED (feature=full_story) while it is off for the caller, before any read; Post.story is stripped from every
/// surface while it is globally off (the kill switch). Clients show the pill, the sheet and the "Add Missing Context"
/// row only when GetMe.enabled_features lists "full_story".
/// Community review (the state machine, decided in one Firestore transaction per vote or report). Ratings alone settle
/// every node: no state waits for an operator, who may still step in.
/// - A node is a written note (AddStoryNode) or a post that answers the story's post (CreatePostRequest.full_story_reason);
///   the rules are the same. An account adds at most one answer to a story, beside its notes.
/// - A new node is PENDING. Any signed-in account may vote on another account's pending or published node: HELPFUL,
///   UNHELPFUL or NO_CONTEXT_NEEDED, one vote per account per node (a new vote replaces the old one).
/// - Promotion: a PENDING node with a source link, helpful_count >= 3 and helpful / (helpful + unhelpful) >= 0.75, its
///   counted helpful votes from at least 2 networks, becomes PUBLISHED, and the story's published_node_count goes up by
///   one. A node without a source link needs more: 5 votes, 0.8 and 3 networks. A node that reports would already
///   freeze waits until its helpful votes outweigh them, and a node of a SCAM_WARNING story is never published by votes.
/// - Withdrawal: a PUBLISHED node with unhelpful_count >= 3, and at least as many unhelpful votes as helpful ones, goes
///   back to PENDING. It can be published again by the promotion rule, or dismissed.
/// - Dismissal: a PENDING node with at least 3 votes against it (NO_CONTEXT_NEEDED or UNHELPFUL), and those at least two
///   thirds of all its votes, becomes REJECTED (trolls on harmless posts). So does one with at least 3 reports from 2
///   networks that has more reports than helpful votes. REJECTED is final and is never returned by GetStory.
/// - Reports: one report per account per node. A PUBLISHED node with report_count >= 3 is frozen back to PENDING, the
///   story's published_node_count goes down by one, and the story becomes DISPUTED. It stays DISPUTED until the node is
///   published again (its helpful votes outweigh its reports), dismissed, or has had no vote for 7 days, which rejects it.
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
  /// The story, its PUBLISHED nodes (by phase, then helpful_count descending) and its PENDING nodes (newest first), each
  /// with the caller's own vote. NOT_FOUND for a story that does not exist, or when post_id is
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
  /// Only earned votes move the counters: an account older than 7 days with a verified email or a Google or Apple sign-in,
  /// not muted, the first counted vote on the node from its device, and one of the first 3 counted votes on the node from
  /// its network (/24 IPv4, /48 IPv6). A vote must also cost its caster something: HELPFUL does not count from an account
  /// that follows the node's author, and a vote against does not count from the post's author or one of their followers
  /// (their HELPFUL does: they speak against their own side). Every other vote is recorded and answered the same way (the
  /// caller's own vote is reflected in the counts the caller sees), so an excluded voter cannot tell. 15 or more accounts
  /// voting helpful within 2 minutes on a PENDING node, or a whole quorum within 2 minutes, hold it as FLAGGED_FOR_REVIEW
  /// for an hour; then the same rules settle it.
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
  /// REJECTED node). Applies the freeze and dismissal rules. A report counts under the same earned-vote rule as a vote, and
  /// never from a follower of the post's author (so reports cannot mass-remove a debunk); every other report is recorded and answered the same way. FAILED_PRECONDITION reason "own_node" for the caller's own node;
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

  /// PENDING notes the caller can rate, newest first: on posts the caller may see, not the caller's own, and none the
  /// caller has already rated or reported. Empty for an account whose vote would not count yet (younger than 7 days or
  /// without a verified contact). A page can hold fewer notes than page_size while next_page_token is set. VALIDATION for
  /// a bad page_token.
  Future<dzerothstoriesv1stories.ListNotesToRateResponse> listNotesToRate(
    dzerothstoriesv1stories.ListNotesToRateRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.StoryService.listNotesToRate,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }
}
