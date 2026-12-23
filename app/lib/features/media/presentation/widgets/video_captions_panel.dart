part of 'video_editor.dart';

class _VideoCaptionsPanel extends StatelessWidget {
  const _VideoCaptionsPanel({
    required this.count,
    required this.languageCode,
    required this.onLanguage,
    required this.busy,
    required this.progress,
    required this.canGenerate,
    required this.onGenerate,
    required this.onImport,
    required this.onReview,
    required this.onRemove,
  });
  final int count;
  final String languageCode;
  final ValueChanged<String> onLanguage;
  final bool busy, canGenerate;
  final Widget? progress;
  final VoidCallback onGenerate, onImport, onReview, onRemove;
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
    final language = _languages.firstWhere((l) => l.$1 == languageCode).$2;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (progress case final line?)
            line
          else
            Semantics(
              liveRegion: true,
              child: Text(
                count == 0
                    ? (canGenerate
                          ? 'Generate captions from what is said, or import a caption file.'
                          : 'Import a caption file (SRT or WebVTT).')
                    : count == 1
                    ? '1 caption'
                    : '$count captions',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: EditorColors.onButton,
                  fontSize: AppFontSize.row,
                ),
              ),
            ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              if (canGenerate)
                PopupMenuButton<String>(
                  tooltip: 'Spoken language',
                  enabled: !busy,
                  initialValue: languageCode,
                  onSelected: onLanguage,
                  itemBuilder: (_) => [
                    for (final (code, name) in _languages)
                      PopupMenuItem(value: code, child: Text(name)),
                  ],
                  child: _DarkPill(
                    label: language,
                    icon: Icons.arrow_drop_down,
                    trailingIcon: true,
                  ),
                ),
              _DarkPill(
                label: count == 0 ? 'Import file' : 'Replace',
                icon: Icons.upload_file_outlined,
                onPressed: busy ? null : onImport,
              ),
              if (count > 0) ...[
                _DarkPill(
                  label: 'Review',
                  icon: Icons.edit_outlined,
                  onPressed: busy ? null : onReview,
                ),
                _DarkPill(
                  label: 'Remove',
                  icon: Icons.delete_outline,
                  onPressed: busy ? null : onRemove,
                ),
              ],
            ],
          ),
          if (canGenerate) ...[
            const SizedBox(height: 12),
            _WhitePill(
              label: 'Generate captions',
              icon: Icons.closed_caption_outlined,
              onPressed: busy ? null : onGenerate,
            ),
          ],
        ],
      ),
    );
  }
}

String _time(Duration value) =>
    '${value.inMinutes}:${(value.inSeconds % 60).toString().padLeft(2, '0')}.'
    '${value.inMilliseconds % 1000 ~/ 100}';

Future<({int index, String text})?> _editCaption(
  BuildContext context,
  List<VideoCaption> captions,
) async {
  final index = await showAppMaterialDialog<int>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Review captions'),
      content: SizedBox(
        width: 440,
        height: MediaQuery.sizeOf(context).height * .45,
        child: ListView.builder(
          itemCount: captions.length,
          itemBuilder: (context, index) {
            final cue = captions[index];
            return ListTile(
              title: Text(cue.text),
              subtitle: Text('${_time(cue.start)} – ${_time(cue.end)}'),
              trailing: const Icon(Icons.edit_outlined),
              onTap: () => Navigator.pop(context, index),
            );
          },
        ),
      ),
    ),
  );
  if (!context.mounted || index == null) return null;
  final cue = captions[index];
  var edited = cue.text;
  final text = await showAppMaterialDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Edit caption'),
      content: TextFormField(
        initialValue: edited,
        autofocus: true,
        maxLength: 240,
        maxLines: 4,
        onChanged: (value) => edited = value,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, edited.trim()),
          child: const Text('Apply'),
        ),
      ],
    ),
  );
  return text == null ? null : (index: index, text: text);
}
