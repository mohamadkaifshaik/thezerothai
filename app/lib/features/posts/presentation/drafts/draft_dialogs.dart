import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/layout/tablet_modal.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/overlays/app_alert_confirm.dart';
import '../../../../shared/widgets/primitives/overlays/app_dialog.dart';

/// The answer to "Save post?".
enum SavePostChoice { save, discard }

/// The copy for [SavePostDialog.mediaNote]: drafts never keep media.
const kDraftsPhotosNote = "Photos aren't saved in drafts.";
const kDraftsGifNote = "A GIF isn't saved in drafts.";

/// "Save post?": shown when the composer is left with
/// unsent content. Resolves to [SavePostChoice.save] or
/// [SavePostChoice.discard], or null for "Keep editing" and a dismissed
/// dialog (the composer stays open). [mediaNote] is the extra line about
/// photos or a GIF.
Future<SavePostChoice?> showSavePostDialog(
  BuildContext context, {
  String? mediaNote,
}) => showAppDialog<SavePostChoice>(
  context: context,
  maxWidth: AppSize.alertDialogMax,
  builder: (_) => SavePostDialog(mediaNote: mediaNote),
);

class SavePostDialog extends StatelessWidget {
  const SavePostDialog({super.key, this.mediaNote});

  final String? mediaNote;

  @override
  Widget build(BuildContext context) {
    final note = mediaNote;
    void answer(SavePostChoice choice) => Navigator.of(context).pop(choice);
    return AppDialog(
      title: 'Save post?',
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('You can save this to send later from your drafts.'),
          if (note != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(note),
          ],
        ],
      ),
      actions: [
        AppPillButton(
          label: 'Keep editing',
          variant: AppButtonVariant.text,
          onPressed: () => Navigator.of(context).pop(),
        ),
        AppPillButton(
          label: 'Discard',
          variant: AppButtonVariant.danger,
          onPressed: () => answer(SavePostChoice.discard),
        ),
        AppPillButton(
          label: 'Save',
          onPressed: () => answer(SavePostChoice.save),
        ),
      ],
    );
  }
}

/// "Discard unsent posts?" (Edit mode). Resolves to true for Discard, false
/// for Keep or a dismissed dialog. [count] words the sentence.
Future<bool> showDiscardDraftsDialog(
  BuildContext context, {
  required int count,
}) => showAppAlertConfirm(
  context,
  title: 'Discard unsent posts?',
  message: count == 1
      ? 'This unsent post will be deleted from this device. It '
            "can't be undone."
      : 'These $count unsent posts will be deleted from this '
            "device. It can't be undone.",
  confirmLabel: 'Discard',
  cancelLabel: 'Keep',
  destructive: true,
);

/// The answer to "Sign out?" when this device holds the account's unsent
/// posts.
enum SignOutDraftsChoice {
  /// Sign out and delete the unsent posts from this device.
  delete,

  /// Sign out and keep them (the owner gets them back on the next sign-in).
  keep,
}

/// The sign-out notice (security L-5): said once, plainly, because on a
/// shared computer the rows stay readable in the browser profile.
const kSignOutDraftsBody = 'Your unsent posts stay on this device.';

/// "Sign out?" for an account that has unsent posts on this device.
/// Resolves to [SignOutDraftsChoice.delete] or [SignOutDraftsChoice.keep], or
/// null for "Cancel" and a dismissed dialog (the user stays signed in).
/// [host] is the tablet presentation resolved where the sign-out started
/// (the caller opens this from the root navigator's own context).
Future<SignOutDraftsChoice?> showSignOutDraftsDialog(
  BuildContext context, {
  TabletModalHost? host,
}) => showAppDialog<SignOutDraftsChoice>(
  context: context,
  maxWidth: AppSize.alertDialogMax,
  host: host,
  builder: (_) => const SignOutDraftsDialog(),
);

class SignOutDraftsDialog extends StatelessWidget {
  const SignOutDraftsDialog({super.key});

  @override
  Widget build(BuildContext context) {
    void answer(SignOutDraftsChoice choice) =>
        Navigator.of(context).pop(choice);
    return AppDialog(
      title: 'Sign out?',
      body: const Text(kSignOutDraftsBody),
      actions: [
        AppPillButton(
          label: 'Cancel',
          variant: AppButtonVariant.text,
          onPressed: () => Navigator.of(context).pop(),
        ),
        AppPillButton(
          label: 'Keep',
          variant: AppButtonVariant.outline,
          onPressed: () => answer(SignOutDraftsChoice.keep),
        ),
        AppPillButton(
          label: 'Delete them',
          variant: AppButtonVariant.danger,
          onPressed: () => answer(SignOutDraftsChoice.delete),
        ),
      ],
    );
  }
}
