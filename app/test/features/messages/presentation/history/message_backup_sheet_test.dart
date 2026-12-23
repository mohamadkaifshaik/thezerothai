import 'dart:async';

import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/messages/domain/history/message_backup.dart';
import 'package:dzeroth/features/messages/presentation/history/message_backup_sheet.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

import '../../../../support/helpers/screen_golden.dart';

const _code = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
// Only shown, never compared with the clock.
final _at = DateTime(2026, 3, 14, 9, 41);

/// The sheet of the encrypted backup (messages plan P3.2).
class FakeMessageBackup implements MessageBackup {
  final calls = <String>[];
  BackupState? mine;
  List<pb.Backup> onServer = [];
  Object? fails;
  Completer<void>? held;

  Future<void> _do(String what) async {
    calls.add(what);
    if (fails case final e?) throw e;
  }

  @override
  Future<BackupState?> state() async => mine;

  @override
  Future<List<pb.Backup>> stored() async {
    if (fails case final e?) throw e;
    return onServer;
  }

  @override
  Future<String> newCode() async => _code;

  @override
  Future<void> turnOn(String code) async {
    calls.add('on $code');
    mine = BackupState(code: code);
  }

  @override
  Future<void> backUp({
    void Function(double done)? onProgress,
    bool gently = false,
  }) async {
    await _do('backUp');
    await held?.future;
    mine = BackupState(code: mine!.code, archiveId: 'a', madeAt: _at);
  }

  @override
  Future<({int added, DateTime madeAt})> restore(
    pb.Backup backup,
    String code, {
    void Function(double done)? onProgress,
  }) async {
    calls.add('restore ${backup.archiveId} $code');
    if (code != _code) throw const WrongBackupCode();
    mine = BackupState(code: code);
    return (added: 1234, madeAt: _at);
  }

  @override
  Future<void> turnOff() async {
    await _do('off');
    mine = null;
  }

  @override
  Future<void> delete(pb.Backup backup) async {
    await _do('delete ${backup.archiveId}');
    onServer = [];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

void main() {
  late FakeMessageBackup backup;
  setUp(() => backup = FakeMessageBackup());

  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double text = 1,
    Brightness brightness = Brightness.light,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(brightness: brightness),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(text)),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showMessageBackup(context, backup: backup),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Finder button(String label) => find.widgetWithText(AppPillButton, label);
  Future<void> tap(WidgetTester tester, String label) async {
    await tester.ensureVisible(button(label));
    await tester.tap(button(label));
    await tester.pumpAndSettle();
  }

  bool enabled(WidgetTester tester, String label) =>
      tester.widget<AppPillButton>(button(label)).onPressed != null;
  Future<void> type(WidgetTester tester, String text) async {
    await tester.enterText(find.byKey(MessageBackupSheet.fieldKey), text);
    await tester.pumpAndSettle();
  }

  testWidgets('turned on only with the end of the code, as a sign that it was '
      'written down; then the first backup is made', (tester) async {
    await open(tester);
    expect(find.text(kBackupAbout), findsOneWidget);
    await tap(tester, kBackupTurnOn);
    expect(find.text(formatBackupCode(_code)), findsOneWidget);
    expect(backup.calls, isEmpty);
    expect(enabled(tester, kBackupStart), isFalse);
    await type(tester, 'WXYQ');
    expect(enabled(tester, kBackupStart), isFalse);
    await type(tester, 'wxyz');
    await tap(tester, kBackupStart);
    expect(backup.calls, ['on $_code', 'backUp']);
    expect(find.text('Your messages are backed up.'), findsOneWidget);
    expect(find.text('On. Last backup: ${backupDate(_at)}.'), findsOneWidget);
    expect(find.text(formatBackupCode(_code)), findsNothing);
    await tap(tester, kBackupShowCode);
    expect(find.text(formatBackupCode(_code)), findsOneWidget);
  });

  testWidgets('a new device restores with the code; a wrong one can be '
      'corrected', (tester) async {
    backup.onServer = [
      pb.Backup(archiveId: 'a1', createdAt: Timestamp.fromDateTime(_at)),
    ];
    await open(tester);
    await tap(tester, kBackupRestore);
    expect(enabled(tester, kBackupRestore), isFalse);
    final wrong = '1${_code.substring(1)}';
    await type(tester, wrong);
    await tap(tester, kBackupRestore);
    expect(find.text(kBackupWrongCode), findsOneWidget);
    expect(find.text(wrong), findsOneWidget, reason: 'to be corrected');
    await type(tester, formatBackupCode(_code).toLowerCase());
    await tap(tester, kBackupRestore);
    expect(backup.calls.last, 'restore a1 $_code');
    expect(find.textContaining('1234 messages restored'), findsOneWidget);
    expect(find.text('On. No backup has been made yet.'), findsOneWidget);
  });

  testWidgets('turning off and deleting ask first', (tester) async {
    backup.mine = BackupState(code: _code, archiveId: 'a', madeAt: _at);
    await open(tester);
    await tap(tester, kBackupTurnOff);
    expect(backup.calls, isEmpty);
    await tester.tap(find.text('Turn off'));
    await tester.pumpAndSettle();
    expect(backup.calls, ['off']);
    expect(button(kBackupTurnOn), findsOneWidget);
  });

  testWidgets('offline: it says so, and stays on', (tester) async {
    backup
      ..mine = BackupState(code: _code, madeAt: _at)
      ..fails = const NetworkException('offline');
    await open(tester);
    await tap(tester, kBackupNow);
    expect(find.textContaining('No connection'), findsOneWidget);
    expect(button(kBackupNow), findsOneWidget);
  });

  testWidgets('fits a small screen with large text', (tester) async {
    await open(tester, size: const Size(320, 568), text: 2);
    expect(tester.takeException(), isNull);
    await tap(tester, kBackupTurnOn);
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(button(kBackupStart));
    expect(tester.takeException(), isNull);
  });

  group('goldens', () {
    setUpAll(loadScreenFonts);
    testWidgets('the code', (tester) async {
      await open(tester);
      await tap(tester, kBackupTurnOn);
      await expectScreenGolden(tester, 'backup_code');
    });
    testWidgets('on', (tester) async {
      backup.mine = BackupState(code: _code, madeAt: _at);
      await open(tester, brightness: Brightness.dark);
      await expectScreenGolden(tester, 'backup_on');
    });
    testWidgets('found', (tester) async {
      backup.onServer = [
        pb.Backup(archiveId: 'a1', createdAt: Timestamp.fromDateTime(_at)),
      ];
      await open(tester);
      await expectScreenGolden(tester, 'backup_found');
    });
  });
}
