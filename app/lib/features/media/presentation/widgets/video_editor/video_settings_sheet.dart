import 'package:material_ui/material_ui.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../../domain/video_edit.dart';
import '../photo_editor/editor_chrome.dart';

/// X's `Content settings` sheet: the content flags and the download
/// permission, each a switch that applies at once. [labels] holds the bits
/// (`VideoLabel` and `kAllowVideoDownload`); the sheet changes it in place,
/// so a dismiss keeps what was switched, as in X.
Future<void> showVideoSettingsSheet(
  BuildContext context,
  ValueNotifier<int> labels,
) => showAppSheet<void>(
  context: context,
  semanticLabel: 'Content settings',
  material: const MaterialSheetOptions(
    isScrollControlled: true,
    useSafeArea: true,
    // The viewers' black: the editor opens it from above its own theme.
    backgroundColor: EditorColors.sheet,
  ),
  tabletDialogMaxWidth: 440,
  builder: (context) => _VideoSettings(labels: labels),
);

class _VideoSettings extends StatelessWidget {
  const _VideoSettings({required this.labels});

  final ValueNotifier<int> labels;

  static const _flags = [
    (VideoLabel.nudity, 'Nudity', Icons.checkroom_outlined),
    (VideoLabel.violence, 'Violence', Icons.sentiment_dissatisfied_outlined),
    (VideoLabel.sensitive, 'Sensitive', Icons.shield_outlined),
    (VideoLabel.ai, 'Made with AI', Icons.auto_awesome_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    const heading = TextStyle(
      color: EditorColors.onButton,
      fontSize: 19,
      fontWeight: FontWeight.w800,
    );
    return Material(
      color: EditorColors.sheet,
      child: SafeArea(
        top: false,
        child: ValueListenableBuilder<int>(
          valueListenable: labels,
          builder: (context, bits, _) => SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 12, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: const Text(
                          'Content settings',
                          style: TextStyle(
                            color: EditorColors.onButton,
                            fontSize: 21,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      icon: const Icon(
                        Icons.close,
                        color: EditorColors.onButton,
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const Divider(color: EditorColors.button, height: 16),
                const SizedBox(height: 12),
                Semantics(
                  header: true,
                  child: const Text('Content Flags', style: heading),
                ),
                const SizedBox(height: 4),
                for (final (label, name, icon) in _flags)
                  _row(name, icon, bits & label.bit != 0, (on) {
                    // The latest bits: two quick taps may share one frame.
                    final now = labels.value;
                    labels.value = on ? now | label.bit : now & ~label.bit;
                  }),
                const SizedBox(height: 12),
                Semantics(
                  header: true,
                  child: const Text('Permissions', style: heading),
                ),
                const SizedBox(height: 4),
                _row(
                  'Allow downloads',
                  Icons.download_outlined,
                  bits & kAllowVideoDownload != 0,
                  (on) => labels.value = on
                      ? labels.value | kAllowVideoDownload
                      : labels.value & ~kAllowVideoDownload,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(
    String label,
    IconData icon,
    bool value,
    ValueChanged<bool> onChanged,
  ) => MergeSemantics(
    child: ListTile(
      contentPadding: const EdgeInsets.only(right: 4),
      minTileHeight: 56,
      leading: Icon(icon, color: EditorColors.onButton, size: 26),
      title: Text(
        label,
        style: const TextStyle(
          color: EditorColors.onButton,
          fontSize: AppFontSize.title,
        ),
      ),
      trailing: Switch(
        value: value,
        onChanged: onChanged,
        activeTrackColor: EditorColors.accent,
        activeThumbColor: EditorColors.onButton,
        inactiveThumbColor: EditorColors.onButton,
        inactiveTrackColor: EditorColors.disabledPill,
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      onTap: () => onChanged(!value),
    ),
  );
}
