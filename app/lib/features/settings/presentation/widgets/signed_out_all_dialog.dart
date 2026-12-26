import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/overlays/app_dialog.dart';
import '../../../auth/data/auth_repository.dart';
import '../../../messages/presentation/e2ee/encryption_copy.dart';

/// Says that a change signed every device out, this one included ([body]),
/// then signs this one out ([AuthRepository.reportRemovalSignedOutAll], with
/// the answer of its check).
///
/// One action, not dismissible by the barrier or Escape. Fix round 1, m2 /
/// round 2, F4: reported once, when the dialog closes OR when its content
/// leaves the tree without closing (a navigator disposed under it never
/// completes its future).
Future<void> showSignedOutAllDialog(
  BuildContext context,
  AuthRepository auth, {
  required String uid,
  required SignInProbe? probed,
  required String body,
}) async {
  var reported = false;
  void report() {
    if (reported) return;
    reported = true;
    auth.reportRemovalSignedOutAll(uid, probed: probed);
  }

  await showAppDialog<void>(
    context: context,
    barrierDismissible: false,
    maxWidth: AppSize.alertDialogMax,
    builder: (dialogContext) => _OnGone(
      onGone: report,
      child: AppDialog(
        title: kDeviceRemovedSignInAgainTitle,
        body: Text(body),
        actions: [
          AppPillButton(
            label: kDeviceRemovedSignInAgainAction,
            autofocus: true,
            onPressed: () => Navigator.of(dialogContext).pop(),
          ),
        ],
      ),
    ),
  );
  report();
}

/// Runs [onGone] when it leaves the tree (fix round 1, m2). Fix round 2, F4:
/// a pageless route removed with its page is normally completed, so the
/// dialog's future resolves; only a navigator that is disposed under it
/// leaves that future incomplete, and this covers that case. A rebuild (a
/// resize, a rotation) keeps the same state, so it never runs then.
class _OnGone extends StatefulWidget {
  const _OnGone({required this.onGone, required this.child});

  final VoidCallback onGone;
  final Widget child;

  @override
  State<_OnGone> createState() => _OnGoneState();
}

class _OnGoneState extends State<_OnGone> {
  @override
  void dispose() {
    widget.onGone();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
