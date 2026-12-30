import 'package:material_ui/material_ui.dart';

/// The direction of [text] by its first strong character, as HTML's
/// `dir="auto"`: right to left for Hebrew, Arabic, Syriac, Thaana, N'Ko and
/// the other right-to-left scripts, left to right for any other letter, and
/// null when there is no letter (the block follows the page).
///
/// So an Arabic paragraph in an English article (or the reverse) reads and
/// aligns the way it is written, in the editor and the reader alike.
TextDirection? articleTextDirection(String text) {
  for (final rune in text.runes) {
    if (_rightToLeft(rune)) return TextDirection.rtl;
    if (_letter.hasMatch(String.fromCharCode(rune))) return TextDirection.ltr;
  }
  return null;
}

final _letter = RegExp(r'\p{L}', unicode: true);

bool _rightToLeft(int rune) =>
    (rune >= 0x0590 && rune <= 0x08FF) ||
    (rune >= 0xFB1D && rune <= 0xFDFF) ||
    (rune >= 0xFE70 && rune <= 0xFEFF) ||
    (rune >= 0x10800 && rune <= 0x10FFF) ||
    (rune >= 0x1E800 && rune <= 0x1EFFF);

/// [child] in [text]'s direction ([articleTextDirection]), or the page's.
class ArticleTextDirectionality extends StatelessWidget {
  const ArticleTextDirectionality({
    super.key,
    required this.text,
    required this.child,
  });

  final String text;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final direction = articleTextDirection(text);
    if (direction == null || direction == Directionality.of(context)) {
      return child;
    }
    return Directionality(textDirection: direction, child: child);
  }
}
