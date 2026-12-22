import 'package:dzeroth/core/network/rate_limit_hold.dart';
import 'package:dzeroth/features/messages/data/timer_thread_poller.dart';
import 'package:dzeroth/features/messages/groups/domain/group_chats.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_cubits.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_thread_screen.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_group_chats.dart';

// When an open group asks the server, with no push at all: the real poller
// under the real screen (R4).

void main() {
  late FakeGroupChats chats;
  late Duration elapsed;

  setUp(() {
    elapsed = Duration.zero;
    chats = FakeGroupChats()
      ..thread = GroupThread(
        group: aGroup(encrypted: true),
        items: [textItem('m1', 'hi')],
      );
  });

  int polls() => chats.calls.where((c) => c.startsWith('refresh')).length;

  Future<void> wait(WidgetTester tester, Duration d) async {
    // Second by second: the poller reads its own clock.
    for (var i = 0; i < d.inSeconds; i++) {
      elapsed += const Duration(seconds: 1);
      await tester.pump(const Duration(seconds: 1));
    }
  }

  Future<GroupThreadCubit> pump(
    WidgetTester tester, {
    bool pushed = false,
  }) async {
    final cubit = GroupThreadCubit(
      chats,
      kGroupId,
      poller: (pull, {required pushed}) => TimerThreadPoller(
        pull: pull,
        rateLimitHold: RateLimitHold(monotonic: () => elapsed),
        monotonic: () => elapsed,
        pushCoverage: () => pushed(),
      ),
    );
    addTearDown(cubit.close);
    if (!pushed) {
      // Muted: the server pushes nothing.
      chats.thread!.group.callerMuted = true;
    }
    chats.refreshed = chats.thread;
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: cubit,
          child: GroupThreadScreen(
            ownUserId: kOwnId,
            onOpenInfo: () {},
            onBack: () {},
          ),
        ),
      ),
    );
    await cubit.load();
    await tester.pump();
    return cubit;
  }

  testWidgets('without push: every 4 s at first, then slower, then not at all; '
      'a touch starts it again', (tester) async {
    await pump(tester);
    await wait(tester, const Duration(seconds: 28));
    expect(polls(), 7);
    await wait(tester, const Duration(seconds: 60));
    expect(polls(), inInclusiveRange(12, 14));
    await wait(tester, const Duration(minutes: 6));
    final idle = polls();
    await wait(tester, const Duration(minutes: 5));
    expect(polls(), idle);
    await tester.tapAt(tester.getCenter(find.text('hi')));
    await wait(tester, const Duration(seconds: 5));
    expect(polls(), idle + 1);
  });

  testWidgets('with push: every 30 s', (tester) async {
    await pump(tester, pushed: true);
    await wait(tester, const Duration(seconds: 61));
    expect(polls(), 2);
  });

  testWidgets('in the background nothing is asked; back in front it asks at '
      'once', (tester) async {
    await pump(tester);
    final binding = tester.binding;
    binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
      ..handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await wait(tester, const Duration(minutes: 1));
    expect(polls(), 0);
    binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(polls(), 1);
  });

  testWidgets('under another page nothing is asked; shown again it asks at '
      'once', (tester) async {
    await pump(tester);
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(MaterialPageRoute<void>(builder: (_) => const Scaffold()));
    await tester.pumpAndSettle();
    final before = polls();
    await wait(tester, const Duration(minutes: 1));
    expect(polls(), before);
    navigator.pop();
    await tester.pumpAndSettle();
    expect(polls(), before + 1);
  });

  testWidgets('drawn from the vault first; the unread divider waits for the '
      'server', (tester) async {
    chats.storedThread = GroupThread(
      group: aGroup(encrypted: true),
      items: [textItem('m1', 'from the vault')],
      stored: true,
    );
    final cubit = GroupThreadCubit(chats, kGroupId);
    addTearDown(cubit.close);
    chats.refreshed = GroupThread(
      group: aGroup(encrypted: true, unread: 1),
      items: [textItem('m1', 'from the vault'), textItem('m2', 'new')],
    );
    final states = <GroupThreadState>[];
    addTearDown(cubit.stream.listen(states.add).cancel);
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: cubit,
          child: GroupThreadScreen(
            ownUserId: kOwnId,
            onOpenInfo: () {},
            onBack: () {},
          ),
        ),
      ),
    );
    await cubit.load();
    await tester.pump();
    expect(states.first.thread!.stored, isTrue);
    expect(find.text('new'), findsOneWidget);
    expect(find.byKey(GroupThreadScreen.unreadKey), findsOneWidget);
  });
}
