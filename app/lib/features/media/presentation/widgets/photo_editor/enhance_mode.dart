import 'package:material_ui/material_ui.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../../../../shared/widgets/primitives/layout/settings_group.dart';
import '../../../domain/photo_edit.dart';
import 'editor_canvas.dart';
import 'editor_chrome.dart';
import 'editor_controls.dart';
import 'editor_frame.dart';
import 'editor_session.dart';

/// The Enhance tool: the photo, previewed live, with the `Auto-enhance`
/// switch. Done ([onDone]) applies it; Cancel and system back ([onCancel])
/// drop it.
class EnhanceMode extends StatefulWidget {
  const EnhanceMode({
    super.key,
    required this.session,
    required this.onDone,
    required this.onCancel,
  });

  final EditorSession session;
  final ValueChanged<PhotoEdit> onDone;
  final VoidCallback onCancel;

  @override
  State<EnhanceMode> createState() => _EnhanceModeState();
}

class _EnhanceModeState extends State<EnhanceMode> {
  late bool _enhance = widget.session.edit.enhance;

  PhotoEdit _working() => widget.session.edit.withLook(enhance: _enhance);

  @override
  Widget build(BuildContext context) => EditorFrame(
    title: 'Enhance',
    onCancel: widget.onCancel,
    onDone: () => widget.onDone(_working()),
    stage: EditorCanvas(session: widget.session, edit: _working()),
    panel: (context, wide) => EditorSection(wide: wide, child: _card()),
  );

  /// The switch row, read and toggled as one control (like a
  /// `SwitchListTile`).
  Widget _card() {
    return Theme(
      data: appViewerTheme,
      child: Material(
        color: EditorColors.card,
        borderRadius: BorderRadius.circular(AppRadius.thumb),
        clipBehavior: Clip.antiAlias,
        child: SettingsRow(
          icon: null,
          title: 'Auto-enhance',
          subtitle: 'Automatically adjust brightness, contrast, and colour.',
          subtitleMaxLines: null,
          toggled: _enhance,
          onTap: () => setState(() => _enhance = !_enhance),
        ),
      ),
    );
  }
}
