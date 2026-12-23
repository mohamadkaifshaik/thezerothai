import 'package:material_ui/material_ui.dart';

import 'editor_canvas.dart';
import 'editor_controls.dart';
import 'editor_frame.dart';
import 'editor_session.dart';

/// The Alt text tool: the photo and its description ([EditorAltField]). Done
/// is off over the limit; Cancel and system back are [onCancel]. [onChanged]
/// reports the text as it is typed (for a host that must know whether back
/// would drop it).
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
  Widget build(BuildContext context) =>
      ValueListenableBuilder<TextEditingValue>(
        valueListenable: _text,
        builder: (context, value, _) => EditorFrame(
          title: 'Alt text',
          onCancel: widget.onCancel,
          onDone: EditorAltField.fits(value.text)
              ? () => widget.onDone(_text.text)
              : null,
          stage: EditorCanvas(session: widget.session),
          panel: (context, wide) => EditorSection(
            wide: wide,
            label: 'Description',
            labelSpoken: false,
            labelOnPhone: true,
            child: EditorAltField(
              label: 'Description',
              controller: _text,
              onChanged: widget.onChanged,
              autofocus: true,
              minLines: wide ? 6 : 2,
            ),
          ),
        ),
      );
}
