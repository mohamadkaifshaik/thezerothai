import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/layout/dialog_layout.dart';
import '../../../shared/widgets/primitives/overlays/app_dialog.dart';

/// The height of the dialogs that choose people for a group, and of the
/// shorter New message.
const double kGroupDialogHeight = 620;
const double kNewMessageDialogHeight = 560;

/// The route of the pages that start or change a chat (New message, New
/// group, Add people): the whole screen below 600 dp, a card over the page
/// from there, [height] tall where the window has the room.
Route<T> messageDialogRoute<T>(
  BuildContext context, {
  RouteSettings? settings,
  double height = kGroupDialogHeight,
  required WidgetBuilder builder,
}) => DialogRoute<T>(
  context: context,
  settings: settings,
  barrierDismissible: true,
  barrierLabel: 'Close',
  barrierColor: context.appColors.scrim,
  // [MessageDialog] keeps clear of the safe area itself.
  useSafeArea: false,
  builder: (_) => MessageDialog(height: height, builder: builder),
);

/// [messageDialogRoute] as a page of the router.
class MessageDialogPage extends Page<void> {
  const MessageDialogPage({
    super.key,
    this.height = kGroupDialogHeight,
    required this.builder,
  });

  final double height;
  final WidgetBuilder builder;

  @override
  Route<void> createRoute(BuildContext context) => messageDialogRoute<void>(
    context,
    settings: this,
    height: height,
    builder: builder,
  );
}

/// The frame of [messageDialogRoute]: the card stands in the middle of the
/// window.
class MessageDialog extends StatelessWidget {
  const MessageDialog({super.key, required this.height, required this.builder});

  final double height;
  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) {
    final child = Builder(builder: builder);
    return opensAsDialog(context)
        ? AppDialogFrame(
            maxWidth: AppSize.sheetDialog,
            height: height,
            child: child,
          )
        : Dialog.fullscreen(child: SafeArea(child: child));
  }
}
