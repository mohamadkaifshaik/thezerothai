import 'package:material_ui/material_ui.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../../../../shared/widgets/primitives/layout/settings_group.dart';
import '../../../domain/photo_edit.dart';
import 'editor_canvas.dart';
import 'editor_chrome.dart';
import 'editor_session.dart';

/// X's Enhance screen: the photo, previewed live, over a card with the
/// `Auto-enhance` switch. Done ([onDone]) applies it; X has no ✕ here, and
/// system back ([onCancel], called by the host's `PopScope`) drops it.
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
  Widget build(BuildContext context) {
    return ColoredBox(
      color: EditorColors.background,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          EditorTopBar(
            title: 'Enhance',
            actionLabel: 'Done',
            onAction: () => widget.onDone(_working()),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: EditorCanvas(
                        session: widget.session,
                        edit: _working(),
                      ),
                    ),
                  ),
                  // At most half the room: at a large text scale on a small
                  // phone the card scrolls rather than hide the photo.
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: constraints.maxHeight / 2,
                    ),
                    child: SafeArea(
                      top: false,
                      minimum: const EdgeInsets.all(16),
                      child: SingleChildScrollView(child: _card()),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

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
          toggled: _enhance,
          onTap: () => setState(() => _enhance = !_enhance),
        ),
      ),
    );
  }
}
