import 'dart:math' as math;

import 'package:flutter/services.dart';

/// Refuses an edit that would leave more than [maxRunes] code points.
///
/// The server counts code points (`utf8.RuneCountInString` after trim and NFC),
/// so an emoji made of several code points counts as several. Flutter's own
/// [LengthLimitingTextInputFormatter] counts what the user sees as one
/// character, which can let a name through that the server then refuses.
/// Counting the raw text is never looser than the server: trimming and NFC
/// composition only ever remove code points.
class MaxRunesTextFormatter extends TextInputFormatter {
  const MaxRunesTextFormatter(this.maxRunes);

  final int maxRunes;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final length = newValue.text.runes.length;
    final oldLength = oldValue.text.runes.length;
    // Text that is already over (set from code) can still be shortened.
    if (length <= maxRunes || length < oldLength) return newValue;
    // Already full: the keystroke does nothing.
    if (oldLength >= maxRunes) return oldValue;
    // A paste that runs over keeps what fits, as Flutter's own limiter does.
    final kept = String.fromCharCodes(newValue.text.runes.take(maxRunes));
    int clamp(int offset) => math.min(offset, kept.length);
    return TextEditingValue(
      text: kept,
      selection: newValue.selection.copyWith(
        baseOffset: clamp(newValue.selection.baseOffset),
        extentOffset: clamp(newValue.selection.extentOffset),
      ),
    );
  }
}
