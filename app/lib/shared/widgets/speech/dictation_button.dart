import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/feature_flags/speech_feature_flags.dart';
import '../../../core/icons/dz_icon_data.dart';
import '../../../core/icons/dz_icons.dart';
import '../../../core/speech/dictation.dart';
import '../../../core/speech/field_dictation.dart' show FieldDictation;
import '../../../core/speech/speech_languages.dart';
import '../../../core/speech/speech_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/translation/translated_dictation.dart';
import '../../../core/translation/translation_engine.dart';
import '../../../core/translation/translation_languages.dart';
import '../../../core/translation/translation_service.dart';
import '../primitives/buttons/app_icon_button.dart';
import '../primitives/feedback/app_snack.dart';
import 'dictation_pill.dart';
import 'speech_access.dart';
import 'speech_copy.dart';
import 'speech_flow_view.dart' show SpeechAction, readOnMobileData;
import 'speech_language_sheet.dart';
import 'speech_setup_sheet.dart';
import 'translation_copy.dart';
import 'translation_model_sheet.dart';
import 'translation_sheet.dart';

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
    this.translates = false,
    this.writing,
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

  /// What is said may be written in another language, where the person wants
  /// that. Only for a private message: the reader sees it without Google's
  /// badge.
  final bool translates;

  /// What the field is for, when it can change: the message that is edited in
  /// it. Another one ends the dictation.
  final Object? writing;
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
        // Another field, or another message in it, is another dictation.
        final button = _Button(
          this,
          speech,
          translates ? watchTranslation(context) : null,
          key: ValueKey((controller, writing)),
        );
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
  const _Button(this.of, this.speech, this.translation, {super.key});

  final DictationButton of;
  final SpeechService speech;

  /// Null where nothing can be translated.
  final TranslationService? translation;

  @override
  State<_Button> createState() => _ButtonState();
}

class _ButtonState extends State<_Button> {
  late final Dictation _typed = _watched(
    Dictation(
      widget.speech,
      field: widget.of.controller,
      onChanged: (text) => widget.of.onChanged?.call(text),
      onEnd: (text) => widget.of.onEnd?.call(text),
      stopAtPause: widget.of.stopAtPause,
    ),
  );

  /// Where the field may get another language; opened with its first use.
  TranslatedDictation? _translated;

  /// The one that hears, or has something left to write.
  FieldDictation get _dictation => switch (_translated) {
    final translated? when translated.open => translated,
    _ => _typed,
  };

  final _bubble = OverlayPortalController();

  /// The language that is spoken now, or was last.
  SpeechLanguage? _language;

  /// A sheet is open, or the microphone starts.
  bool _busy = false;
  DictationProblem? _said;

  @override
  void didUpdateWidget(_Button old) {
    super.didUpdateWidget(old);
    if (old.translation == widget.translation) return;
    _translated?.dispose();
    _translated = null;
  }

  @override
  void dispose() {
    _typed.dispose();
    _translated?.dispose();
    super.dispose();
  }

  T _watched<T extends FieldDictation>(T dictation) =>
      dictation..addListener(() => _moved(dictation));

  void _moved(FieldDictation dictation) {
    setState(() {});
    _language = dictation.listening ?? _language;
    _dictation.open ? _bubble.show() : _bubble.hide();
    final problem = dictation.problem;
    if (problem != null && problem != _said) {
      showAppSnack(context, SpeechCopy.dictation(problem));
    }
    _said = problem;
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
    final translates = await _translates(language);
    if (translates == null || !mounted) return;
    // What was said before goes in first. Was the message sent instead, the
    // microphone stays off: nobody tapped for the next one.
    if (!(await _translated?.finished ?? true) || !mounted) return;
    widget.of.onStart?.call();
    _said = null;
    final translation = widget.translation;
    if (!translates || translation == null) return _typed.start(language);
    final translated = _translated ??= _watched(
      TranslatedDictation(
        widget.speech,
        translation: translation,
        field: widget.of.controller,
        onChanged: (text) => widget.of.onChanged?.call(text),
      ),
    );
    await translated.start(language);
  }

  /// Whether what is said in [language] is translated, with both models here.
  /// Null when the person wants neither.
  Future<bool?> _translates(SpeechLanguage language) async {
    final translation = widget.translation;
    if (translation == null) return false;
    await translation.dictation.load();
    final now = translation.dictation.value;
    final from = translationLanguageOf(language.code);
    final to = now.targetLanguage;
    if (!now.isTranslationEnabled || from == null || from == to) return false;
    try {
      final missing = await translation.missing(from, to);
      if (missing.isEmpty) return true;
      if (!mounted) return null;
      return await showTranslationModelSheet(
        context,
        translation,
        missing,
        onMobileData: readOnMobileData(context),
      );
    } on TranslationException catch (e) {
      if (mounted) showAppSnack(context, TranslationCopy.failed(e.problem));
      return null;
    }
  }

  /// Whether, and into what, it is translated. Who answers goes on speaking.
  Future<void> _translation(TranslationService translation) async {
    await _dictation.stop();
    if (!mounted) return;
    final answered = await showDictationTranslationSheet(context, translation);
    final language = _language;
    if (answered && mounted && language != null) await _listen(language);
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

  Widget _pill() {
    final translation = widget.translation;
    final translated = _translated;
    void change() => unawaited(_change());
    if (translated != null && translated.open && translation != null) {
      return DictationPill(
        dictation: translated,
        language: _language!,
        onChange: change,
        onTranslation: () => unawaited(_translation(translation)),
      );
    }
    return _ListeningBubble(
      language: _typed.listening,
      translation: translation,
      onChange: change,
      onTranslate: () => unawaited(_translation(translation!)),
    );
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
        child: _pill(),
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

/// Which language it listens for, while it does, and the way to another one or
/// to a translation.
class _ListeningBubble extends StatelessWidget {
  const _ListeningBubble({
    required this.language,
    required this.translation,
    required this.onChange,
    required this.onTranslate,
  });

  final SpeechLanguage? language;

  /// Null where nothing can be translated.
  final TranslationService? translation;
  final VoidCallback onChange;
  final VoidCallback onTranslate;

  @override
  Widget build(BuildContext context) {
    final language = this.language;
    if (language == null) return const SizedBox.shrink();
    final color = context.appColors.strongPillLabel;
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(color: color);
    final translation = this.translation;
    final cannot =
        translation != null &&
        translation.dictation.value.isTranslationEnabled &&
        translationLanguageOf(language.code) == null;
    return DictationGround(
      child: Wrap(
        spacing: AppSpacing.md,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(SpeechCopy.listening(language), style: style),
          ),
          if (cannot) Text(TranslationCopy.unsupported(language), style: style),
          SpeechAction(label: SpeechCopy.change, color: color, onTap: onChange),
          if (translation != null)
            SpeechAction(
              label: TranslationCopy.translate,
              color: color,
              onTap: onTranslate,
            ),
        ],
      ),
    );
  }
}
