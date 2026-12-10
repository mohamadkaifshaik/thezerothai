import 'package:flutter/services.dart';

/// Lower-cases what is typed or pasted, keeping the selection where it was.
///
/// For fields whose value is stored lower case (a handle): the field then
/// shows exactly what will be saved, instead of "@Alice_r" with a green check
/// that is saved as "alice_r".
class LowerCaseTextFormatter extends TextInputFormatter {
  const LowerCaseTextFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final lower = newValue.text.toLowerCase();
    // Only ASCII is allowed in a handle; a case change that alters the length
    // (rare non-ASCII letters) keeps the typed text for the rule to reject.
    if (lower == newValue.text || lower.length != newValue.text.length) {
      return newValue;
    }
    return newValue.copyWith(text: lower);
  }
}
