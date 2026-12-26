import 'dart:convert';

import '../../../core/network/app_exception.dart';

/// Structured article content. Limits and JSON format are project choices,
/// independent of X's server contract. Drafts may be incomplete while editing.
const articleSchemaVersion = 1;
const articleMaxTitleCodePoints = 100;
const articleMaxBodyCodePoints = 100000;
const articleMaxBlocks = 1000;

/// Server wire name of the flag that lets an author insert image blocks
/// (`GetMe.enabled_features`, FEATURE_ARTICLE_IMAGES). The reader and a save
/// of images already stored never depend on it.
const kFeatureArticleImages = 'article_images';

/// Backend limits of an image block (articles content.go): at most 20 image
/// blocks per body, alt text 1000 and caption 280 code points.
const articleMaxImages = 20;
const articleMaxImageAltCodePoints = 1000;
const articleMaxImageCaptionCodePoints = 280;

/// The publish caption's limit, in code points as the server counts them.
const articleMaxCaptionCodePoints = 280;

/// The server's cap on the serialized body: UTF-8 bytes of the JSON block
/// array sent as `body_json` (backend articles maxBodyBytes). It counts
/// formatting, links and JSON syntax, not only text, so it can bind well
/// before [articleMaxBodyCodePoints] (CJK is 3 bytes, emoji 4).
const articleMaxBodyBytes = 180000;

/// The server's cap on an author's unpublished drafts (backend articles
/// maxDraftsPerAuthor). Only creating a new draft is refused at the cap:
/// SaveArticle of a new id answers LIMIT_REACHED with `metadata["limit"]` =
/// [kArticleDraftsLimit]. Editing, publishing and deleting stay allowed, and
/// the server is the authority (no client-side count).
const articleMaxDrafts = 50;
const kArticleDraftsLimit = 'article_drafts';
const articleDraftLimitMessage =
    'You have $articleMaxDrafts drafts. Publish or delete one to start a new '
    'draft.';

/// The draft-limit copy for [error]: the server's `max` when it sent one,
/// else [articleMaxDrafts] (an older server).
String articleDraftLimitMessageFor(Object error) {
  final max = error is LimitReachedException ? error.max : null;
  if (max == null || max <= 0 || max == articleMaxDrafts) {
    return articleDraftLimitMessage;
  }
  return 'You have $max drafts. Publish or delete one to start a new draft.';
}

/// Whether [error] is the server refusing a new draft at [articleMaxDrafts].
bool isArticleDraftLimit(Object error) =>
    error is LimitReachedException && error.quota == kArticleDraftsLimit;

enum ArticleMark { bold, italic, underline, strikethrough, code }

enum ArticleBlockKind {
  paragraph,
  heading1,
  heading2,
  quote,
  bulletedListItem,
  numberedListItem,
  code,
  image,
  divider,

  /// A block kind this client does not know (a newer server). It is kept
  /// verbatim so a re-save never deletes it, and the reader skips it.
  unknown,
}

class ArticleTextRun {
  ArticleTextRun({
    required this.text,
    Iterable<ArticleMark> marks = const [],
    this.link,
  }) : marks = Set.unmodifiable(marks) {
    if (link != null && !articleLinkAllowed(link!)) {
      throw ArgumentError.value(link, 'link', 'Expected an HTTP(S) URL');
    }
  }

  final String text;
  final Set<ArticleMark> marks;
  final String? link;

  Map<String, Object?> toJson() => {
    'text': text,
    'marks': marks.map((mark) => mark.name).toList()..sort(),
    if (link != null) 'link': link,
  };

  factory ArticleTextRun.fromJson(Object? value) {
    final json = _map(value);
    final rawMarks = json['marks'];
    if (rawMarks is! List) throw const FormatException('Invalid marks');
    final link = _optionalString(json, 'link');
    if (link != null && !articleLinkAllowed(link)) {
      throw const FormatException('Invalid article link');
    }
    return ArticleTextRun(
      text: _string(json, 'text'),
      marks: rawMarks.map((value) => _enum(ArticleMark.values, value)),
      link: link,
    );
  }
}

bool articleLinkAllowed(String value) {
  final uri = Uri.tryParse(value);
  return uri != null &&
      (uri.scheme == 'http' || uri.scheme == 'https') &&
      uri.host.isNotEmpty &&
      uri.userInfo.isEmpty;
}

class ArticleBlock {
  ArticleBlock({
    required this.kind,
    Iterable<ArticleTextRun> runs = const [],
    this.mediaId,
    this.altText = '',
    this.caption = '',
  }) : runs = List.unmodifiable(runs),
       _raw = null {
    if (kind == ArticleBlockKind.unknown) {
      throw ArgumentError('Use ArticleBlock.opaque for an unknown kind');
    }
    if (kind == ArticleBlockKind.image) {
      if (mediaId == null || mediaId!.trim().isEmpty || this.runs.isNotEmpty) {
        throw ArgumentError('Images require a media id and no text runs');
      }
    } else if (mediaId != null || altText.isNotEmpty || caption.isNotEmpty) {
      throw ArgumentError('Media fields belong to image blocks');
    }
    if (kind == ArticleBlockKind.divider && this.runs.isNotEmpty) {
      throw ArgumentError('Dividers cannot have text runs');
    }
  }

  /// A block of a kind this client does not know: [toJson] returns [raw]
  /// unchanged, so saving never drops it.
  ArticleBlock.opaque(Map<dynamic, dynamic> raw)
    : kind = ArticleBlockKind.unknown,
      runs = const [],
      mediaId = null,
      altText = '',
      caption = '',
      _raw = Map.unmodifiable(raw);

  final ArticleBlockKind kind;
  final List<ArticleTextRun> runs;
  final String? mediaId;
  final String altText;

  /// An image block's optional one-line caption; empty on every other kind.
  final String caption;
  final Map<dynamic, dynamic>? _raw;
  String get plainText => runs.map((run) => run.text).join();

  Map<String, Object?> toJson() => _raw != null
      ? Map<String, Object?>.from(_raw)
      : {
          'kind': kind.name,
          'runs': runs.map((run) => run.toJson()).toList(),
          if (mediaId != null) 'mediaId': mediaId,
          if (kind == ArticleBlockKind.image && altText.isNotEmpty)
            'altText': altText,
          if (kind == ArticleBlockKind.image && caption.isNotEmpty)
            'caption': caption,
        };

  factory ArticleBlock.fromJson(Object? value) {
    final json = _map(value);
    // An unknown kind (a newer server) is kept opaque, not an error: the
    // article still opens and a save sends the block back untouched.
    final kind = json['kind'];
    if (kind is String &&
        !ArticleBlockKind.values.any(
          (known) => known != ArticleBlockKind.unknown && known.name == kind,
        )) {
      return ArticleBlock.opaque(json);
    }
    final runs = json['runs'];
    if (runs is! List) throw const FormatException('Invalid block runs');
    try {
      return ArticleBlock(
        kind: _enum(ArticleBlockKind.values, kind),
        runs: runs.map(ArticleTextRun.fromJson),
        mediaId: _optionalString(json, 'mediaId'),
        altText: _optionalString(json, 'altText') ?? '',
        caption: _optionalString(json, 'caption') ?? '',
      );
    } on ArgumentError {
      throw const FormatException('Invalid article block');
    }
  }
}

class ArticleDraft {
  ArticleDraft({
    required this.id,
    required this.authorId,
    this.revision = 0,
    this.title = '',
    this.coverMediaId,
    Iterable<ArticleBlock> blocks = const [],
  }) : blocks = List.unmodifiable(blocks) {
    if (id.trim().isEmpty || authorId.trim().isEmpty || revision < 0) {
      throw ArgumentError(
        'Draft identity and nonnegative revision are required',
      );
    }
  }

  final String id;
  final String authorId;
  final int revision;
  final String title;
  final String? coverMediaId;
  final List<ArticleBlock> blocks;

  String get plainText => blocks
      .map((block) => block.plainText)
      .where((text) => text.isNotEmpty)
      .join('\n');

  /// Its words for the reading time ([articleWordCount]).
  int get wordCount => articleWordCount(plainText);

  String excerpt({int maxCodePoints = 160}) {
    if (maxCodePoints < 0) throw RangeError.value(maxCodePoints);
    return String.fromCharCodes(
      plainText
          .replaceAll(RegExp(r'\s+', unicode: true), ' ')
          .trim()
          .runes
          .take(maxCodePoints),
    );
  }

  /// The exact `body_json` a save sends.
  String get bodyJson => jsonEncode(blocks.map((b) => b.toJson()).toList());

  /// UTF-8 size of [bodyJson], the quantity the server caps.
  int get bodyBytes => utf8.encode(bodyJson).length;

  /// Limits the server enforces on every save, publishing or not: 'bodySize'
  /// ([articleMaxBodyBytes]) and 'bodyLength' ([articleMaxBodyCodePoints]).
  /// A draft with save errors is kept locally and not sent.
  List<String> get saveErrors => List.unmodifiable([
    if (bodyBytes > articleMaxBodyBytes) 'bodySize',
    if (plainText.runes.length > articleMaxBodyCodePoints) 'bodyLength',
  ]);

  /// Returns stable field keys. This is client validation; the server must
  /// independently validate ownership, revisions, media and publish limits.
  List<String> get publishErrors {
    final errors = <String>[];
    if (title.trim().isEmpty ||
        title.runes.length > articleMaxTitleCodePoints ||
        title.contains('\n') ||
        title.contains('\r') ||
        _controls.hasMatch(title)) {
      errors.add('title');
    }
    if ((plainText.trim().isEmpty &&
            !blocks.any((b) => b.kind == ArticleBlockKind.image)) ||
        plainText.runes.length > articleMaxBodyCodePoints ||
        blocks.length > articleMaxBlocks ||
        _controls.hasMatch(plainText)) {
      errors.add('body');
    }
    if (bodyBytes > articleMaxBodyBytes) {
      errors.add('bodySize');
    }
    if (coverMediaId != null && coverMediaId!.trim().isEmpty) {
      errors.add('cover');
    }
    if (blocks.any(
      (block) =>
          block.altText.runes.length > articleMaxImageAltCodePoints ||
          _controls.hasMatch(block.altText),
    )) {
      errors.add('altText');
    }
    if (blocks.any(
      (block) =>
          block.caption.runes.length > articleMaxImageCaptionCodePoints ||
          _controls.hasMatch(block.caption),
    )) {
      errors.add('caption');
    }
    if (blocks.where((b) => b.kind == ArticleBlockKind.image).length >
        articleMaxImages) {
      errors.add('images');
    }
    return List.unmodifiable(errors);
  }

  ArticleDraft revise({
    required int expectedRevision,
    String? title,
    List<ArticleBlock>? blocks,
    String? coverMediaId,
    bool removeCover = false,
  }) {
    if (expectedRevision != revision) {
      throw StateError('Stale article revision');
    }
    if (removeCover && coverMediaId != null) {
      throw ArgumentError('Conflicting cover edit');
    }
    return ArticleDraft(
      id: id,
      authorId: authorId,
      revision: revision + 1,
      title: title ?? this.title,
      blocks: blocks ?? this.blocks,
      coverMediaId: removeCover ? null : coverMediaId ?? this.coverMediaId,
    );
  }

  Map<String, Object?> toJson() => {
    'schemaVersion': articleSchemaVersion,
    'id': id,
    'authorId': authorId,
    'revision': revision,
    'title': title,
    if (coverMediaId != null) 'coverMediaId': coverMediaId,
    'blocks': blocks.map((block) => block.toJson()).toList(),
  };

  factory ArticleDraft.fromJson(Object? value) {
    final json = _map(value);
    if (json['schemaVersion'] != articleSchemaVersion) {
      throw const FormatException('Unsupported article schema version');
    }
    final blocks = json['blocks'];
    final revision = json['revision'];
    if (blocks is! List ||
        blocks.length > articleMaxBlocks ||
        revision is! int ||
        revision < 0) {
      throw const FormatException('Invalid draft blocks or revision');
    }
    try {
      return ArticleDraft(
        id: _string(json, 'id'),
        authorId: _string(json, 'authorId'),
        revision: revision,
        title: _string(json, 'title'),
        coverMediaId: _optionalString(json, 'coverMediaId'),
        blocks: blocks.map(ArticleBlock.fromJson),
      );
    } on ArgumentError {
      throw const FormatException('Invalid article draft');
    }
  }
}

final _controls = RegExp(
  r'[\x00-\x08\x0B\x0C\x0E-\x1F\x7F\u202A-\u202E\u2066-\u2069]',
);

Map<dynamic, dynamic> _map(Object? value) {
  if (value is! Map) throw const FormatException('Expected article object');
  return value;
}

String _string(Map<dynamic, dynamic> json, String key) {
  final value = json[key];
  if (value is! String) throw FormatException('Invalid $key');
  return value;
}

String? _optionalString(Map<dynamic, dynamic> json, String key) {
  if (json[key] == null) return null;
  return _string(json, key);
}

T _enum<T extends Enum>(List<T> values, Object? name) {
  for (final value in values) {
    if (value.name == name) return value;
  }
  throw const FormatException('Unknown article enum value');
}

/// The words of [text] for its reading time, counted as the server counts
/// them: whitespace-separated words, except that scripts written without
/// spaces between words (Chinese, Japanese, Thai, Lao, Khmer, Myanmar) count
/// one word per two of their characters, rounded up. Any other letters or
/// digits in a field add one word; a field of neither is one word.
int articleWordCount(String text) {
  var words = 0;
  for (final field in _field.allMatches(text)) {
    final token = field[0]!;
    final dense = _unspaced.allMatches(token).length;
    final other =
        dense == 0 || _letterOrDigit.hasMatch(token.replaceAll(_unspaced, ''));
    words += (dense + 1) ~/ 2 + (other ? 1 : 0);
  }
  return words;
}

final _field = RegExp(r'\S+', unicode: true);
final _unspaced = RegExp(
  r'[\p{Script=Han}\p{Script=Hiragana}\p{Script=Katakana}\p{Script=Thai}'
  r'\p{Script=Lao}\p{Script=Khmer}\p{Script=Myanmar}]',
  unicode: true,
);
final _letterOrDigit = RegExp(r'[\p{L}\p{N}]', unicode: true);

/// The reading time of [words] words in whole minutes, as the server computes
/// a published article's `read_minutes` (230 words a minute, rounded up, at
/// least 1), so the reader and the feed card agree.
int articleReadMinutes(int words) =>
    words <= 0 ? 1 : (words + _wordsPerMinute - 1) ~/ _wordsPerMinute;

const _wordsPerMinute = 230;

/// The number each block shows in a numbered list, by position in [kinds]:
/// 1, 2, 3... along each run of consecutive numbered items, restarting after
/// any other block; 0 for a block that is not a numbered item.
List<int> articleListNumbers(Iterable<ArticleBlockKind> kinds) {
  final numbers = <int>[];
  var run = 0;
  for (final kind in kinds) {
    run = kind == ArticleBlockKind.numberedListItem ? run + 1 : 0;
    numbers.add(run);
  }
  return numbers;
}

/// How many parts of an article differ between [before] and [after]: its
/// title, and each block that was changed, added or removed. A block moved
/// elsewhere unchanged is not counted.
int articleChangeCount(ArticleDraft before, ArticleDraft after) {
  final kept = <String, int>{};
  for (final block in before.blocks) {
    kept.update(jsonEncode(block.toJson()), (n) => n + 1, ifAbsent: () => 1);
  }
  var added = 0;
  for (final block in after.blocks) {
    final key = jsonEncode(block.toJson());
    final left = kept[key] ?? 0;
    if (left == 0) {
      added++;
    } else {
      kept[key] = left - 1;
    }
  }
  final gone = kept.values.fold(0, (sum, n) => sum + n);
  return (before.title == after.title ? 0 : 1) + (added > gone ? added : gone);
}
