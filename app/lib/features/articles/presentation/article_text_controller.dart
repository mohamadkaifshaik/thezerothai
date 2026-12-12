import 'package:material_ui/material_ui.dart';

import '../domain/article.dart';

/// Text editing retains marks on unchanged ranges rather than flattening the
/// article when a character is inserted or removed.
class ArticleTextController extends TextEditingController {
  ArticleTextController(List<ArticleTextRun> runs)
    : _runs = List.of(runs),
      super(text: runs.map((r) => r.text).join()) {
    addListener(_edited);
  }
  List<ArticleTextRun> _runs;
  List<ArticleTextRun> get runs => List.unmodifiable(_runs);
  String get _runText => _runs.map((r) => r.text).join();
  void _edited() {
    final before = _runText;
    if (before == text) return;
    var start = 0;
    while (start < before.length &&
        start < text.length &&
        before[start] == text[start]) {
      start++;
    }
    var oldEnd = before.length;
    var newEnd = text.length;
    while (oldEnd > start &&
        newEnd > start &&
        before[oldEnd - 1] == text[newEnd - 1]) {
      oldEnd--;
      newEnd--;
    }
    final inherited = _at(start > 0 ? start - 1 : start);
    _runs = [
      ..._slice(0, start),
      if (newEnd > start)
        ArticleTextRun(
          text: text.substring(start, newEnd),
          marks: inherited?.marks ?? const [],
          link: inherited?.link,
        ),
      ..._slice(oldEnd, before.length),
    ];
  }

  ArticleTextRun? _at(int offset) {
    var cursor = 0;
    for (final run in _runs) {
      cursor += run.text.length;
      if (offset < cursor) return run;
    }
    return null;
  }

  List<ArticleTextRun> _slice(int start, int end) {
    final result = <ArticleTextRun>[];
    var cursor = 0;
    for (final run in _runs) {
      final a = (start - cursor).clamp(0, run.text.length);
      final b = (end - cursor).clamp(0, run.text.length);
      if (a < b) {
        result.add(
          ArticleTextRun(
            text: run.text.substring(a, b),
            marks: run.marks,
            link: run.link,
          ),
        );
      }
      cursor += run.text.length;
    }
    return result;
  }

  /// The link on the selected text when every selected character carries
  /// the same one, else null.
  String? get selectedLink {
    if (!selection.isValid || selection.isCollapsed) return null;
    final links = _slice(selection.start, selection.end).map((r) => r.link);
    final first = links.firstOrNull;
    return links.every((link) => link == first) ? first : null;
  }

  /// The marks the selection carries: those on every selected character,
  /// or with a caret those of the character before it (what typing there
  /// continues). Empty with no valid selection.
  Set<ArticleMark> get selectionMarks {
    if (!selection.isValid) return const {};
    if (selection.isCollapsed) {
      final offset = selection.start;
      final run = _at(offset > 0 ? offset - 1 : 0);
      return run == null ? const {} : Set.of(run.marks);
    }
    final runs = _slice(selection.start, selection.end);
    if (runs.isEmpty) return const {};
    return runs
        .map((run) => Set.of(run.marks))
        .reduce((a, b) => a.intersection(b));
  }

  /// The runs before and after the character at [offset] (a newline being
  /// split on), which belongs to neither.
  (List<ArticleTextRun>, List<ArticleTextRun>) splitAround(int offset) =>
      (_slice(0, offset), _slice(offset + 1, text.length));

  /// Replaces the text with [runs], the caret at [caret] (default: the end).
  void replaceRuns(List<ArticleTextRun> runs, {int? caret}) {
    _runs = List.of(runs);
    final text = _runText;
    value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(
        offset: (caret ?? text.length).clamp(0, text.length),
      ),
    );
  }

  /// Applies [mark] (toggled) or [link] to the selection, or removes every
  /// link from it with [removeLink]. False when nothing is selected.
  bool format({ArticleMark? mark, String? link, bool removeLink = false}) {
    if (!selection.isValid || selection.isCollapsed) return false;
    final start = selection.start;
    final end = selection.end;
    final middle = _slice(start, end);
    final remove =
        mark != null && middle.every((run) => run.marks.contains(mark));
    _runs = [
      ..._slice(0, start),
      ...middle.map(
        (run) => ArticleTextRun(
          text: run.text,
          marks: mark == null
              ? run.marks
              : (Set<ArticleMark>.of(run.marks)
                  ..remove(mark)
                  ..addAll(remove ? [] : [mark])),
          link: removeLink ? null : link ?? run.link,
        ),
      ),
      ..._slice(end, text.length),
    ];
    notifyListeners();
    return true;
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) => TextSpan(
    style: style,
    children: _runs
        .map((run) => TextSpan(text: run.text, style: articleRunStyle(run)))
        .toList(),
  );
}

TextStyle articleRunStyle(ArticleTextRun run) => TextStyle(
  fontWeight: run.marks.contains(ArticleMark.bold) ? FontWeight.bold : null,
  fontStyle: run.marks.contains(ArticleMark.italic) ? FontStyle.italic : null,
  fontFamily: run.marks.contains(ArticleMark.code) ? 'monospace' : null,
  decoration: TextDecoration.combine([
    if (run.marks.contains(ArticleMark.strikethrough))
      TextDecoration.lineThrough,
    if (run.marks.contains(ArticleMark.underline) || run.link != null)
      TextDecoration.underline,
  ]),
);
