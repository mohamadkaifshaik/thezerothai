import 'package:material_ui/material_ui.dart';

/// Sender name colours of a group feed on the light theme: each at least
/// 5.7:1 on the white incoming bubble (WCAG AA for the 13 sp name).
const kGroupSenderColorsLight = <Color>[
  Color(0xFF087066), // teal ink
  Color(0xFF0369A1), // sky
  Color(0xFF7C3AED), // violet
  Color(0xFF8A4B00), // amber
  Color(0xFFBE123C), // rose
  Color(0xFF2B6E3A), // green
  Color(0xFF1D4ED8), // blue
  Color(0xFFAA356B), // magenta
];

/// The same eight hues on the dark theme: each at least 7.6:1 on the navy
/// incoming bubble (`#1B2A44`).
const kGroupSenderColorsDark = <Color>[
  Color(0xFF19D3BE), // electric teal
  Color(0xFF7DD3FC), // sky
  Color(0xFFC4B5FD), // violet
  Color(0xFFF5B942), // amber
  Color(0xFFFDA4AF), // rose
  Color(0xFF86EFAC), // green
  Color(0xFF93C5FD), // blue
  Color(0xFFF9A8D4), // magenta
];

/// The slot of [userId] in the sender palette: FNV-1a of the id, so a member
/// keeps one colour in every group, on every device, whatever their name.
int groupSenderColorIndex(String userId) {
  var h = 0x811c9dc5;
  for (final c in userId.codeUnits) {
    h = ((h ^ c) * 0x01000193) & 0xffffffff;
  }
  return h % kGroupSenderColorsLight.length;
}

/// The name colour of [userId] in a group feed, for the current brightness.
Color groupSenderColor(BuildContext context, String userId) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  final i = groupSenderColorIndex(userId);
  return dark ? kGroupSenderColorsDark[i] : kGroupSenderColorsLight[i];
}
