import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/feedback/app_spinner.dart';
import '../../../../shared/widgets/primitives/overlays/app_dialog.dart';
import '../../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../domain/history/message_history.dart';
import '../e2ee/conversation_encryption_panel.dart' show SecurityCodeGrid;

const kHistoryTitle = 'Message history';
const kHistoryCompare =
    'Open this on the other device too. Only go on if both show the same '
    'code.';
const kHistorySend = 'Codes match, send';
const kHistoryTake = 'Codes match, add';
const kHistoryDismiss = "Don't add";
const kHistoryDiffer =
    'If the codes differ, stop and remove the other device from this list.';

String historyFailureText(Object error) => switch (error) {
  HistoryException(failure: HistoryFailure.otherDevice) =>
    "The other device can't take part right now. Open the app on it and try "
        'again.',
  HistoryException(failure: HistoryFailure.notTrusted) =>
    'This did not come from the device whose code you compared, or was '
        'changed on the way. Nothing of it was added.',
  HistoryException(failure: HistoryFailure.spent) =>
    "This can't be opened any more. Send it again from the other device.",
  HistoryException(failure: HistoryFailure.notReady) =>
    'Encrypted messages are not ready on this device yet.',
  NetworkException() => 'No connection. Try again when you are online.',
  _ => 'Something went wrong. Try again.',
};

String historyDoneText(int messages, {required bool sent}) =>
    switch ((messages, sent)) {
      (0, true) => 'There are no messages on this device to send.',
      (1, true) => '1 message is ready. Now open this on the other device.',
      (_, true) =>
        '$messages messages are ready. Now open this on the other device.',
      (0, false) => 'All of them were here already.',
      (1, false) => '1 message was added.',
      (_, false) => '$messages messages were added.',
    };

/// What the sheet shows. Holds the code: no `toString`.
class HistoryState {
  const HistoryState({
    this.peer,
    this.offer,
    this.progress,
    this.taking = false,
    this.done,
    this.failure,
  });

  final HistoryPeer? peer;

  /// What the other device sent, or null.
  final pb.Archive? offer;

  /// 0 to 1 while it runs; [taking]: into this device.
  final double? progress;
  final bool taking;

  /// How many messages went over.
  final int? done;
  final Object? failure;

  bool get running => progress != null;
}

class HistoryCubit extends Cubit<HistoryState> {
  HistoryCubit(this._history, this.deviceId, {this.onUnexpectedError})
    : super(const HistoryState());

  final MessageHistory _history;
  final String deviceId;
  final void Function(Object error, StackTrace stack)? onUnexpectedError;

  Future<void> load() async {
    emit(const HistoryState());
    await _guard(() async {
      final peer = await _history.peer(deviceId);
      final offers = await _history.offers(peer);
      _show(HistoryState(peer: peer, offer: offers.firstOrNull));
    });
  }

  Future<void> send() => _run(
    taking: false,
    (peer, tell) => _history.send(peer, onProgress: tell),
  );

  Future<void> take() {
    final offer = state.offer;
    if (offer == null) return Future.value();
    return _run(
      taking: true,
      (peer, tell) => _history.take(peer, offer, onProgress: tell),
    );
  }

  /// Turns down what was sent; what is left is the choice to send from here.
  Future<void> dismiss() async {
    final offer = state.offer;
    if (offer == null) return;
    await _guard(() async {
      await _history.dismiss(offer);
      _show(HistoryState(peer: state.peer));
    });
  }

  Future<void> _run(
    Future<int> Function(HistoryPeer peer, void Function(double) tell) work, {
    required bool taking,
  }) async {
    final HistoryState(:peer, :offer, :running) = state;
    if (peer == null || running) return;
    void tell(double p) => _show(
      HistoryState(peer: peer, offer: offer, progress: p, taking: taking),
    );
    tell(0);
    await _guard(() async {
      final n = await work(peer, tell);
      _show(HistoryState(peer: peer, done: n, taking: taking));
    });
  }

  Future<void> _guard(Future<void> Function() body) async {
    try {
      await body();
    } catch (e, stack) {
      if (e is! AppException && e is! HistoryException) {
        onUnexpectedError?.call(StateError('messageHistory'), stack);
      }
      _show(
        HistoryState(
          peer: state.peer,
          offer: state.offer,
          taking: state.taking,
          failure: e,
        ),
      );
    }
  }

  void _show(HistoryState next) {
    if (!isClosed) emit(next);
  }
}

/// Opens the message history of this device and the own device [deviceId].
Future<void> showMessageHistory(
  BuildContext context, {
  required MessageHistory history,
  required String deviceId,
  void Function(Object error, StackTrace stack)? onUnexpectedError,
}) {
  Widget sheet(BuildContext context) => BlocProvider(
    create: (_) =>
        HistoryCubit(history, deviceId, onUnexpectedError: onUnexpectedError)
          ..load(),
    child: const MessageHistorySheet(),
  );
  return MediaQuery.sizeOf(context).width >= AppBreakpoints.mobile
      ? showAppMaterialDialog<void>(
          context: context,
          builder: (context) => Dialog(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: sheet(context),
            ),
          ),
        )
      : showAppSheet<void>(
          context: context,
          semanticLabel: kHistoryTitle,
          material: const MaterialSheetOptions(
            isScrollControlled: true,
            useSafeArea: true,
          ),
          builder: sheet,
        );
}

/// The code to compare, and then the messages from here to the other device or
/// the ones it sent. The same on both devices.
class MessageHistorySheet extends StatelessWidget {
  const MessageHistorySheet({super.key});

  static const sendKey = ValueKey('history-send');
  static const takeKey = ValueKey('history-take');
  static const closeKey = ValueKey('history-close');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final state = context.watch<HistoryCubit>().state;
    final cubit = context.read<HistoryCubit>();
    final peer = state.peer;
    final done = state.done;
    final offer = state.offer;
    Widget line(String text, {bool live = false}) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Semantics(
        liveRegion: live,
        child: Text(text, style: theme.textTheme.bodyMedium),
      ),
    );
    return PopScope(
      canPop: !state.running,
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      kHistoryTitle,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  AppIconButton(
                    key: closeKey,
                    icon: DzIcons.close,
                    tooltip: 'Close',
                    onPressed: state.running
                        ? null
                        : () => Navigator.maybePop(context),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              if (done != null)
                line(historyDoneText(done, sent: !state.taking), live: true)
              else if (state.running) ...[
                line(
                  state.taking
                      ? 'Adding the messages. Keep this open.'
                      : 'Sending the messages. Keep this open.',
                  live: true,
                ),
                LinearProgressIndicator(value: state.progress),
                const SizedBox(height: AppSpacing.md),
              ] else ...[
                if (state.failure case final failure?)
                  line(historyFailureText(failure), live: true),
                if (peer == null)
                  state.failure == null
                      ? const Padding(
                          padding: EdgeInsets.all(AppSpacing.lg),
                          child: Center(
                            child: AppSpinner(size: AppIconSize.xl),
                          ),
                        )
                      : AppPillButton(
                          label: 'Try again',
                          onPressed: () => unawaited(cubit.load()),
                        )
                else ...[
                  if (offer != null)
                    line('The other device sent its messages to this one.'),
                  line(kHistoryCompare),
                  SecurityCodeGrid(digits: peer.code.replaceAll(' ', '')),
                  const SizedBox(height: AppSpacing.md),
                  line(kHistoryDiffer),
                  if (offer != null) ...[
                    AppPillButton(
                      key: takeKey,
                      label: kHistoryTake,
                      onPressed: () => unawaited(cubit.take()),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    AppPillButton(
                      label: kHistoryDismiss,
                      variant: AppButtonVariant.outline,
                      onPressed: () => unawaited(cubit.dismiss()),
                    ),
                  ] else ...[
                    line(
                      'This sends every message you can read here, encrypted '
                      'so that only the other device can open it. Photos and '
                      'files stay in the chats for 30 days, as always.',
                    ),
                    AppPillButton(
                      key: sendKey,
                      label: kHistorySend,
                      onPressed: () => unawaited(cubit.send()),
                    ),
                  ],
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}
