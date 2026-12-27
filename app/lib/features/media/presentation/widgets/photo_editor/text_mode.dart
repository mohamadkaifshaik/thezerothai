import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../../core/icons/dz_icons.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../../../shared/widgets/primitives/inputs/emoji_panel.dart';
import '../../../domain/edit_layer.dart';
import '../../../domain/photo_edit.dart';
import 'editor_canvas.dart';
import 'editor_chrome.dart';
import 'editor_controls.dart';
import 'editor_frame.dart';
import 'editor_session.dart';
import 'layer_painter.dart';

/// The Text tool: the photo with the text being typed over it, and its font,
/// colour, style, size and emoji, off the photo.
///
/// [editing] is the index in the session's layers of the [TextLayer] being
/// edited; without it Done adds a new layer, centred on the visible area.
/// Done with blank text removes the edited layer, or adds nothing. Cancel and
/// system back ([onCancel], called by the host's `PopScope`) drop the changes.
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

  /// The emoji panel shows in place of the keyboard.
  bool _emoji = false;

  /// Where emoji go while the panel is open: the field is unfocused then,
  /// which clears its selection.
  TextSelection _emojiAt = const TextSelection.collapsed(offset: -1);

  /// The room the caret takes beside the text in a [TextField] (its width
  /// and gap), so the field wraps where the painter does.
  static const double _caret = 3;

  /// The emoji panel's height.
  static const double _emojiHeight = EmojiPanel.defaultHeight;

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
  Widget build(BuildContext context) => EditorFrame(
    title: 'Text',
    onCancel: widget.onCancel,
    onDone: _done,
    stage: LayoutBuilder(
      builder: (context, constraints) => switch (widget.session) {
        final session? => EditorCanvas(
          session: session,
          hidden: _original,
          overlay: (context, viewport) => _field(viewport, constraints.biggest),
        ),
        null => widget.canvas!(
          context,
          (context, viewport) => _field(viewport, constraints.biggest),
        ),
      },
    ),
    // Taps on the controls are not taps outside the field (which unfocus it
    // on web and desktop).
    panel: (context, wide) => TextFieldTapRegion(child: _panel(wide)),
  );

  Widget _panel(bool wide) {
    final size = EditorSizeSlider(
      value: _style.size,
      min: 0.03,
      max: 0.3,
      label: 'Text size',
      tapered: true,
      onChanged: (v) => _restyle((s) => s.copyWith(size: v)),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // On a phone the emoji take the place of the keyboard, and of these.
        if (wide || !_emoji)
          EditorSection(wide: wide, label: 'Font', child: _fonts(wide)),
        if (wide || !_emoji)
          EditorSection(
            wide: wide,
            label: 'Colour',
            labelSpoken: false,
            inset: false,
            child: EditorSwatches(
              label: 'Text colour',
              wide: wide,
              selected: _style.color,
              onSelected: (argb) => _restyle((s) => s.copyWith(color: argb)),
            ),
          ),
        if (wide) ...[
          EditorSection(wide: wide, label: 'Style', child: _looks(wide)),
          EditorSection(
            wide: wide,
            label: 'Size',
            labelSpoken: false,
            child: size,
          ),
          EditorSection(
            wide: wide,
            child: EditorPill(
              label: _emoji ? 'Close emoji' : 'Add emoji',
              icon: DzIcons.smile,
              onPressed: _toggleEmoji,
            ),
          ),
        ] else
          EditorSection(
            wide: wide,
            child: Row(
              spacing: AppSpacing.sm,
              children: [
                _looks(wide),
                Expanded(child: size),
                EditorRoundButton(
                  icon: DzIcons.smile,
                  label: 'Emoji',
                  selected: _emoji,
                  onPressed: _toggleEmoji,
                ),
              ],
            ),
          ),
        if (_emoji) SizedBox(height: _emojiHeight, child: _emojiPanel()),
      ],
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

  /// The four fonts, each named in itself.
  Widget _fonts(bool wide) => LayoutBuilder(
    builder: (context, box) {
      const gap = AppSpacing.sm;
      final across = wide ? 2 : TextFont.values.length;
      final width = (box.maxWidth - gap * (across - 1)) / across;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final font in TextFont.values)
            SizedBox(
              width: width - 0.01,
              child: EditorChoice(
                label: font.label,
                selected: font == _style.font,
                onTap: () => _restyle((s) => s.copyWith(font: font)),
                height: wide ? 52 : 44,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.xs,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      font.label,
                      maxLines: 1,
                      style:
                          textStyleFor(
                            TextLayer('', font: font, look: TextLook.plain),
                            1,
                          ).copyWith(
                            fontSize: AppFontSize.label,
                            color: EditorColors.onButton,
                          ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );

  /// The three styles side by side, each in the chosen colour.
  Widget _looks(bool wide) {
    Widget choice(TextLook look) {
      final colours = resolveTextLook(_style.copyWith(look: look));
      return EditorChoice(
        label: switch (look) {
          TextLook.filled => 'Filled',
          TextLook.plain => 'Plain',
          TextLook.inverse => 'Inverse',
        },
        selected: look == _style.look,
        onTap: () => _restyle((s) => s.copyWith(look: look)),
        height: 44,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colours.background,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            child: Text(
              'Aa',
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                color: colours.text,
                fontSize: AppFontSize.body,
                fontWeight: AppTypeTokens.weightUi,
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      mainAxisSize: wide ? MainAxisSize.max : MainAxisSize.min,
      spacing: AppSpacing.sm,
      children: [
        for (final look in TextLook.values)
          if (wide)
            Expanded(child: choice(look))
          else
            SizedBox(width: 50, child: choice(look)),
      ],
    );
  }

  /// Puts [emoji] in place of the remembered selection (at the end when
  /// there was none) and moves the caret past it.
  void _insert(String emoji) {
    _controller.value = insertEmoji(_controller.value, _emojiAt, emoji);
    _emojiAt = _controller.selection;
  }

  /// The emoji panel, dark as the editor.
  Widget _emojiPanel() => EmojiPanel(
    onSelected: _insert,
    height: _emojiHeight,
    colors: const EmojiPanelColors(
      background: EditorColors.background,
      accent: EditorColors.accent,
      icon: EditorColors.disabledPill,
      skinTone: EditorColors.button,
      skinToneIndicator: EditorColors.disabledPill,
    ),
  );
}
