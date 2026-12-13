//
//  Generated code. Do not modify.
//  source: dzeroth/articles/v1/articles.proto
//

import "package:connectrpc/connect.dart" as connect;
import "articles.pb.dart" as dzerotharticlesv1articles;
import "articles.connect.spec.dart" as specs;

/// Article bodies are read separately from bounded timeline previews.
extension type ArticleServiceClient (connect.Transport _transport) {
  Future<dzerotharticlesv1articles.GetArticleResponse> getArticle(
    dzerotharticlesv1articles.GetArticleRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.ArticleService.getArticle,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  Future<dzerotharticlesv1articles.ListArticlesResponse> listArticles(
    dzerotharticlesv1articles.ListArticlesRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.ArticleService.listArticles,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Creating a new draft id is refused at 50 unpublished drafts per author (a soft cap): FAILED_PRECONDITION +
  /// LIMIT_REACHED, metadata["limit"] = "article_drafts" and metadata["max"] = the cap as a decimal string. Editing an
  /// existing draft is never refused by the cap.
  Future<dzerotharticlesv1articles.SaveArticleResponse> saveArticle(
    dzerotharticlesv1articles.SaveArticleRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.ArticleService.saveArticle,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  Future<dzerotharticlesv1articles.DeleteArticleResponse> deleteArticle(
    dzerotharticlesv1articles.DeleteArticleRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.ArticleService.deleteArticle,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  Future<dzerotharticlesv1articles.PublishArticleResponse> publishArticle(
    dzerotharticlesv1articles.PublishArticleRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.ArticleService.publishArticle,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Replaces the title and body of the caller's published article and refreshes its post's preview (title, excerpt,
  /// read time) in the same transaction. The content must pass the publish rules. The cover, caption, reply policy and
  /// the post's own text stay as published. A new inline image is attached to the post (the same rules as at publish:
  /// FAILED_PRECONDITION + MEDIA_NOT_READY when one is not usable). expected_revision must be the article's revision
  /// (ABORTED otherwise); a retry of an update that already landed (revision is expected_revision + 1 with the same
  /// title and body) answers the stored article. An unpublished article is FAILED_PRECONDITION: save and publish it.
  Future<dzerotharticlesv1articles.UpdateArticleResponse> updateArticle(
    dzerotharticlesv1articles.UpdateArticleRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.ArticleService.updateArticle,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }
}
