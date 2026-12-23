import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../domain/message_controls.dart' show kMessageTimerCopied;

const _channel = MethodChannel('dzeroth/clipboard');

/// Puts the text of messages the person chose on the clipboard, and says so.
/// Allowed in every chat, encrypted ones too (messages plan, decision D3): it
/// is their own action, and what they do with a message they can read.
///
/// [private] (an end-to-end encrypted chat): Android is told that it is
/// sensitive, so it does not show it in its clipboard preview (Android 13 on),
/// and does not offer it to other devices where the system honours that.
Future<void> copyMessageText(
  BuildContext context,
  String text, {
  required bool private,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  if (!private || !await _copySensitive(text)) {
    await Clipboard.setData(ClipboardData(text: text));
  }
  messenger.showAppSnack(kMessageTimerCopied);
}

/// False where there is no such clipboard (not Android).
Future<bool> _copySensitive(String text) async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return false;
  try {
    await _channel.invokeMethod<void>('copySensitive', text);
    return true;
  } on MissingPluginException {
    return false;
  } on PlatformException {
    return false;
  }
}
