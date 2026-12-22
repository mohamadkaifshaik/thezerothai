import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/layout/app_menu_item_row.dart';
import '../../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../domain/chat_files.dart';
import '../widgets/chat_image.dart' show watchChatImages;
import 'media_send_rows.dart' show maybeMediaSends;

/// What the button beside the message field can add.
enum ChatAttachChoice {
  photos(Icons.photo_outlined, 'Photos'),
  file(Icons.insert_drive_file_outlined, 'File');

  const ChatAttachChoice(this.icon, this.label);

  final IconData icon;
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

/// What can be added to an encrypted chat here (watched: it follows the flags).
List<ChatAttachChoice> watchAttachChoices(BuildContext context) {
  if (watchChatImages(context) == null) return const [];
  final files =
      maybeMediaSends(context) != null &&
      maybeFilePicker(context) != null &&
      context.select(
        (OnboardingBloc? b) =>
            b?.state.enabledFeatures.contains(kFeatureChatFiles) ?? false,
      );
  return [ChatAttachChoice.photos, if (files) ChatAttachChoice.file];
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
                child: InkWell(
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
