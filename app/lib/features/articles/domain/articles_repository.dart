import '../../../gen/dzeroth/common/v1/common.pb.dart' show MediaRef;
import '../../../gen/dzeroth/posts/v1/posts.pbenum.dart' show ReplyPolicy;
import '../../../gen/dzeroth/stories/v1/stories.pb.dart' show StorySummary;
import '../../posts/domain/reply_audience.dart';
import 'article.dart';

class ArticleRecord {
  const ArticleRecord({
    required this.draft,
    required this.updatedAt,
    this.publishedAt,
    this.topic = '',
    this.postId = '',
    this.coverUrl = '',
    this.authorName = '',
    this.authorHandle = '',
    this.authorAvatar = '',
    this.authorVerified = false,
    this.authorSubscriptionVerified = false,
    this.publicationPending = false,
    this.publicationCaption = '',
    this.publicationReplyPolicy = ReplyPolicy.REPLY_POLICY_UNSPECIFIED,
    this.excerpt = '',
    this.images = const {},
    this.editedAt,
    this.scamStory,
    this.viewCount,
    this.replyCount = 0,
  });
  final ArticleDraft draft;
  final DateTime updatedAt;
  final DateTime? publishedAt;

  /// The first author-supplied hashtag on the publication post, if any.
  final String topic;
  final String postId;
  final String coverUrl;
  final String authorName;
  final String authorHandle;
  final String authorAvatar;

  /// The author's server-filled tick bits (`AuthorSnapshot.verified`, a
  /// brand, and `subscription_verified`, a Plus subscriber), for the
  /// reader's byline. Only a read (GetArticle) carries them.
  final bool authorVerified;
  final bool authorSubscriptionVerified;
  final bool publicationPending;
  final String publicationCaption;

  /// The reply policy stored with a pending (or refused) publication, exactly
  /// as the server holds it: a retry under the pending key must repeat it
  /// (the server compares the raw value, so UNSPECIFIED and EVERYONE differ).
  final ReplyPolicy publicationReplyPolicy;

  /// [publicationReplyPolicy] as a publish-dialog choice.
  ReplyAudience get publicationReplyAudience =>
      ReplyAudience.fromWire(publicationReplyPolicy);

  /// Server-computed plain-text excerpt. List rows carry only this (their
  /// draft has no blocks); open the article with get() to read the body.
  final String excerpt;

  /// The body's inline images by media id, as the server resolved them for
  /// this reader (GetArticle and PublishArticle). An image block with no
  /// entry (deleted, withheld, not usable) is shown as a placeholder. A save
  /// answer carries none, so the editor keeps the map it already had
  /// ([withImages]).
  final Map<String, MediaRef> images;

  /// When the published article was last changed with [ArticlesRepository.
  /// update]; null when it never was.
  final DateTime? editedAt;

  /// The article post's Full Story when it is a scam warning (an operator
  /// flagged a link in it): the reader asks before any of its links opens.
  /// Null for every other story, or none.
  final StorySummary? scamStory;

  /// Of a published article in the library: how often its post was seen (null
  /// where views are not counted) and answered.
  final int? viewCount;
  final int replyCount;
  bool get published => postId.isNotEmpty;

  /// This record once the server refused its pending publication
  /// definitively (which clears the pending key): the same article, no
  /// longer pending, its stored caption and policy kept.
  ArticleRecord withPublicationRefused() => ArticleRecord(
    draft: draft,
    updatedAt: updatedAt,
    publishedAt: publishedAt,
    topic: topic,
    postId: postId,
    coverUrl: coverUrl,
    authorName: authorName,
    authorHandle: authorHandle,
    authorAvatar: authorAvatar,
    authorVerified: authorVerified,
    authorSubscriptionVerified: authorSubscriptionVerified,
    publicationCaption: publicationCaption,
    publicationReplyPolicy: publicationReplyPolicy,
    excerpt: excerpt,
    images: images,
    editedAt: editedAt,
    scamStory: scamStory,
    viewCount: viewCount,
    replyCount: replyCount,
  );

  /// This record with [images] (a save's answer carries none).
  ArticleRecord withImages(Map<String, MediaRef> images) => ArticleRecord(
    draft: draft,
    updatedAt: updatedAt,
    publishedAt: publishedAt,
    topic: topic,
    postId: postId,
    coverUrl: coverUrl,
    authorName: authorName,
    authorHandle: authorHandle,
    authorAvatar: authorAvatar,
    authorVerified: authorVerified,
    authorSubscriptionVerified: authorSubscriptionVerified,
    publicationPending: publicationPending,
    publicationCaption: publicationCaption,
    publicationReplyPolicy: publicationReplyPolicy,
    excerpt: excerpt,
    images: images,
    editedAt: editedAt,
    scamStory: scamStory,
    viewCount: viewCount,
    replyCount: replyCount,
  );

  /// The list summary: the server excerpt, or one derived from loaded blocks.
  String get summary => excerpt.isNotEmpty ? excerpt : draft.excerpt();
}

class ArticlePage {
  const ArticlePage(
    this.articles, {
    this.nextPageToken = '',
    this.draftCount,
    this.publishedCount,
  });
  final List<ArticleRecord> articles;
  final String nextPageToken;

  /// How many the author has of each; on a first page only, null when not
  /// known.
  final int? draftCount;
  final int? publishedCount;
}

/// A save whose expected revision is no longer the server's (ABORTED): the
/// article changed elsewhere, or an earlier save committed but its reply was
/// lost. The caller reloads and decides; nothing was written.
class ArticleRevisionConflict implements Exception {
  const ArticleRevisionConflict();

  @override
  String toString() => 'ArticleRevisionConflict';
}

/// Every write is acknowledged by the service before the UI says it is saved.
abstract class ArticlesRepository {
  /// Whether the publish dialog may offer a narrower reply audience: the
  /// viewer's `enabled_features` lists `reply_audience` and no FEATURE_DISABLED
  /// answer for it arrived since the last `GetMe`. Otherwise only Everyone.
  bool get canChooseReplyAudience;
  Future<ArticleRecord> create();
  Future<ArticleRecord> get(String id);
  Future<ArticlePage> list({required bool published, String pageToken = ''});
  Future<ArticleRecord> save(
    ArticleDraft draft, {
    required int expectedRevision,
  });
  Future<void> delete(ArticleRecord article);

  /// Publishes [article]. [replyAudience] goes out as [ReplyAudience.wire]
  /// (Everyone is UNSPECIFIED, which the server takes with `reply_audience`
  /// on or off).
  ///
  /// While [article] is `publicationPending`, [replyAudience] is ignored: the
  /// stored [ArticleRecord.publicationReplyPolicy] is sent exactly, so a retry
  /// under the pending key is never refused as locked because the capability
  /// changed since the first attempt.
  Future<ArticleRecord> publish(
    ArticleRecord article, {
    required String idempotencyKey,
    String caption = '',
    ReplyAudience replyAudience = ReplyAudience.everyone,
  });

  /// Replaces the title and body of a published article (its cover, caption
  /// and reply audience stay) and refreshes its post's preview. Throws
  /// [ArticleRevisionConflict] when the article changed since
  /// [expectedRevision]. A retry of an update that already landed answers
  /// the stored article.
  Future<ArticleRecord> update(
    ArticleDraft draft, {
    required int expectedRevision,
  });
}
