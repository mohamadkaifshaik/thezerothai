import 'dart:async' show Completer;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../../core/share/native_share.dart';
import '../../../../core/theme/app_theme.dart';
import '../../primitives/feedback/app_snack.dart';
import '../../primitives/layout/app_menu_item_row.dart';
import '../../primitives/overlays/app_sheet.dart';
import '../../primitives/overlays/sheet_option_row.dart';

/// What the user picked in the share menu.
enum PostShareChoice { sendInMessage, copyLink, shareVia, postAbout }

/// The label of the share menu's row that opens the message picker.
const kSendInMessageLabel = 'Send in a message';

/// The label of the plan share menu's row that opens the composer.
const kPostAboutPlanLabel = 'Post about this plan';

/// The 48dp square at the trailing edge of the render box of [context]: where
/// the Share button sits at the end of the post action row. It places the
/// anchored menu and the iPad / macOS share popover.
Rect targetRectOf(BuildContext context) {
  final box = context.findRenderObject();
  if (box is! RenderBox || !box.hasSize) return Rect.zero;
  return box.localToGlobal(Offset.zero) & box.size;
}

/// The menu behind a post's Share button (X-style): "Copy link" and,
/// where the device has a native share sheet ([NativeShare.isAvailable]),
/// "Share via...". Under [AppBreakpoints.mobile] it is a bottom sheet with a
/// title; from 600dp up it is a menu anchored at [anchor] (the Share button).
///
/// With [onSendInMessage] the menu leads with "Send in a message" (the caller
/// decides whether it exists: `messaging` + `dm_post_share`, and a protected
/// post only for its author); picking it closes the menu and calls it, so
/// `shared/` knows nothing of the Messages feature. Null: no such row.
///
/// With [onPostAbout] (the plan share menu) the menu leads with
/// "Post about this plan"; the caller decides whether it exists. Null: no row.
///
/// [onShared] is called once with [PostShareChoice.copyLink] after the
/// clipboard accepted the link, or with [PostShareChoice.shareVia] after the
/// share sheet reported a completed share ([NativeShareStatus.completed]); a
/// dismissed or unreported sheet, a refused clipboard and "Send in a message"
/// never call it. The caller decides what that means (the share count).
///
/// Everything is local: no RPC, no stream. The only thing that leaves the
/// device is [url], by the user's choice. "Copy link" writes exactly [url]
/// to the clipboard and answers with the toast "Copied to clipboard"; if the
/// clipboard refuses (some browsers) the toast says so instead, never
/// "Copied". A failing native sheet gets a toast too.
Future<void> showPostShareMenu(
  BuildContext context, {
  required String url,
  required NativeShare nativeShare,
  required Rect anchor,
  String title = 'Share post',
  VoidCallback? onSendInMessage,
  VoidCallback? onPostAbout,
  ValueChanged<PostShareChoice>? onShared,
}) async {
  // Everything the context is needed for is read before the first await: the
  // card under it may be gone by the time the user picks a row.
  final messenger = ScaffoldMessenger.of(context);
  final canShareVia = nativeShare.isAvailable;
  final canSend = onSendInMessage != null;
  final canPost = onPostAbout != null;
  // The window's width, also from a pane that tells its content a narrower
  // one.
  final window = View.of(context);
  final wide =
      window.physicalSize.width / window.devicePixelRatio >=
      AppBreakpoints.mobile;
  Animation<double>? sheetAnimation;
  final choice = wide
      ? await _showAnchoredMenu(
          context,
          anchor,
          canShareVia: canShareVia,
          canSend: canSend,
          canPost: canPost,
          title: title,
        )
      : await _showSheet(
          context,
          canShareVia: canShareVia,
          canSend: canSend,
          canPost: canPost,
          title: title,
          onShareViaAnimation: (animation) => sheetAnimation = animation,
        );
  if (choice == null) return;
  switch (choice) {
    case PostShareChoice.sendInMessage:
      onSendInMessage?.call();
    case PostShareChoice.postAbout:
      onPostAbout?.call();
    case PostShareChoice.copyLink:
      try {
        await Clipboard.setData(ClipboardData(text: url));
      } catch (_) {
        messenger.showAppSnack("Couldn't copy the link. Try again.");
        return;
      }
      messenger.showAppSnack('Copied to clipboard');
      onShared?.call(PostShareChoice.copyLink);
    case PostShareChoice.shareVia:
      await _waitUntilDismissed(sheetAnimation);
      try {
        final status = await nativeShare.shareUrl(url, anchor: anchor);
        if (status == NativeShareStatus.completed) {
          onShared?.call(PostShareChoice.shareVia);
        }
      } catch (_) {
        messenger.showAppSnack("Couldn't open the share sheet. Try again.");
      }
  }
}

Future<void> _waitUntilDismissed(Animation<double>? animation) async {
  if (animation == null || animation.status == AnimationStatus.dismissed) {
    return;
  }
  final done = Completer<void>();
  void listener(AnimationStatus status) {
    if (status == AnimationStatus.dismissed) {
      animation.removeStatusListener(listener);
      if (!done.isCompleted) done.complete();
    }
  }

  animation.addStatusListener(listener);
  await done.future;
}

Future<PostShareChoice?> _showSheet(
  BuildContext context, {
  required bool canShareVia,
  required bool canSend,
  required bool canPost,
  required String title,
  ValueChanged<Animation<double>?>? onShareViaAnimation,
}) {
  return showAppSheet<PostShareChoice>(
    context: context,
    // Over the phone shell's floating bar and button, not under them.
    material: const MaterialSheetOptions(
      useRootNavigator: true,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
    ),
    builder: (context) => SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            child: Semantics(
              header: true,
              child: Text(title, style: Theme.of(context).textTheme.titleLarge),
            ),
          ),
          if (canPost)
            SheetOptionRow(
              icon: Icons.edit_outlined,
              label: kPostAboutPlanLabel,
              onTap: () => Navigator.of(context).pop(PostShareChoice.postAbout),
            ),
          if (canSend)
            SheetOptionRow(
              icon: Icons.mail_outline,
              label: kSendInMessageLabel,
              onTap: () =>
                  Navigator.of(context).pop(PostShareChoice.sendInMessage),
            ),
          SheetOptionRow(
            icon: Icons.link,
            label: 'Copy link',
            onTap: () => Navigator.of(context).pop(PostShareChoice.copyLink),
          ),
          if (canShareVia)
            SheetOptionRow(
              icon: Icons.ios_share,
              label: 'Share via...',
              onTap: () {
                onShareViaAnimation?.call(ModalRoute.of(context)?.animation);
                Navigator.of(context).pop(PostShareChoice.shareVia);
              },
            ),
          const SizedBox(height: AppSpacing.sm),
        ],
      ),
    ),
  );
}

Future<PostShareChoice?> _showAnchoredMenu(
  BuildContext context,
  Rect anchor, {
  required bool canShareVia,
  required bool canSend,
  required bool canPost,
  required String title,
}) {
  final overlay = Overlay.of(context).context.findRenderObject()! as RenderBox;
  return showMenu<PostShareChoice>(
    context: context,
    position: RelativeRect.fromRect(anchor, Offset.zero & overlay.size),
    semanticLabel: title,
    items: [
      if (canPost)
        const PopupMenuItem(
          value: PostShareChoice.postAbout,
          child: AppMenuItemRow(
            icon: Icons.edit_outlined,
            label: kPostAboutPlanLabel,
          ),
        ),
      if (canSend)
        const PopupMenuItem(
          value: PostShareChoice.sendInMessage,
          child: AppMenuItemRow(
            icon: Icons.mail_outline,
            label: kSendInMessageLabel,
          ),
        ),
      const PopupMenuItem(
        value: PostShareChoice.copyLink,
        child: AppMenuItemRow(icon: Icons.link, label: 'Copy link'),
      ),
      if (canShareVia)
        const PopupMenuItem(
          value: PostShareChoice.shareVia,
          child: AppMenuItemRow(icon: Icons.ios_share, label: 'Share via...'),
        ),
    ],
  );
}
