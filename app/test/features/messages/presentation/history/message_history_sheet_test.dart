import 'dart:async';
import 'dart:typed_data';

import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/messages/domain/e2ee/pipeline/encrypted_messaging.dart';
import 'package:dzeroth/features/messages/domain/history/message_history.dart';
import 'package:dzeroth/features/messages/presentation/history/message_history_sheet.dart';
import 'package:dzeroth/features/settings/presentation/widgets/own_device_row.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';

import '../../../../support/helpers/screen_golden.dart';

/// The sheet of the message history between two devices (messages plan P3.1).
class FakeMessageHistory implements MessageHistory {
  final calls = <String>[];
  Object? peerFails;
  Object? workFails;
  List<pb.Archive> offered = [];

  /// Send and take wait for it when set.
  Completer<int>? held;
  void Function(double done)? tell;

  @override
  Future<HistoryPeer> peer(String deviceId) async {
    calls.add('peer $deviceId');
    if (peerFails case final e?) throw e;
    return HistoryPeer(
      deviceId: deviceId,
      code:
          '31415 92653 58979 32384 62643 38327 95028 84197 16939 93751 '
          '05820 97494',
      key: Uint8List(32),
    );
  }

  @override
  Future<List<pb.Archive>> offers(HistoryPeer peer) async => offered;

  Future<int> _work(String what, void Function(double)? onProgress) async {
    calls.add(what);
    tell = onProgress;
    if (workFails case final e?) throw e;
    return await held?.future ?? 1234;
  }

  @override
  Future<int> send(HistoryPeer peer, {void Function(double)? onProgress}) =>
      _work('send', onProgress);

  @override
  Future<int> take(
    HistoryPeer peer,
    pb.Archive archive, {
    void Function(double)? onProgress,
  }) => _work('take ${archive.archiveId}', onProgress);

  @override
  Future<void> dismiss(pb.Archive archive) async =>
      calls.add('dismiss ${archive.archiveId}');
}

void main() {
  late FakeMessageHistory history;
  setUp(() => history = FakeMessageHistory());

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
        theme: buildAppTheme(brightness: brightness),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(text)),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () =>
                  showMessageHistory(context, history: history, deviceId: 'd2'),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('the code first; then the messages go, and it says how '
      'many', (tester) async {
    await open(tester);
    expect(find.text('31415'), findsOneWidget);
    expect(find.text('97494'), findsOneWidget);
    expect(find.text(kHistoryCompare), findsOneWidget);
    expect(history.calls, ['peer d2'], reason: 'nothing before the tap');
    history.held = Completer();
    await tester.tap(find.byKey(MessageHistorySheet.sendKey));
    await tester.pump();
    history.tell!(0.4);
    await tester.pump();
    expect(
      tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      0.4,
    );
    // It stays while it runs.
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(kHistoryTitle), findsOneWidget);
    history.held!.complete(1234);
    await tester.pumpAndSettle();
    expect(find.text(historyDoneText(1234, sent: true)), findsOneWidget);
    await tester.tap(find.byKey(MessageHistorySheet.closeKey));
    await tester.pumpAndSettle();
    expect(find.text(kHistoryTitle), findsNothing);
  });

  testWidgets('what the other device sent is taken, or turned down', (
    tester,
  ) async {
    history.offered = [pb.Archive(archiveId: 'a1')];
    await open(tester);
    expect(find.byKey(MessageHistorySheet.sendKey), findsNothing);
    await tester.tap(find.byKey(MessageHistorySheet.takeKey));
    await tester.pumpAndSettle();
    expect(history.calls, ['peer d2', 'take a1']);
    expect(find.text('1234 messages were added.'), findsOneWidget);
    await tester.tap(find.byKey(MessageHistorySheet.closeKey));
    await tester.pumpAndSettle();

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(kHistoryDismiss));
    await tester.pumpAndSettle();
    expect(history.calls.last, 'dismiss a1');
    expect(find.byKey(MessageHistorySheet.sendKey), findsOneWidget);
  });

  testWidgets('a failure is said, and it can be tried again', (tester) async {
    history.peerFails = const HistoryException(HistoryFailure.otherDevice);
    await open(tester);
    expect(find.text(historyFailureText(history.peerFails!)), findsOneWidget);
    history.peerFails = null;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    history.workFails = const NetworkException('cut');
    await tester.tap(find.byKey(MessageHistorySheet.sendKey));
    await tester.pumpAndSettle();
    expect(find.text(historyFailureText(history.workFails!)), findsOneWidget);
    history.workFails = null;
    await tester.tap(find.byKey(MessageHistorySheet.sendKey));
    await tester.pumpAndSettle();
    expect(find.text(historyDoneText(1234, sent: true)), findsOneWidget);
  });

  testWidgets('fits a small screen with large text', (tester) async {
    history.offered = [pb.Archive(archiveId: 'a1')];
    await open(tester, size: const Size(320, 568), text: 2);
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(
      find.text(kHistoryDismiss),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('the row of a device offers it only when it can', (tester) async {
    var opened = 0;
    Future<void> row({VoidCallback? onHistory}) => tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(brightness: Brightness.light),
        home: Scaffold(
          body: OwnDeviceRow(
            device: OwnDevice(
              ref: 'd2',
              thisDevice: false,
              addedAt: DateTime.now(),
              inConversations: true,
            ),
            now: DateTime.now(),
            onHistory: onHistory,
          ),
        ),
      ),
    );
    await row();
    expect(find.text(kHistoryTitle), findsNothing);
    await row(onHistory: () => opened++);
    expect(
      tester.getSize(find.widgetWithText(AppPillButton, kHistoryTitle)).height,
      greaterThanOrEqualTo(48),
    );
    await tester.tap(find.text(kHistoryTitle));
    expect(opened, 1);
  });

  group('goldens', () {
    setUpAll(loadScreenFonts);
    testWidgets('send', (tester) async {
      await open(tester);
      await expectScreenGolden(tester, 'history_send');
    });
    testWidgets('take', (tester) async {
      history.offered = [pb.Archive(archiveId: 'a1')];
      await open(tester, brightness: Brightness.dark);
      await expectScreenGolden(tester, 'history_take');
    });
    testWidgets('desktop, running', (tester) async {
      await open(tester, size: const Size(1100, 800));
      history.held = Completer();
      await tester.tap(find.byKey(MessageHistorySheet.sendKey));
      await tester.pump();
      history.tell!(0.6);
      await tester.pump(const Duration(seconds: 1));
      await expectScreenGolden(tester, 'history_running');
    });
  });
}
