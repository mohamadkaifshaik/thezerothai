import 'dart:math' as math;

import 'package:emoji_picker_flutter/emoji_picker_flutter.dart' as ep;
// The picker is built on the old package:flutter/material, whose widgets look
// up that library's localizations; nothing else here uses it.
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as fm show DefaultMaterialLocalizations;
import 'package:material_ui/material_ui.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../../domain/edit_layer.dart';
import '../../../domain/photo_edit.dart';
import 'editor_canvas.dart';
import 'editor_chrome.dart';
import 'editor_session.dart';
import 'layer_painter.dart';

/// X's Text screen: the photo with the text being typed over it, the colour,
/// style, emoji and size controls on the left and the font chips on the
/// right.
///
/// [editing] is the index in the session's layers of the [TextLayer] being
/// edited; without it Done adds a new layer, centred on the visible area.
/// Done with blank text removes the edited layer, or adds nothing. X has no
/// ✕ here: system back ([onCancel], called by the host's `PopScope`) drops the
/// changes.
/// Draws a picture and stacks `field` over it (see [TextMode.over]).
typedef TextCanvasBuilder = Widget Function(
  BuildContext context,
  Widget Function(BuildContext, EditorViewport) field,
);

class TextMode extends StatefulWidget {
  const TextMode({
    super.key,
    required EditorSession this.session,
    required ValueChanged<PhotoEdit> this.onDone,
    required this.onCancel,
    this.editing,
  }) : initial = null,
       onText = null,
       canvas = null;

  /// The same screen over another picture (the video editor's frame):
  /// [canvas] draws it and stacks the field given to it over it, placed by
  /// the [EditorViewport] it passes. Done calls [onText] with the text, or
  /// null when it is blank. [initial] is the text being edited; without it
  /// the text starts centred.
  const TextMode.over({
    super.key,
    required TextCanvasBuilder this.canvas,
    required ValueChanged<TextLayer?> this.onText,
    required this.onCancel,
    this.initial,
  }) : session = null,
       onDone = null,
       editing = null;

  final EditorSession? session;
  final ValueChanged<PhotoEdit>? onDone;
  final VoidCallback onCancel;
  final int? editing;
  final TextLayer? initial;
  final ValueChanged<TextLayer?>? onText;
  final TextCanvasBuilder? canvas;

  @override
  State<TextMode> createState() => TextModeState();
}

class TextModeState extends State<TextMode> {
  /// The edited layer: the instance in the session's layers, hidden on the
  /// canvas while the field shows it.
  late final TextLayer? _original = _initial();

  /// Everything but the text, which lives in [_controller].
  late TextLayer _style = _original ?? _newLayer();
  late final _controller = TextEditingController(text: _original?.text)
    ..addListener(_changed);
  final _focus = FocusNode();

  /// The colour rail is open in place of the controls.
  bool _palette = false;

  /// The emoji panel shows in place of the keyboard.
  bool _emoji = false;

  /// Where emoji go while the panel is open: the field is unfocused then,
  /// which clears its selection.
  TextSelection _emojiAt = const TextSelection.collapsed(offset: -1);

  static const _white = 0xffffffff;

  /// The room the caret takes beside the text in a [TextField] (its width
  /// and gap), so the field wraps where the painter does.
  static const double _caret = 3;

  /// The left rail's three buttons, and the least room left for the slider.
  static const double _button = 44;
  static const double _sliderMin = 72;

  /// The emoji panel's height.
  static const double _emojiHeight = 280;

  /// The layer as Done would add it.
  @visibleForTesting
  TextLayer get layer => _style.copyWith(text: _controller.text);

  TextLayer? _initial() {
    final session = widget.session;
    if (session == null) return widget.initial;
    final i = widget.editing;
    final layers = session.edit.layers;
    if (i == null || i < 0 || i >= layers.length) return null;
    final layer = layers[i];
    return layer is TextLayer ? layer : null;
  }

  /// X's defaults, centred on the visible (cropped) part of the photo.
  TextLayer _newLayer() {
    final session = widget.session;
    if (session == null) return const TextLayer('');
    final e = session.edit;
    return TextLayer('', x: (e.left + e.right) / 2, y: (e.top + e.bottom) / 2);
  }

  void _changed() => setState(() {});

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _done() {
    final session = widget.session;
    if (session == null) {
      widget.onText!(_controller.text.trim().isEmpty ? null : layer);
      return;
    }
    final edit = session.edit;
    final layers = [...edit.layers];
    final i = layers.indexWhere((l) => identical(l, _original));
    final blank = _controller.text.trim().isEmpty;
    if (i >= 0) {
      if (blank) {
        layers.removeAt(i);
      } else {
        layers[i] = layer;
      }
    } else if (!blank) {
      layers.add(layer);
    }
    widget.onDone!(edit.withLook(layers: layers));
  }

  void _restyle(TextLayer Function(TextLayer) change) =>
      setState(() => _style = change(_style));

  /// The panel replaces the keyboard: the field gives up focus (which
  /// closes the keyboard on every platform, web included) and the caret is
  /// remembered for the emoji. Closing it puts the caret back and refocuses.
  void _toggleEmoji() => _emoji ? _closeEmoji() : _openEmoji();

  void _openEmoji() {
    _emojiAt = _controller.selection;
    _focus.unfocus();
    setState(() => _emoji = true);
  }

  void _closeEmoji() {
    setState(() => _emoji = false);
    if (_emojiAt.isValid) _controller.selection = _emojiAt;
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final keyboard = _emoji ? 0.0 : MediaQuery.viewInsetsOf(context).bottom;
    return ColoredBox(
      color: EditorColors.background,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          EditorTopBar(title: 'Text', actionLabel: 'Done', onAction: _done),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                // In the phone sheet the keyboard has already lifted (and
                // shrunk) the editor, so the inset here is 0. A host that
                // leaves the keyboard over the canvas gets the field and the
                // rails kept in the room above it.
                final room = Size(
                  constraints.maxWidth,
                  math.max(0, constraints.maxHeight - keyboard),
                );
                final rail = math.max(0.0, room.height - 16);
                return Stack(
                  children: [
                    Positioned.fill(
                      child: switch (widget.session) {
                        final session? => EditorCanvas(
                          session: session,
                          hidden: _original,
                          overlay: (context, viewport) =>
                              _field(viewport, room),
                        ),
                        null => widget.canvas!(
                          context,
                          (context, viewport) => _field(viewport, room),
                        ),
                      },
                    ),
                    Positioned(
                      left: 8,
                      top: 8,
                      width: _button,
                      height: rail,
                      // Taps on the controls are not taps outside the field
                      // (which unfocus it on web and desktop).
                      child: TextFieldTapRegion(
                        child: _palette ? _colours() : _controls(rail),
                      ),
                    ),
                    Positioned(
                      right: 8,
                      top: 8,
                      width: _button,
                      height: rail,
                      child: TextFieldTapRegion(
                        child: SingleChildScrollView(child: _fonts()),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          if (_emoji)
            SizedBox(
              height: _emojiHeight,
              child: TextFieldTapRegion(child: _emojiPanel()),
            ),
        ],
      ),
    );
  }

  /// The live field over the photo, drawn as the painter draws the layer:
  /// the same style, pill and wrapping width. It sits at the layer's place,
  /// moved as little as needed to stay in [room].
  Widget _field(EditorViewport viewport, Size room) {
    final current = layer;
    final style = textStyleFor(current, viewport.shortSide);
    final fontSize = style.fontSize!;
    final painter = layoutTextLayer(current, viewport.photoRect.size);
    final Size text;
    try {
      text = Size(math.max(painter.width, fontSize) + _caret, painter.height);
    } finally {
      painter.dispose();
    }
    final pill = textPillSize(text, fontSize);
    final width = math.min(pill.width, room.width);
    final height = math.min(pill.height, room.height);
    final centre = viewport.toLocal((x: current.x, y: current.y));
    final background = resolveTextLook(current).background;
    return Stack(
      children: [
        Positioned(
          left: (centre.dx - width / 2).clamp(0.0, room.width - width),
          top: (centre.dy - height / 2).clamp(0.0, room.height - height),
          width: width,
          height: height,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(0.25 * fontSize),
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: 0.3 * fontSize,
                vertical: 0.15 * fontSize,
              ),
              // The painter does not scale text, nor inherit the theme's.
              child: MediaQuery.withNoTextScaling(
                child: TextField(
                  controller: _controller,
                  focusNode: _focus,
                  autofocus: true,
                  maxLines: null,
                  keyboardType: TextInputType.multiline,
                  textCapitalization: TextCapitalization.sentences,
                  textAlign: TextAlign.center,
                  style: style.copyWith(
                    inherit: false,
                    textBaseline: TextBaseline.alphabetic,
                  ),
                  cursorColor: EditorColors.accent,
                  decoration: null,
                  scrollPadding: EdgeInsets.zero,
                  onTap: () {
                    if (_emoji) setState(() => _emoji = false);
                  },
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _colours() {
    final i = kEditorPalette.indexWhere((c) => c.argb == _style.color);
    return PaletteRail(
      selected: i < 0 ? null : i,
      onSelected: (i) =>
          _restyle((s) => s.copyWith(color: kEditorPalette[i].argb)),
      onClose: () => setState(() => _palette = false),
    );
  }

  /// `Text colour`, `Text style`, `Emoji` and, with room, `Text size`.
  Widget _controls(double height) {
    final look = resolveTextLook(_style);
    final buttons = [
      _RailButton(
        label: 'Text colour',
        onTap: () => setState(() => _palette = true),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: EditorColors.onButton, width: 2),
          // X shows a colour wheel until a colour is picked.
          color: _style.color == _white ? null : Color(_style.color),
          gradient: _style.color == _white
              ? AppGradients.colourWheel(
                  colors: [
                    for (final c in kEditorPalette.skip(2)) Color(c.argb),
                    Color(kEditorPalette[2].argb),
                  ],
                )
              : null,
        ),
      ),
      _RailButton(
        label: 'Text style',
        onTap: () => _restyle((s) => s.copyWith(look: s.look.next)),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: look.background ?? EditorColors.button,
          border: Border.all(color: EditorColors.onButton, width: 1.5),
        ),
        child: Text(
          'AA',
          style: TextStyle(
            color: look.text,
            fontSize: 12,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      _RailButton(
        label: 'Emoji',
        onTap: _toggleEmoji,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: _emoji ? EditorColors.accent : EditorColors.button,
        ),
        child: const Icon(
          Icons.sentiment_satisfied_alt,
          size: 20,
          color: EditorColors.onButton,
        ),
      ),
    ];
    if (height < 3 * _button + _sliderMin) {
      return SingleChildScrollView(child: Column(children: buttons));
    }
    return Column(
      children: [
        ...buttons,
        const SizedBox(height: 8),
        Expanded(
          child: EditorSizeSlider(
            value: _style.size,
            min: 0.03,
            max: 0.3,
            label: 'Text size',
            tapered: true,
            onChanged: (v) => _restyle((s) => s.copyWith(size: v)),
          ),
        ),
      ],
    );
  }

  /// The four font chips, each `Aa` in its font; the selected one blue.
  Widget _fonts() {
    return Column(
      children: [
        for (final font in TextFont.values)
          _RailButton(
            label: font.label,
            selected: font == _style.font,
            onTap: () => _restyle((s) => s.copyWith(font: font)),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: font == _style.font
                  ? EditorColors.accent
                  : EditorColors.button,
            ),
            child: Text(
              'Aa',
              textScaler: TextScaler.noScaling,
              style: textStyleFor(
                TextLayer('Aa', font: font, look: TextLook.plain),
                1,
              ).copyWith(fontSize: 14, color: EditorColors.onButton),
            ),
          ),
      ],
    );
  }

  /// Puts [emoji] in place of the remembered selection (at the end when
  /// there was none) and moves the caret past it.
  void _insert(String emoji) {
    final text = _controller.text;
    final valid = _emojiAt.isValid && _emojiAt.end <= text.length;
    final start = valid ? _emojiAt.start : text.length;
    final end = valid ? _emojiAt.end : text.length;
    _emojiAt = TextSelection.collapsed(offset: start + emoji.length);
    _controller.value = TextEditingValue(
      text: text.replaceRange(start, end, emoji),
      selection: _emojiAt,
    );
  }

  /// X's emoji panel. The picker's widgets come from package:flutter/material
  /// and need its localizations, which the app's material_ui does not give.
  Widget _emojiPanel() {
    return Localizations.override(
      context: context,
      delegates: const [fm.DefaultMaterialLocalizations.delegate],
      child: ep.EmojiPicker(
        onEmojiSelected: (_, emoji) => _insert(emoji.emoji),
        config: _emojiConfig,
      ),
    );
  }

  /// The English emoji tables whatever the locale: search is off, so the
  /// names are never shown, and the package's default (every locale's
  /// tables) adds over 1 MB to the app.
  static List<ep.CategoryEmoji> _englishEmoji(Locale _) => ep.emojiSetEnglish;

  /// Dark, as X's panel. No recents: they would need storage (and a plugin
  /// in tests) for little gain.
  static const _emojiConfig = ep.Config(
    height: _emojiHeight,
    emojiSet: _englishEmoji,
    emojiViewConfig: ep.EmojiViewConfig(
      columns: 8,
      backgroundColor: EditorColors.background,
      buttonMode: ep.ButtonMode.NONE,
    ),
    categoryViewConfig: ep.CategoryViewConfig(
      initCategory: ep.Category.SMILEYS,
      recentTabBehavior: ep.RecentTabBehavior.NONE,
      backgroundColor: EditorColors.background,
      indicatorColor: EditorColors.accent,
      iconColor: EditorColors.disabledPill,
      iconColorSelected: EditorColors.accent,
      backspaceColor: EditorColors.accent,
    ),
    bottomActionBarConfig: ep.BottomActionBarConfig(enabled: false),
    skinToneConfig: ep.SkinToneConfig(
      dialogBackgroundColor: EditorColors.button,
      indicatorColor: EditorColors.disabledPill,
    ),
  );
}

/// A 44 dp touch target round a 34 dp circle, announced as [label].
class _RailButton extends StatelessWidget {
  const _RailButton({
    required this.label,
    required this.onTap,
    required this.decoration,
    this.selected = false,
    this.child,
  });

  final String label;
  final VoidCallback onTap;
  final BoxDecoration decoration;
  final bool selected;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: SizedBox.square(
            dimension: 44,
            child: Center(
              child: Container(
                width: 34,
                height: 34,
                decoration: decoration,
                alignment: Alignment.center,
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
