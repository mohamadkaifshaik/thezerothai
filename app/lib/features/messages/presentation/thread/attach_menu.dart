import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon_data.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../../../../shared/widgets/primitives/layout/app_menu_item_row.dart';
import '../../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../domain/chat_files.dart';
import '../../domain/chat_videos.dart';
import '../widgets/chat_image.dart' show watchChatImages;
import 'media_send_rows.dart' show maybeMediaSends;

/// What the button beside the message field can add.
enum ChatAttachChoice {
  photos(DzIcons.image, 'Photos'),
  video(DzIcons.video, 'Video'),
  file(DzIcons.document, 'File');

  const ChatAttachChoice(this.icon, this.label);

  final DzIconData icon;
  final String label;

  Key get key => ValueKey('attach-$name');
}

/// The picker of files above [context], or null when there is none.
ChatFilePicker? maybeFilePicker(BuildContext context) {
  try {
    return RepositoryProvider.of<ChatFilePicker>(context, listen: false);
  } on ProviderNotFoundException {
    return null;
  } on FlutterError {
    // flutter_bloc reports a missing repository as a FlutterError.
    return null;
  }
}

/// The picker of videos above [context], or null when there is none.
ChatVideoPicker? maybeVideoPicker(BuildContext context) {
  try {
    return RepositoryProvider.of<ChatVideoPicker>(context, listen: false);
  } on ProviderNotFoundException {
    return null;
  } on FlutterError {
    // flutter_bloc reports a missing repository as a FlutterError.
    return null;
  }
}

/// What can be added to an encrypted chat here (watched: it follows the flags).
List<ChatAttachChoice> watchAttachChoices(BuildContext context) {
  if (watchChatImages(context) == null) return const [];
  if (maybeMediaSends(context) == null) return const [ChatAttachChoice.photos];
  // Read before the platform is asked: the flags are watched either way.
  final (video, file) = context.select((OnboardingBloc? b) {
    final on = b?.state.enabledFeatures;
    return (
      on?.contains(kFeatureChatVideo) ?? false,
      on?.contains(kFeatureChatFiles) ?? false,
    );
  });
  return [
    ChatAttachChoice.photos,
    if (video && maybeVideoPicker(context) != null) ChatAttachChoice.video,
    if (file && maybeFilePicker(context) != null) ChatAttachChoice.file,
  ];
}

/// Asks which of [choices]; the only one is not asked for.
Future<ChatAttachChoice?> chooseAttachment(
  BuildContext context,
  List<ChatAttachChoice> choices,
) async {
  if (choices.length < 2) return choices.firstOrNull;
  if (MediaQuery.sizeOf(context).width < AppBreakpoints.expanded) {
    return showAppSheet<ChatAttachChoice>(
      context: context,
      semanticLabel: 'Attach',
      builder: (context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final c in choices)
            MergeSemantics(
              child: Semantics(
                button: true,
                child: AppInkWell(
                  key: c.key,
                  onTap: () => Navigator.pop(context, c),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                      vertical: AppSpacing.xs,
                    ),
                    child: AppMenuItemRow(icon: c.icon, label: c.label),
                  ),
                ),
              ),
            ),
          const SizedBox(height: AppSpacing.sm),
        ],
      ),
    );
  }
  final button = context.findRenderObject()! as RenderBox;
  final overlay = Overlay.of(context).context.findRenderObject()! as RenderBox;
  final at = button.localToGlobal(Offset.zero, ancestor: overlay) & button.size;
  return showMenu<ChatAttachChoice>(
    context: context,
    position: RelativeRect.fromRect(at, Offset.zero & overlay.size),
    items: [
      for (final c in choices)
        PopupMenuItem(
          key: c.key,
          value: c,
          child: AppMenuItemRow(icon: c.icon, label: c.label),
        ),
    ],
  );
}
