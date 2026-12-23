import 'package:material_ui/material_ui.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../../domain/media_feature_flag.dart';
import 'editor_canvas.dart';
import 'editor_chrome.dart';
import 'editor_session.dart';

/// X's Alt text screen: the photo above a description field, a counter of
/// [kMaxAltTextLength] (in runes, as `AttachmentsCubit.setAltText` counts),
/// and Done, off over the limit. No ✕: system back is [onCancel] (the host's
/// `PopScope` calls it). [onChanged] reports the text as it is typed (for a
/// host that must know whether back would drop it).
class AltTextMode extends StatefulWidget {
  const AltTextMode({
    super.key,
    required this.session,
    required this.onDone,
    required this.onCancel,
    this.onChanged,
  });

  final EditorSession session;
  final ValueChanged<String> onDone;
  final VoidCallback onCancel;
  final ValueChanged<String>? onChanged;

  @override
  State<AltTextMode> createState() => _AltTextModeState();
}

class _AltTextModeState extends State<AltTextMode> {
  late final TextEditingController _text = TextEditingController(
    text: widget.session.alt,
  );

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height;
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: _text,
      builder: (context, value, _) {
        final count = value.text.runes.length;
        final over = count > kMaxAltTextLength;
        return ColoredBox(
          color: EditorColors.background,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              EditorTopBar(
                title: 'Alt text',
                actionLabel: 'Done',
                onAction: over ? null : () => widget.onDone(_text.text),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        height: height * 0.3,
                        child: EditorCanvas(session: widget.session),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _text,
                        onChanged: widget.onChanged,
                        autofocus: true,
                        minLines: 1,
                        maxLines: null,
                        keyboardType: TextInputType.multiline,
                        textCapitalization: TextCapitalization.sentences,
                        style: const TextStyle(
                          color: EditorColors.onButton,
                          fontSize: AppFontSize.title,
                        ),
                        cursorColor: EditorColors.onButton,
                        decoration: const InputDecoration(
                          hintText: 'Add a description…',
                          hintStyle: TextStyle(
                            color: EditorColors.disabledPill,
                          ),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          filled: false,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Expanded(
                            child: Text(
                              'Describe this photo for people who are blind or '
                              'have low vision.',
                              style: TextStyle(
                                color: EditorColors.disabledPill,
                                fontSize: AppFontSize.small,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Semantics(
                            liveRegion: over,
                            child: Text(
                              '$count / $kMaxAltTextLength',
                              style: TextStyle(
                                color: over
                                    ? EditorColors.danger
                                    : EditorColors.disabledPill,
                                fontSize: AppFontSize.small,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
