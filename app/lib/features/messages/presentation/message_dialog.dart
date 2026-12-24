import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/router/page_below.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/layout/tablet_modal.dart';

/// The widest a dialog of Messages grows.
const double kMessageDialogWidth = 480;

/// The route of the pages that start or change a chat (New message, New
/// group, Add people): the whole screen below 600 dp, a card over the page
/// from there.
Route<T> messageDialogRoute<T>(
  BuildContext context, {
  RouteSettings? settings,
  required WidgetBuilder builder,
}) => DialogRoute<T>(
  context: context,
  settings: settings,
  barrierDismissible: true,
  barrierLabel: 'Close',
  // [DialogPageFrame] adds the safe area (but on the tablet layout).
  useSafeArea: false,
  builder: (_) => DialogPageFrame(
    builder: (context, host) => MessageDialog(host: host, builder: builder),
  ),
);

/// [messageDialogRoute] as a page of the router.
class MessageDialogPage extends Page<void> {
  const MessageDialogPage({super.key, required this.builder});

  final WidgetBuilder builder;

  @override
  Route<void> createRoute(BuildContext context) =>
      messageDialogRoute<void>(context, settings: this, builder: builder);
}

/// The frame of [messageDialogRoute]. On the tablet layout ([host]) the card
/// is centred on the content area beside the rail; the barrier covers the
/// whole window, rail included.
class MessageDialog extends StatelessWidget {
  const MessageDialog({super.key, required this.builder, this.host});

  final WidgetBuilder builder;
  final TabletModalHost? host;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final child = Builder(builder: builder);
    if (size.width < AppBreakpoints.mobile) {
      return Dialog.fullscreen(child: SafeArea(child: child));
    }
    return Dialog(
      insetPadding:
          host?.dialogInsets(context, maxWidth: kMessageDialogWidth) ??
          const EdgeInsets.all(AppSpacing.lg),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: kMessageDialogWidth),
        child: SizedBox(
          height: math.min(size.height - 2 * AppSpacing.lg, 640),
          child: child,
        ),
      ),
    );
  }
}
