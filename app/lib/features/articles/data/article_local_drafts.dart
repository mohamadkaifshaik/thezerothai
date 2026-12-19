import 'dart:convert';

import '../../../core/storage/app_database.dart';
import '../domain/article.dart';

/// An editor's content kept on this device until the server acknowledged it.
///
/// [draft] carries the server revision the edits were made on
/// ([ArticleDraft.revision]), so a later open can tell "unsaved edits of the
/// current version" (restore them) from "edits made before the article
/// changed elsewhere" (ask the author).
class LocalArticleDraft {
  const LocalArticleDraft({required this.draft, required this.savedAt});

  final ArticleDraft draft;
  final DateTime savedAt;
}

/// Contains no draft content. Discard is tied to the exact failed read.
class UnreadableArticleDraft implements Exception {
  const UnreadableArticleDraft([this.discard]);
  final Future<void> Function()? discard;
}

/// The device copy of article drafts that are not yet saved on the server.
///
/// Written while the author types and cleared once a save is acknowledged, so
/// an app kill, a crash, a closed tab or a long time offline never loses what
/// was typed. 0 RPCs.
abstract interface class ArticleLocalDrafts {
  Future<LocalArticleDraft?> read(String articleId);
  Future<void> write(ArticleDraft draft);
  Future<void> clear(String articleId);
}

/// Keeps each draft as JSON in `AppSettingEntries` under a key that starts
/// with [kAccountSettingPrefix]: sign-out (`AppDatabase.clearAll`) deletes
/// it, so the next user on a shared device never sees it, and every write is
/// guarded by the session epoch, so a keystroke just before sign-out cannot
/// land after the wipe. A row of another author is never restored (the
/// screen compares the author id).
class DatabaseArticleLocalDrafts implements ArticleLocalDrafts {
  DatabaseArticleLocalDrafts(this._database, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final AppDatabase _database;
  final DateTime Function() _now;

  /// The `AppSettingEntries` key of [articleId].
  static String key(String articleId) =>
      '${kAccountSettingPrefix}article_draft:$articleId';

  @override
  Future<LocalArticleDraft?> read(String articleId) async {
    final epoch = _database.sessionEpoch.value;
    final raw = await _database.readSetting(key(articleId));
    if (raw == null) return null;
    try {
      final json = jsonDecode(raw) as Map;
      final savedAt = DateTime.parse(json['savedAt'] as String);
      final draft = ArticleDraft.fromJson(json['draft']);
      if (draft.id != articleId || !_database.sessionEpoch.allows(epoch)) {
        throw const UnreadableArticleDraft();
      }
      return LocalArticleDraft(draft: draft, savedAt: savedAt);
    } on UnreadableArticleDraft {
      rethrow;
    } catch (_) {
      throw UnreadableArticleDraft(
        () => _database.transaction(() async {
          if (_database.sessionEpoch.allows(epoch) &&
              await _database.readSetting(key(articleId)) == raw &&
              _database.sessionEpoch.allows(epoch)) {
            await _database.deleteSetting(key(articleId));
          }
        }),
      );
    }
  }

  @override
  Future<void> write(ArticleDraft draft) {
    final epoch = _database.sessionEpoch.value;
    return _database.transaction(() async {
      final previous = await read(draft.id);
      if (previous != null && previous.draft.authorId != draft.authorId) {
        throw const UnreadableArticleDraft();
      }
      await _database.writeAccountSetting(
        key(draft.id),
        jsonEncode({
          'savedAt': _now().toUtc().toIso8601String(),
          'draft': draft.toJson(),
        }),
        epoch: epoch,
      );
    });
  }

  @override
  Future<void> clear(String articleId) {
    final epoch = _database.sessionEpoch.value;
    return _database.transaction(() async {
      final previous = await read(articleId);
      if (previous != null && _database.sessionEpoch.allows(epoch)) {
        await _database.deleteSetting(key(articleId));
      }
    });
  }
}

/// An in-memory [ArticleLocalDrafts] (tests).
class InMemoryArticleLocalDrafts implements ArticleLocalDrafts {
  final rows = <String, LocalArticleDraft>{};

  @override
  Future<LocalArticleDraft?> read(String articleId) async => rows[articleId];

  @override
  Future<void> write(ArticleDraft draft) async => rows[draft.id] =
      LocalArticleDraft(draft: draft, savedAt: DateTime.now().toUtc());

  @override
  Future<void> clear(String articleId) async => rows.remove(articleId);
}
