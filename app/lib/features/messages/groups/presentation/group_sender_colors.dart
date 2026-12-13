import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';

/// Sender name colours of a group feed on the light theme (AA on the white
/// incoming bubble); the tokens live in [AppPalette.groupSendersLight].
const kGroupSenderColorsLight = AppPalette.groupSendersLight;

/// The same eight hues on the dark theme (AA on the navy incoming bubble).
const kGroupSenderColorsDark = AppPalette.groupSendersDark;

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
