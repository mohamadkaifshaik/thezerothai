import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../core/feature_flags/feature_flags.dart';
import '../../../../../core/icons/dz_icon_data.dart';
import '../../../../../core/icons/dz_icons.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../../../shared/widgets/primitives/layout/settings_group.dart';
import '../../../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../../domain/media_feature_flag.dart';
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

  @override
  Widget build(BuildContext context) => Material(
    color: EditorColors.sheet,
    child: SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          20,
          AppSpacing.sm,
          AppSpacing.smd,
          AppSpacing.md,
        ),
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
                        fontWeight: AppTypeTokens.weightUi,
                      ),
                    ),
                  ),
                ),
                AppIconButton(
                  icon: DzIcons.close,
                  tooltip: 'Close',
                  color: EditorColors.onButton,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            ValueListenableBuilder(
              valueListenable: labels,
              builder: (context, bits, _) => VideoContentSettings(
                bits: bits,
                // The latest bits: two quick taps may share one frame.
                onToggle: (bit) => labels.value ^= bit,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// The content flags and the download permission of [bits], each a switch
/// ([onToggle] with its bit).
class VideoContentSettings extends StatelessWidget {
  const VideoContentSettings({
    super.key,
    required this.bits,
    required this.onToggle,
  });

  final int bits;
  final ValueChanged<int> onToggle;

  static const _flags = [
    (VideoLabel.nudity, 'Nudity', DzIcons.shirt),
    (VideoLabel.violence, 'Violence', DzIcons.frown),
    (VideoLabel.sensitive, 'Sensitive', DzIcons.shield),
    (VideoLabel.ai, 'Made with AI', DzIcons.sparkle),
  ];

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _heading('Content flags'),
      for (final (label, name, icon) in _flags)
        // One that is set can always be taken off.
        if (label != VideoLabel.ai ||
            bits & label.bit != 0 ||
            _disclosureOn(context))
          _row(name, icon, label.bit),
      const Divider(color: EditorColors.line, height: AppSpacing.xl),
      _heading('Permissions'),
      _row('Allow downloads', DzIcons.download, kAllowVideoDownload),
    ],
  );

  static bool _disclosureOn(BuildContext context) {
    try {
      return isFeatureEnabled(context, kFeatureContentDisclosure);
    } on ProviderNotFoundException {
      return false;
    }
  }

  Widget _heading(String text) => Semantics(
    header: true,
    child: Text(
      text,
      style: const TextStyle(
        color: EditorColors.hint,
        fontSize: AppFontSize.row,
        fontWeight: AppTypeTokens.weightUi,
      ),
    ),
  );

  Widget _row(String label, DzIconData icon, int bit) => Theme(
    data: appViewerTheme,
    child: Material(
      type: MaterialType.transparency,
      child: SettingsRow(
        icon: icon,
        title: label,
        toggled: bits & bit != 0,
        onTap: () => onToggle(bit),
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      ),
    ),
  );
}
