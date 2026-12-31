import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/feature_flags/speech_feature_flags.dart';
import '../../../core/icons/dz_icon_data.dart';
import '../../../core/icons/dz_icons.dart';
import '../../../core/speech/dictation.dart';
import '../../../core/speech/speech_languages.dart';
import '../../../core/speech/speech_service.dart';
import '../../../core/theme/app_theme.dart';
import '../primitives/buttons/app_icon_button.dart';
import '../primitives/feedback/app_snack.dart';
import 'speech_access.dart';
import 'speech_copy.dart';
import 'speech_flow_view.dart' show SpeechAction, readOnMobileData;
import 'speech_language_sheet.dart';
import 'speech_setup_sheet.dart';

/// Draws the button in the style of the row it stands in.
typedef DictationButtonBuilder = Widget Function({
  required DzIconData icon,
  required String tooltip,
  required bool on,
  required VoidCallback? onPressed,
});

/// Speaks into the field of [controller]: a tap listens, another one stops.
/// Nothing at all while the flag `local_dictation` is off or where the engine
/// cannot keep up with a person.
class DictationButton extends StatelessWidget {
  const DictationButton({
    super.key,
    required this.controller,
    this.onChanged,
    this.onStart,
    this.onEnd,
    this.stopAtPause = false,
    this.enabled = true,
    this.icon = DzIcons.mic,
    this.builder,
    this.after,
  });

  final TextEditingController controller;

  /// As the field's own.
  final ValueChanged<String>? onChanged;

  /// Before the microphone is on: what makes sound here must stop.
  final VoidCallback? onStart;

  /// Something was said, and it is over.
  final ValueChanged<String>? onEnd;

  /// One phrase: a short pause ends it.
  final bool stopAtPause;
  final bool enabled;
  final DzIconData icon;
  final DictationButtonBuilder? builder;

  /// What stands after it in the same place. Without dictation it stands there
  /// alone.
  final Widget? after;

  static const buttonKey = ValueKey('dictate');

  @override
  Widget build(BuildContext context) {
    final speech = watchSpeech(context, kFeatureLocalDictation);
    final alone = after ?? const SizedBox.shrink();
    if (speech == null || !speech.engine.canFollow) return alone;
    return ValueListenableBuilder(
      valueListenable: speech.available,
      builder: (context, available, _) {
        if (available != true) return alone;
        // Another field is another dictation.
        final button = _Button(this, speech, key: ObjectKey(controller));
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(child: button),
            if (after case final after?) Flexible(child: after),
          ],
        );
      },
    );
  }
}

class _Button extends StatefulWidget {
  const _Button(this.of, this.speech, {super.key});

  final DictationButton of;
  final SpeechService speech;

  @override
  State<_Button> createState() => _ButtonState();
}

class _ButtonState extends State<_Button> {
  late final Dictation _dictation = Dictation(
    widget.speech,
    field: widget.of.controller,
    onChanged: (text) => widget.of.onChanged?.call(text),
    onEnd: (text) => widget.of.onEnd?.call(text),
    stopAtPause: widget.of.stopAtPause,
  )..addListener(_moved);

  final _bubble = OverlayPortalController();

  /// A sheet is open, or the microphone starts.
  bool _busy = false;

  @override
  void dispose() {
    _dictation.dispose();
    super.dispose();
  }

  void _moved() {
    setState(() {});
    _dictation.listening == null ? _bubble.hide() : _bubble.show();
    final problem = _dictation.problem;
    if (problem != null) showAppSnack(context, SpeechCopy.dictation(problem));
  }

  Future<void> _tap() async {
    if (_dictation.listening != null) return _dictation.stop();
    if (_busy) return;
    _busy = true;
    try {
      await _listen((await widget.speech.spoken.read()).first);
    } finally {
      _busy = false;
    }
  }

  /// Listens for [wanted], after its download where it is not here yet.
  Future<void> _listen(SpeechLanguage wanted) async {
    SpeechLanguage? language = wanted;
    if ((await widget.speech.missing(wanted)).isNotEmpty) {
      if (!mounted) return;
      language = await showSpeechSetupSheet(
        context,
        widget.speech,
        language: wanted,
        install: true,
        onMobileData: readOnMobileData(context),
      );
    }
    if (language == null || !mounted) return;
    widget.of.onStart?.call();
    await _dictation.start(language);
  }

  /// The language chosen here is the first from now on.
  Future<void> _change() async {
    if (!mounted) return;
    await _dictation.stop();
    final spoken = await widget.speech.spoken.read();
    if (!mounted) return;
    final language = await showSpeechLanguageSheet(
      context,
      first: spoken,
      selected: spoken.first,
    );
    if (language == null) return;
    await widget.speech.spoken.write({language, ...spoken}.toList());
    if (mounted) await _listen(language);
  }

  @override
  Widget build(BuildContext context) {
    final on = _dictation.listening != null;
    final icon = on ? DzIcons.pause : widget.of.icon;
    final tooltip = on ? SpeechCopy.stopDictating : SpeechCopy.dictate;
    final onPressed = widget.of.enabled || on ? () => unawaited(_tap()) : null;
    return OverlayPortal.overlayChildLayoutBuilder(
      controller: _bubble,
      overlayChildBuilder: (context, button) => CustomSingleChildLayout(
        delegate: _Beside(
          MatrixUtils.transformRect(
            button.childPaintTransform,
            Offset.zero & button.childSize,
          ),
        ),
        child: _ListeningBubble(
          language: _dictation.listening,
          onChange: () => unawaited(_change()),
        ),
      ),
      child: MergeSemantics(
        child: Semantics(
          toggled: on,
          child: KeyedSubtree(
            key: DictationButton.buttonKey,
            child:
                widget.of.builder?.call(
                  icon: icon,
                  tooltip: tooltip,
                  on: on,
                  onPressed: onPressed,
                ) ??
                AppIconButton(
                  icon: icon,
                  tooltip: tooltip,
                  color: on ? Theme.of(context).colorScheme.surface : null,
                  background: on ? context.appColors.accentText : null,
                  onPressed: onPressed,
                ),
          ),
        ),
      ),
    );
  }
}

/// Over the button, or under it where there is no room, and never over it.
class _Beside extends SingleChildLayoutDelegate {
  const _Beside(this.button);

  final Rect button;

  static const _margin = AppSpacing.sm;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen().deflate(const EdgeInsets.all(_margin));

  @override
  Offset getPositionForChild(Size size, Size childSize) => positionDependentBox(
    size: size,
    childSize: childSize,
    target: button.center,
    verticalOffset: button.height / 2 + AppSpacing.sm,
    preferBelow: false,
    margin: _margin,
  );

  @override
  bool shouldRelayout(_Beside old) => button != old.button;
}

/// Which language it listens for, while it does, and the way to another one.
/// Not a snack bar: that would cover the button that sends what is said.
class _ListeningBubble extends StatelessWidget {
  const _ListeningBubble({required this.language, required this.onChange});

  final SpeechLanguage? language;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    final language = this.language;
    if (language == null) return const SizedBox.shrink();
    final colors = context.appColors;
    return Material(
      color: colors.strongPillFill,
      elevation: 4,
      borderRadius: BorderRadius.circular(AppRadius.field),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
        child: Wrap(
          spacing: AppSpacing.md,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Semantics(
              liveRegion: true,
              child: Text(
                SpeechCopy.listening(language),
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: colors.strongPillLabel),
              ),
            ),
            SpeechAction(
              label: SpeechCopy.change,
              color: colors.strongPillLabel,
              onTap: onChange,
            ),
          ],
        ),
      ),
    );
  }
}
