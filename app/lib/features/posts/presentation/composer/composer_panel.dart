import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/inputs/emoji_panel.dart';
import '../../../../shared/widgets/speech/dictation_button.dart';
import 'composer_tool_button.dart';

/// What stands under a composer's tools in place of the keyboard.
enum ComposerPanel { none, emoji, photos }

/// The panel of a composer: opening one closes the keyboard, and going back
/// to the words closes the panel. Emoji go in where the caret was.
mixin ComposerPanelHost<T extends StatefulWidget> on State<T> {
  TextEditingController get words;
  FocusNode get wordsFocus;

  /// The words changed from here (the field's own `onChanged` does not fire).
  void wordsChanged(String text);

  ComposerPanel panel = ComposerPanel.none;

  /// Where emoji go while a panel is open: the field is unfocused then.
  TextSelection _caret = const TextSelection.collapsed(offset: -1);

  /// Call from [initState]; [open] is the panel the composer opens on.
  void initPanel([ComposerPanel open = ComposerPanel.none]) {
    panel = open;
    wordsFocus.addListener(_focusMoved);
  }

  void _focusMoved() {
    if (mounted && wordsFocus.hasFocus && panel != ComposerPanel.none) {
      setState(() => panel = ComposerPanel.none);
    }
  }

  /// Opens [which], or closes it and goes back to the words.
  void togglePanel(ComposerPanel which) {
    if (panel == which) {
      if (_caret.isValid) words.selection = _caret;
      wordsFocus.requestFocus();
      setState(() => panel = ComposerPanel.none);
      return;
    }
    if (wordsFocus.hasFocus) _caret = words.selection;
    wordsFocus.unfocus();
    setState(() => panel = which);
  }

  /// Back closes a panel first, as it would the keyboard.
  bool closePanel() {
    if (panel == ComposerPanel.none) return false;
    setState(() => panel = ComposerPanel.none);
    return true;
  }

  void _insert(String emoji) {
    words.value = insertEmoji(words.value, _caret, emoji);
    _caret = words.selection;
    wordsChanged(words.text);
  }

  Widget emojiTool({required bool enabled}) {
    final open = panel == ComposerPanel.emoji;
    return ComposerToolButton(
      icon: open ? DzIcons.keyboard : DzIcons.smile,
      tooltip: open ? 'Show keyboard' : 'Add emoji',
      selected: open,
      onPressed: enabled ? () => togglePanel(ComposerPanel.emoji) : null,
    );
  }

  /// Speaks into the words, where the caller can.
  Widget dictationTool({required bool enabled}) => DictationButton(
    controller: words,
    onChanged: wordsChanged,
    enabled: enabled,
    builder:
        ({required icon, required tooltip, required on, required onPressed}) =>
            ComposerToolButton(
              icon: icon,
              tooltip: tooltip,
              selected: on,
              onPressed: onPressed,
            ),
  );

  Widget emojiPanel() {
    final theme = Theme.of(context);
    // Taps on the panel are not taps outside the field.
    return TextFieldTapRegion(
      child: EmojiPanel(
        onSelected: _insert,
        colors: EmojiPanelColors(
          background: theme.colorScheme.surface,
          accent: context.appColors.accentText,
          icon: theme.colorScheme.onSurfaceVariant,
          skinTone: theme.colorScheme.surfaceContainerHigh,
          skinToneIndicator: theme.colorScheme.outline,
        ),
      ),
    );
  }
}
