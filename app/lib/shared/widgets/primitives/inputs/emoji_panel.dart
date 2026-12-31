import 'package:emoji_picker_flutter/emoji_picker_flutter.dart'
    deferred as ep
    hide CategoryExtension;
// The picker is built on the old package:flutter/material, whose widgets look
// up that library's localizations; nothing else here uses it.
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as fm show DefaultMaterialLocalizations;
import 'package:material_ui/material_ui.dart';

import '../../../../core/widgets/states/deferred_page.dart';

/// The colours of an [EmojiPanel]: its [background], the selected category
/// and backspace ([accent]), the other category icons ([icon]) and the skin
/// tone pop-up ([skinTone], [skinToneIndicator]).
class EmojiPanelColors {
  const EmojiPanelColors({
    required this.background,
    required this.accent,
    required this.icon,
    required this.skinTone,
    required this.skinToneIndicator,
  });

  final Color background;
  final Color accent;
  final Color icon;
  final Color skinTone;
  final Color skinToneIndicator;
}

/// The picker's own code and emoji tables.
@visibleForTesting
Future<void> loadEmojiPicker() => ep.loadLibrary();

final _picker = DeferredLibrary(loadEmojiPicker);

/// X's emoji panel (`emoji_picker_flutter`), shown in place of the keyboard:
/// eight columns, smileys first, no search, no recents. Loaded as a deferred
/// library so the emoji tables stay out of `main.dart.js` until a user opens
/// the panel; when that fails, the panel says so and offers to try again.
class EmojiPanel extends StatelessWidget {
  const EmojiPanel({
    super.key,
    required this.onSelected,
    required this.colors,
    this.height = defaultHeight,
    @visibleForTesting this.library,
  });

  /// The panel's height when the host does not choose one.
  static const double defaultHeight = 280;

  final ValueChanged<String> onSelected;
  final EmojiPanelColors colors;
  final double height;

  /// In place of the picker's, in tests.
  final DeferredLibrary? library;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: DeferredPage(
      library: library ?? _picker,
      builder: _emoji,
      // It opens beside the text being written.
      mayReload: false,
    ),
  );

  /// The picker's widgets come from package:flutter/material and need its
  /// localizations, which the app's material_ui does not give. No recents:
  /// they would need storage (and a plugin in tests) for little gain.
  Widget _emoji(BuildContext context) {
    return Localizations.override(
      context: context,
      delegates: const [fm.DefaultMaterialLocalizations.delegate],
      child: ep.EmojiPicker(
        onEmojiSelected: (_, emoji) => onSelected(emoji.emoji),
        config: ep.Config(
          height: height,
          // The English emoji tables whatever the locale: search is off, so the
          // names are never shown, and the package's default (every locale's
          // tables) adds over 1 MB to the app.
          emojiSet: (_) => ep.emojiSetEnglish,
          emojiViewConfig: ep.EmojiViewConfig(
            columns: 8,
            backgroundColor: colors.background,
            buttonMode: ep.ButtonMode.NONE,
          ),
          categoryViewConfig: ep.CategoryViewConfig(
            initCategory: ep.Category.SMILEYS,
            recentTabBehavior: ep.RecentTabBehavior.NONE,
            backgroundColor: colors.background,
            indicatorColor: colors.accent,
            iconColor: colors.icon,
            iconColorSelected: colors.accent,
            backspaceColor: colors.accent,
          ),
          bottomActionBarConfig: ep.BottomActionBarConfig(enabled: false),
          skinToneConfig: ep.SkinToneConfig(
            dialogBackgroundColor: colors.skinTone,
            indicatorColor: colors.skinToneIndicator,
          ),
        ),
      ),
    );
  }
}

/// [value] with [emoji] in place of [at] (at the end when [at] is not a
/// valid selection in it) and the caret just after the emoji.
TextEditingValue insertEmoji(
  TextEditingValue value,
  TextSelection at,
  String emoji,
) {
  final text = value.text;
  final valid = at.isValid && at.end <= text.length;
  final start = valid ? at.start : text.length;
  final end = valid ? at.end : text.length;
  return TextEditingValue(
    text: text.replaceRange(start, end, emoji),
    selection: TextSelection.collapsed(offset: start + emoji.length),
  );
}
