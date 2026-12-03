import 'package:material_ui/material_ui.dart';

import 'editor_chrome.dart';

/// Common emoji, in the order of X's panel: smileys and emotions, people and
/// gestures, hearts, animals, food, activities and objects.
// dart format off
const List<String> kEditorEmoji = [
  // Smileys and emotions.
  '😀', '😃', '😄', '😁', '😆', '😅', '😂', '🤣', '😭', '😉', '😗', '😙',
  '😚', '😘', '🥰', '😍', '🤩', '🥳', '🙂', '🙃', '😊', '☺️', '😌', '😏',
  '🤤', '😋', '😛', '😝', '😜', '🤪', '🥴', '😔', '🥺', '😬', '😑', '😐',
  '😶', '🤐', '🤔', '🤫', '🤭', '🥱', '🤗', '😱', '🤨', '🧐', '😒', '🙄',
  '😤', '😠', '😡', '🤬', '😞', '😓', '😟', '😥', '😢', '☹️', '🙁', '😕',
  '😰', '😨', '😧', '😦', '😮', '😯', '😲', '😳', '🤯', '😖', '😣', '😩',
  '😫', '😵', '🥶', '🥵', '🤢', '🤮', '😴', '😪', '🤧', '🤒', '🤕', '😷',
  '🤠', '🤑', '😎', '🤓', '🥸', '😇', '🤡', '😈', '👻', '💀', '👽', '🤖',
  '💩', '😺', '😸', '😹', '😻', '😼', '😽', '🙀', '😿', '😾', '🙈', '🙉',
  '🙊',
  // People and gestures.
  '👍', '👎', '👏', '🙌', '👐', '🤲', '🤝', '🙏', '✌️', '🤞', '🤟', '🤘',
  '👌', '🤌', '👈', '👉', '👆', '👇', '☝️', '✋', '🤚', '👋', '💪', '✍️',
  '👀', '🧠', '🫶', '🤷', '🤦', '🙋', '🙆', '🙅',
  // Hearts and symbols.
  '❤️', '🧡', '💛', '💚', '💙', '💜', '🖤', '🤍', '🤎', '💔', '❣️', '💕',
  '💞', '💓', '💗', '💖', '💘', '💝', '💯', '🔥', '✨', '⭐', '🌟', '💫',
  '⚡', '💥', '💢', '💬', '💭', '✅', '❌', '❓', '❗', '⚠️', '🎉', '🎊',
  // Animals and nature.
  '🐶', '🐱', '🐭', '🐹', '🐰', '🦊', '🐻', '🐼', '🐨', '🐯', '🦁', '🐮',
  '🐷', '🐸', '🐵', '🐔', '🐧', '🐦', '🦄', '🐝', '🦋', '🐢', '🐍', '🐙',
  '🐬', '🐳', '🌸', '🌹', '🌻', '🌈', '☀️', '🌙', '⛅', '❄️', '🌊', '🍀',
  // Food and drink.
  '🍎', '🍊', '🍋', '🍌', '🍉', '🍇', '🍓', '🍒', '🥭', '🍍', '🥑', '🌶️',
  '🍕', '🍔', '🍟', '🌭', '🌮', '🍜', '🍣', '🍰', '🎂', '🍩', '🍪', '🍫',
  '🍿', '☕', '🍵', '🍺', '🍷', '🥂',
  // Activities, travel and objects.
  '⚽', '🏀', '🏏', '🎾', '🏆', '🥇', '🎮', '🎵', '🎶', '🎤', '🎧', '🎬',
  '📷', '📱', '💻', '💡', '📌', '📍', '🎁', '🎈', '💰', '💎', '🔔', '🚀',
  '✈️', '🚗', '🏠', '🌍', '⏰', '📅', '📣', '🏁',
];
// dart format on

/// X's emoji panel, shown in place of the keyboard: a scrolling grid on
/// black. A tap hands the emoji to [onPicked]. Each cell is announced by its
/// emoji.
class EmojiPanel extends StatelessWidget {
  const EmojiPanel({super.key, required this.onPicked});

  final ValueChanged<String> onPicked;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: EditorColors.background,
      child: GridView.builder(
        padding: const EdgeInsets.all(8),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 44,
        ),
        itemCount: kEditorEmoji.length,
        itemBuilder: (context, i) {
          final emoji = kEditorEmoji[i];
          return Semantics(
            button: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onPicked(emoji),
              child: Center(
                child: Text(
                  emoji,
                  textScaler: TextScaler.noScaling,
                  style: const TextStyle(fontSize: 26),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
