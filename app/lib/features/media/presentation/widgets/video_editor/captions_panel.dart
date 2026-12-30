import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../core/icons/dz_icon.dart';
import '../../../../../core/icons/dz_icons.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../../shared/widgets/primitives/layout/app_menu_item_row.dart';
import '../../../domain/video_edit.dart';
import '../photo_editor/editor_chrome.dart';
import '../photo_editor/editor_controls.dart';
import 'video_timeline.dart';

/// The Captions tool: the spoken language and Generate (with
/// [onGenerate]), a file to import, and the captions themselves. A tap on
/// one ([onOpen]) opens it for correction in its place ([open]).
///
/// The server knows a few languages, which are a menu ([languageCode],
/// [onLanguage]). This device knows many: they are a list of its own
/// ([deviceLanguage], [onPickLanguage]), and how far it is shows under Generate
/// ([progress]).
class CaptionsPanel extends StatelessWidget {
  const CaptionsPanel({
    super.key,
    required this.wide,
    required this.captions,
    required this.open,
    required this.languageCode,
    required this.busy,
    required this.onLanguage,
    required this.onGenerate,
    required this.onImport,
    required this.onRemoveAll,
    required this.onOpen,
    required this.onText,
    required this.onClose,
    required this.onRemove,
    this.deviceLanguage,
    this.onPickLanguage,
    this.progress,
  });

  final bool wide;
  final List<VideoCaption> captions;
  final int? open;
  final String languageCode;
  final bool busy;
  final ValueChanged<String> onLanguage;

  /// Null where captions cannot be generated.
  final VoidCallback? onGenerate;
  final VoidCallback onImport;
  final VoidCallback onRemoveAll;
  final ValueChanged<int> onOpen;

  /// The open caption's text as typed.
  final ValueChanged<String> onText;

  /// The open caption is corrected.
  final VoidCallback onClose;
  final VoidCallback onRemove;

  /// The name of the language this device listens for; null: the server does.
  final String? deviceLanguage;
  final VoidCallback? onPickLanguage;
  final Widget? progress;

  static const _languages = [
    ('en-US', 'English (US)'),
    ('en-IN', 'English (India)'),
    ('hi-IN', 'Hindi'),
    ('te-IN', 'Telugu'),
    ('ta-IN', 'Tamil'),
    ('es-ES', 'Spanish'),
    ('fr-FR', 'French'),
  ];

  @override
  Widget build(BuildContext context) {
    final onGenerate = this.onGenerate;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (onGenerate != null)
          EditorSection(
            wide: wide,
            child: _languageAndGenerate(
              EditorPill(
                label: 'Generate',
                icon: DzIcons.alt,
                light: true,
                onPressed: busy ? null : onGenerate,
              ),
            ),
          ),
        if (progress case final progress?)
          EditorSection(wide: wide, child: progress),
        if (captions.isEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: EditorHint(
              onGenerate == null
                  ? 'Import a caption file (SRT or WebVTT).'
                  : 'Generate captions from what is said, or import a caption '
                        'file.',
              wide: wide,
            ),
          ),
          EditorSection(
            wide: wide,
            child: EditorPill(
              label: 'Import file',
              icon: DzIcons.upload,
              stretch: true,
              onPressed: busy ? null : onImport,
            ),
          ),
        ] else
          EditorSection(
            wide: wide,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _head(),
                for (final (i, cue) in captions.indexed)
                  if (i == open)
                    _OpenCaption(
                      key: ValueKey(cue.start),
                      cue: cue,
                      onText: onText,
                      onClose: onClose,
                      onRemove: onRemove,
                    )
                  else
                    _ClosedCaption(
                      cue: cue,
                      onTap: busy ? null : () => onOpen(i),
                    ),
              ],
            ),
          ),
      ],
    );
  }

  /// Side by side, or one under the other where that would cut the
  /// language's name (the tablet's panel, larger text).
  Widget _languageAndGenerate(Widget generate) => LayoutBuilder(
    builder: (context, box) =>
        box.maxWidth < MediaQuery.textScalerOf(context).scale(310)
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.sm,
            children: [_language(), generate],
          )
        : Row(
            spacing: AppSpacing.sm,
            children: [
              Expanded(child: _language()),
              generate,
            ],
          ),
  );

  Widget _head() => Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Semantics(
        liveRegion: true,
        child: Text(
          captions.length == 1 ? '1 caption' : '${captions.length} captions',
          style: const TextStyle(
            color: EditorColors.onButton,
            fontSize: AppFontSize.row,
            fontWeight: AppTypeTokens.weightUi,
          ),
        ),
      ),
      Wrap(
        children: [
          AppPillButton(
            label: 'Replace',
            icon: DzIcons.upload,
            variant: AppButtonVariant.text,
            onPressed: busy ? null : onImport,
          ),
          AppPillButton(
            label: 'Remove',
            icon: DzIcons.trash,
            variant: AppButtonVariant.text,
            semanticsLabel: 'Remove all captions',
            onPressed: busy ? null : onRemoveAll,
          ),
        ],
      ),
    ],
  );

  Widget _language() {
    if (deviceLanguage case final name?) {
      return Semantics(
        button: true,
        label: 'Spoken language, $name',
        excludeSemantics: true,
        onTap: busy ? null : onPickLanguage,
        child: AppInkWell(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          onTap: busy ? null : onPickLanguage,
          child: _languagePill(name),
        ),
      );
    }
    final name = _languages.firstWhere((l) => l.$1 == languageCode).$2;
    return PopupMenuButton<String>(
      tooltip: 'Spoken language',
      enabled: !busy,
      initialValue: languageCode,
      onSelected: onLanguage,
      itemBuilder: (_) => [
        for (final (code, name) in _languages)
          PopupMenuItem(
            value: code,
            child: AppMenuItemRow(
              icon: DzIcons.globe,
              label: name,
              selected: code == languageCode,
            ),
          ),
      ],
      child: AppFocusEdge(
        shape: const StadiumBorder(),
        child: _languagePill(name),
      ),
    );
  }

  Widget _languagePill(String name) => Container(
    constraints: const BoxConstraints(minHeight: AppSpacing.minTapTarget),
    padding: const EdgeInsets.symmetric(horizontal: 14),
    decoration: BoxDecoration(
      border: Border.all(color: EditorColors.fieldEdge),
      borderRadius: BorderRadius.circular(AppRadius.pill),
    ),
    child: Row(
      spacing: AppSpacing.sm,
      children: [
        const DzIcon(
          DzIcons.globe,
          size: AppIconSize.sm,
          color: EditorColors.onButton,
        ),
        Expanded(
          child: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: EditorColors.onButton,
              fontSize: AppFontSize.label,
              fontWeight: AppTypeTokens.weightLabel,
            ),
          ),
        ),
        const DzIcon(
          DzIcons.chevronDown,
          size: AppIconSize.sm,
          color: EditorColors.onButton,
        ),
      ],
    ),
  );
}

String _times(VideoCaption cue) =>
    '${videoClock(cue.start)} to ${videoClock(cue.end)}';

const _timesStyle = TextStyle(
  color: EditorColors.hint,
  fontSize: AppFontSize.caption,
  height: 18 / AppFontSize.caption,
  fontFeatures: [FontFeature.tabularFigures()],
);

class _ClosedCaption extends StatelessWidget {
  const _ClosedCaption({required this.cue, required this.onTap});

  final VideoCaption cue;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: onTap != null,
    label: '${cue.text}\n${_times(cue)}',
    hint: 'Correct this caption',
    excludeSemantics: true,
    onTap: onTap,
    child: Material(
      type: MaterialType.transparency,
      child: AppInkWell(
        borderRadius: BorderRadius.circular(AppRadius.field),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            spacing: AppSpacing.sm,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      cue.text,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: EditorColors.onButton,
                        fontSize: AppFontSize.row,
                        height: 21 / AppFontSize.row,
                      ),
                    ),
                    Text(_times(cue), style: _timesStyle),
                  ],
                ),
              ),
              const DzIcon(
                DzIcons.compose,
                size: AppIconSize.sm,
                color: EditorColors.hint,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _OpenCaption extends StatefulWidget {
  const _OpenCaption({
    super.key,
    required this.cue,
    required this.onText,
    required this.onClose,
    required this.onRemove,
  });

  final VideoCaption cue;
  final ValueChanged<String> onText;
  final VoidCallback onClose;
  final VoidCallback onRemove;

  @override
  State<_OpenCaption> createState() => _OpenCaptionState();
}

class _OpenCaptionState extends State<_OpenCaption> {
  late final _text = TextEditingController(text: widget.cue.text);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border(double width) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.thumb),
      borderSide: BorderSide(color: EditorColors.accent, width: width),
    );
    return Container(
      margin: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      padding: const EdgeInsets.fromLTRB(14, 0, 14, AppSpacing.smd),
      decoration: BoxDecoration(
        color: EditorColors.card,
        borderRadius: BorderRadius.circular(AppRadius.field),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(_times(widget.cue), style: _timesStyle)),
              AppIconButton(
                icon: DzIcons.trash,
                tooltip: 'Remove this caption',
                color: EditorColors.hint,
                onPressed: widget.onRemove,
              ),
            ],
          ),
          Semantics(
            label: 'Caption',
            child: TextField(
              controller: _text,
              autofocus: true,
              minLines: 1,
              maxLines: 4,
              // Enter finishes the caption; a pasted line break may stay.
              textInputAction: TextInputAction.done,
              keyboardType: TextInputType.text,
              textCapitalization: TextCapitalization.sentences,
              inputFormatters: [
                LengthLimitingTextInputFormatter(kMaxCaptionLength),
              ],
              onChanged: widget.onText,
              onSubmitted: (_) => widget.onClose(),
              cursorColor: EditorColors.accent,
              style: const TextStyle(
                color: EditorColors.onButton,
                fontSize: AppFontSize.row,
              ),
              decoration: InputDecoration(
                hintText: 'Left empty, this caption is removed',
                hintStyle: const TextStyle(color: EditorColors.hint),
                isDense: true,
                filled: false,
                contentPadding: const EdgeInsets.all(AppSpacing.smd),
                border: border(1),
                enabledBorder: border(1),
                focusedBorder: border(2),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
