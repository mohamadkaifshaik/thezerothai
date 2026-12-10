//
//  Generated code. Do not modify.
//  source: dzeroth/stories/v1/stories.proto
//

import "package:connectrpc/connect.dart" as connect;
import "stories.pb.dart" as dzerothstoriesv1stories;
import "stories.connect.spec.dart" as specs;

/// Full Story: a shared, sourced three-act timeline (Before -> this post -> After) attached to posts that need context.
/// Many posts of the same incident (re-uploads, cropped clips) point at one story, so the context is written once.
/// Invisible by default. A post carries no story until someone adds context to it, and even then
/// dzeroth.posts.v1.Post.story is set only once the story has at least one PUBLISHED node (published_node_count > 0).
/// Feeds never read nodes: Post.story is the StorySummary, read for a whole page in one batch. Nodes are read only by
/// GetStory, when the reader opens the Full Story sheet.
/// Feature flag: FEATURE_FULL_STORY (wire name "full_story"), off by default in every environment. Every RPC answers
/// FEATURE_DISABLED (feature=full_story) while it is off for the caller, before any read; Post.story is stripped from every
/// surface while it is globally off (the kill switch). Clients show the pill, the sheet and the "Add Missing Context"
/// row only when GetMe.enabled_features lists "full_story".
/// Community review (the state machine, decided in one Firestore transaction per vote or report):
/// - A new node is PENDING. Any signed-in account may vote on another account's pending or published node: HELPFUL,
///   UNHELPFUL or NO_CONTEXT_NEEDED, one vote per account per node (a new vote replaces the old one).
/// - Promotion: a PENDING node with helpful_count >= 5 and helpful / (helpful + unhelpful) >= 0.75 becomes PUBLISHED,
///   and the story's published_node_count goes up by one.
/// - Dismissal: a PENDING node with no_context_needed_count >= 3 becomes REJECTED (trolls on harmless posts). REJECTED is
///   final and is never returned by GetStory.
/// - Reports: one report per account per node. A PUBLISHED node with report_count >= 3 is frozen back to PENDING, the
///   story's published_node_count goes down by one, and the story becomes DISPUTED.
/// - Story status after a promotion: VERIFIED once it has a published AFTER node (the outcome is known), DEVELOPING
///   otherwise.
/// Scam, fake promo and phishing protection: operators mark a story SCAM_WARNING with the links it is about (stored as
/// normalized keys: host and parent domains, and host + path, without scheme, www., query or fragment, so ?utm_ tracking
/// variants match). A post created with a matching link in its text is linked to that story at creation (no later scan),
/// shows the red pill at once and is left out of Explore's Viral and Recommended sources.
extension type StoryServiceClient (connect.Transport _transport) {
  /// The story, its PUBLISHED nodes (by phase, then helpful_count descending) and its PENDING nodes (the Pending Review
  /// tab, newest first), each with the caller's own vote. NOT_FOUND for a story that does not exist. At most 100 nodes of
  /// each status are returned.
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

  /// Adds one PENDING node to the story of post_id. When the post has no story yet, the call links it: to story_id when
  /// set (an existing story of the same incident), else to a new story named title. The link and the node are written in
  /// one transaction.
  /// Errors: VALIDATION for a bad field (field = "summary" (1-280 code points), "source_url" (an absolute http or https
  /// URL, at most 2048 bytes), "title" (1-160 code points, required when a new story is created), "phase", "story_id",
  /// "post_id"); NOT_FOUND when the post is not visible to the caller or story_id does not exist; FAILED_PRECONDITION with
  /// metadata["reason"] = "account_too_new" (accounts younger than 7 days that are not verified),
  /// "story_mismatch" (the post already belongs to another story), "post_kind" (a REPOST row: add context to the
  /// original), "already_added" (the caller already has a node in this phase of this story), "story_full" (100 nodes),
  /// "circular_source" (source_url is on the same root domain as a link in the post itself) or "source_too_new" (the
  /// source's root domain was registered less than 90 days ago, by its registry's RDAP record; a failed lookup allows it),
  /// "url_shortener" (source_url, or the page it redirects to, is a known link shortener) or "source_redirects" (more
  /// than 3 redirects, or a redirect that leaves the public web). The source is followed through its redirects (3 at
  /// most, 3 seconds) and the node stores the final page, which the circular-source and domain-age rules judge; when the
  /// check cannot reach the site, the typed link is kept.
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
  /// REJECTED node; NOT_FOUND for an unknown node.
  /// Only earned votes move the counters: an account older than 30 days with a verified email or a Google or Apple sign-in,
  /// not muted, not following the node's author or the post's author, and the first counted vote on the node from its
  /// device and its network. Every other vote is recorded and answered the same way (the caller's own vote is reflected
  /// in the counts the caller sees), so an excluded voter cannot tell. 15 or more helpful votes within 2 minutes on a
  /// PENDING node hold it as FLAGGED_FOR_REVIEW instead of promoting it.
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
  /// NOT_FOUND for an unknown node.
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
}
