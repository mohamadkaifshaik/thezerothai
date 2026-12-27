import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../../../shared/format/calendar_day.dart';
import '../../../../shared/format/scheduled_time.dart';
import '../../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/feedback/app_spinner.dart';
import '../../../../shared/widgets/primitives/inputs/app_text_field.dart';
import '../../../../shared/widgets/primitives/overlays/app_alert_confirm.dart';
import '../../../../shared/widgets/primitives/overlays/app_dialog.dart';
import '../../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../domain/history/message_archive.dart' show ArchiveException;
import '../../domain/history/message_backup.dart';
import '../thread/copy_message.dart';

const kBackupTitle = 'Message backup';
const kBackupAbout =
    'Once a day, the messages on this device are saved so that a new device '
    'can have them when this one is lost. They are encrypted with a recovery '
    'code that only you have. A backup is kept for 180 days.';
const kBackupTurnOn = 'Turn on';
const kBackupWriteDown =
    'This is your recovery code. Write it down and keep it somewhere other '
    'than on this device. Without it nobody can open the backup, and we '
    "can't help.";
const kBackupConfirmLabel = 'The last 4 characters of the code';
const kBackupStart = 'Start backup';
const kBackupNow = 'Back up now';
const kBackupShowCode = 'Show recovery code';
const kBackupTurnOff = 'Turn off and delete';
const kBackupRestore = 'Restore';
const kBackupDelete = 'Delete';
const kBackupCodeLabel = 'Recovery code';
const kBackupWrongCode =
    'This code does not open the backup. Check each group.';

String backupDate(DateTime at) =>
    DateFormat.yMMMd().add_jm().format(at.toLocal());

/// "Last backup today, 4:10 AM", or its day.
String lastBackupText(DateTime at, DateTime now, {bool use24Hour = false}) {
  final day = switch (formatPastDay(at, now)) {
    'Today' => 'today',
    'Yesterday' => 'yesterday',
    final day => day,
  };
  return 'Last backup $day, ${formatScheduledClock(at, use24Hour: use24Hour)}';
}

String _failureText(Object e) => switch (e) {
  WrongBackupCode() => kBackupWrongCode,
  ArchiveException() =>
    'The backup is damaged. What could be read before that is here.',
  NetworkException() => 'No connection. Try again when you are online.',
  _ => 'Something went wrong. Try again.',
};

/// What the sheet shows. Holds the recovery code: no `toString`.
class BackupViewState {
  const BackupViewState({
    this.loading = false,
    this.mine,
    this.found = const [],
    this.newCode,
    this.restoring,
    this.progress,
    this.codeShown = false,
    this.said,
    this.failure,
  });

  final bool loading;

  /// The backup of this device, or null while it is off.
  final BackupState? mine;

  /// While it is off: what is on the server.
  final List<pb.Backup> found;

  /// A code to write down before it is turned on.
  final String? newCode;

  /// The one whose code is asked for.
  final pb.Backup? restoring;
  final double? progress;
  final bool codeShown;

  /// What was done last.
  final String? said;
  final Object? failure;

  bool get running => progress != null;
}

class BackupCubit extends Cubit<BackupViewState> {
  BackupCubit(this._backup, {this.onUnexpectedError})
    : super(const BackupViewState(loading: true));

  final MessageBackup _backup;
  final void Function(Object error, StackTrace stack)? onUnexpectedError;

  void _show(BackupViewState next) {
    if (!isClosed) emit(next);
  }

  Future<void> load({String? said, Object? failure}) async {
    BackupState? mine;
    var found = const <pb.Backup>[];
    try {
      mine = await _backup.state();
      if (mine == null) found = await _backup.stored();
    } catch (e, stack) {
      _report(e, stack);
      failure ??= e;
    }
    _show(
      BackupViewState(mine: mine, found: found, said: said, failure: failure),
    );
  }

  void _report(Object e, StackTrace stack) {
    if (e is AppException || e is WrongBackupCode || e is ArchiveException) {
      return;
    }
    onUnexpectedError?.call(StateError('messageBackup'), stack);
  }

  /// A code for a backup that starts now.
  Future<void> begin() async =>
      _show(BackupViewState(newCode: await _backup.newCode()));

  void askCodeOf(pb.Backup backup) => _show(BackupViewState(restoring: backup));

  void showCode() => _show(BackupViewState(mine: state.mine, codeShown: true));

  /// Turns it on with the code that was written down, and makes the first one.
  Future<void> start() async {
    final code = state.newCode;
    if (code == null) return;
    await _work((tell) async {
      await _backup.turnOn(code);
      await _backup.backUp(onProgress: tell);
      return 'Your messages are backed up.';
    });
  }

  Future<void> backUpNow() => _work((tell) async {
    await _backup.backUp(onProgress: tell);
    return 'Your messages are backed up.';
  });

  Future<void> restore(String code) async {
    final from = state.restoring;
    if (from == null) return;
    await _work((tell) async {
      final back = await _backup.restore(from, code, onProgress: tell);
      final n = back.added;
      return '${n == 1 ? '1 message' : '$n messages'} restored from the '
          'backup of ${backupDate(back.madeAt)}. New messages are backed up '
          'with the same code.';
    }, again: from);
  }

  Future<void> turnOff() => _work((_) async {
    await _backup.turnOff();
    return 'The backup is off, and the one of this device is deleted.';
  });

  Future<void> delete(pb.Backup backup) => _work((_) async {
    await _backup.delete(backup);
    return 'The backup is deleted.';
  });

  /// [again]: the code is asked for again when it fails.
  Future<void> _work(
    Future<String> Function(void Function(double) tell) body, {
    pb.Backup? again,
  }) async {
    if (state.running) return;
    void tell(double p) => _show(BackupViewState(progress: p));
    tell(0);
    try {
      await load(said: await body(tell));
    } catch (e, stack) {
      _report(e, stack);
      again == null
          ? await load(failure: e)
          : _show(BackupViewState(restoring: again, failure: e));
    }
  }
}

/// Opens the message backup of this device.
Future<void> showMessageBackup(
  BuildContext context, {
  required MessageBackup backup,
  void Function(Object error, StackTrace stack)? onUnexpectedError,
}) {
  Widget sheet(BuildContext context) => BlocProvider(
    create: (_) =>
        BackupCubit(backup, onUnexpectedError: onUnexpectedError)..load(),
    child: const MessageBackupSheet(),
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
          semanticLabel: kBackupTitle,
          material: const MaterialSheetOptions(
            isScrollControlled: true,
            useSafeArea: true,
          ),
          builder: sheet,
        );
}

class MessageBackupSheet extends StatefulWidget {
  const MessageBackupSheet({super.key});

  static const fieldKey = ValueKey('backup-code-field');

  @override
  State<MessageBackupSheet> createState() => _MessageBackupSheetState();
}

class _MessageBackupSheetState extends State<MessageBackupSheet> {
  final _typed = TextEditingController();

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cubit = context.read<BackupCubit>();
    final state = context.watch<BackupCubit>().state;
    return SafeArea(
      child: Padding(
        // Outside the scroll view, so that it scrolls the field clear of the
        // keyboard.
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.lg,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      kBackupTitle,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  AppIconButton(
                    icon: DzIcons.close,
                    tooltip: 'Close',
                    onPressed: () => Navigator.maybePop(context),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              if (state.said case final said?) _line(said, live: true),
              if (state.failure case final e?)
                _line(_failureText(e), live: true),
              ...switch (state) {
                BackupViewState(loading: true) => [
                  const Padding(
                    padding: EdgeInsets.all(AppSpacing.lg),
                    child: Center(child: AppSpinner(size: AppIconSize.xl)),
                  ),
                ],
                BackupViewState(running: true, :final progress) => [
                  _line('Working. This can take a few minutes.', live: true),
                  LinearProgressIndicator(
                    value: progress == 0 ? null : progress,
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                BackupViewState(:final newCode?) => _writeDown(cubit, newCode),
                BackupViewState(restoring: _?) => _enterCode(cubit),
                BackupViewState(:final mine?) => _on(
                  cubit,
                  mine,
                  state.codeShown,
                ),
                _ => _off(cubit, state.found),
              },
            ],
          ),
        ),
      ),
    );
  }

  Widget _line(String text, {bool live = false}) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.md),
    child: Semantics(
      liveRegion: live,
      child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
    ),
  );

  static const _gap = SizedBox(height: AppSpacing.sm);

  Widget _button(String label, VoidCallback? onPressed, {bool main = true}) =>
      AppPillButton(
        label: label,
        variant: main ? AppButtonVariant.primary : AppButtonVariant.outline,
        onPressed: onPressed,
      );

  List<Widget> _off(BackupCubit cubit, List<pb.Backup> found) => [
    _line(kBackupAbout),
    for (final b in found) ...[
      _line('There is a backup from ${backupDate(b.createdAt.toDateTime())}.'),
      Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: [
          _button(kBackupRestore, () {
            _typed.clear();
            cubit.askCodeOf(b);
          }),
          _button(
            kBackupDelete,
            () => unawaited(
              _sure(
                'Delete this backup?',
                "The messages in it can't be restored any more.",
                kBackupDelete,
                () => cubit.delete(b),
              ),
            ),
            main: false,
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.lg),
    ],
    _button(kBackupTurnOn, () {
      _typed.clear();
      unawaited(cubit.begin());
    }, main: found.isEmpty),
  ];

  List<Widget> _writeDown(BackupCubit cubit, String code) => [
    _line(kBackupWriteDown),
    _Code(code),
    Align(
      child: AppPillButton(
        label: 'Copy',
        variant: AppButtonVariant.text,
        onPressed: () => unawaited(
          copyMessageText(context, formatBackupCode(code), private: true),
        ),
      ),
    ),
    _gap,
    _field(kBackupConfirmLabel),
    ListenableBuilder(
      listenable: _typed,
      builder: (context, _) => _button(
        kBackupStart,
        _typed.text.trim().toUpperCase() == code.substring(code.length - 4)
            ? () => unawaited(cubit.start())
            : null,
      ),
    ),
  ];

  List<Widget> _enterCode(BackupCubit cubit) => [
    _line('Enter the recovery code you wrote down.'),
    _field(kBackupCodeLabel),
    ListenableBuilder(
      listenable: _typed,
      builder: (context, _) {
        final code = parseBackupCode(_typed.text);
        return _button(
          kBackupRestore,
          code == null ? null : () => unawaited(cubit.restore(code)),
        );
      },
    ),
    _gap,
    _button('Back', () => unawaited(cubit.load()), main: false),
  ];

  List<Widget> _on(BackupCubit cubit, BackupState mine, bool codeShown) => [
    _line(
      mine.madeAt == null
          ? 'On. No backup has been made yet.'
          : 'On. Last backup: ${backupDate(mine.madeAt!)}.',
    ),
    if (codeShown) ...[_Code(mine.code), const SizedBox(height: AppSpacing.md)],
    _button(kBackupNow, () => unawaited(cubit.backUpNow())),
    _gap,
    if (!codeShown) ...[
      _button(kBackupShowCode, cubit.showCode, main: false),
      _gap,
    ],
    _button(
      kBackupTurnOff,
      () => unawaited(
        _sure(
          'Turn off the backup?',
          'The backup of this device is deleted. If you lose the device, its '
              "messages can't be restored.",
          'Turn off',
          cubit.turnOff,
        ),
      ),
      main: false,
    ),
  ];

  /// Nothing typed here is learned by the keyboard.
  Widget _field(String label) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.md),
    child: AppTextField(
      key: MessageBackupSheet.fieldKey,
      label: label,
      kind: AppFieldKind.verbatim,
      controller: _typed,
      textCapitalization: TextCapitalization.characters,
      maxLines: null,
      keyboardType: TextInputType.visiblePassword,
    ),
  );

  Future<void> _sure(
    String title,
    String body,
    String yes,
    Future<void> Function() then,
  ) async {
    if (await showAppAlertConfirm(
      context,
      title: title,
      message: body,
      confirmLabel: yes,
    )) {
      await then();
    }
  }
}

/// A recovery code in groups of four.
class _Code extends StatelessWidget {
  const _Code(this.code);

  final String code;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$kBackupCodeLabel: ${formatBackupCode(code).split('').join(' ')}',
    excludeSemantics: true,
    child: Center(
      child: ConstrainedBox(
        // Four groups a line: easier to copy by hand.
        constraints: BoxConstraints(
          maxWidth: MediaQuery.textScalerOf(context).scale(270),
        ),
        child: Text(
          formatBackupCode(code),
          textAlign: TextAlign.center,
          style: AppTextStyles.securityCodeFigure(
            Theme.of(context),
            size: AppTextStyles.securityCodeFigurePhone,
          ),
        ),
      ),
    ),
  );
}
