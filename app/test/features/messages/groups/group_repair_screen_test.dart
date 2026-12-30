import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/messages/groups/domain/group_chats.dart';
import 'package:dzeroth/features/messages/groups/domain/group_crypto_ports.dart';
import 'package:dzeroth/features/messages/groups/domain/groups_feature_flag.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_copy.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_cubits.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_thread_screen.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';

import 'fake_group_chats.dart';

// What people see when a group stopped at an update their device can't apply
// (audit R1): whose device sent it, the way on, and the line a reset leaves.

class _MockOnboardingBloc extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

class _State extends Fake implements OnboardingState {
  _State(this.enabledFeatures);

  @override
  final Set<String> enabledFeatures;
}

const _repair = GroupRepair(
  generation: 1,
  epoch: 4,
  senderId: 'u-sam',
  senderDeviceId: 'sam-phone-000000',
  senderDeviceCode: '12345 67890 12345 67890',
);

pb.Group _group({
  bool admin = true,
  List<String> samDevices = const ['sam-phone-000000'],
}) => aGroup(encrypted: true, admin: admin)
  ..mlsGeneration = Int64(1)
  ..members[2].deviceIds.addAll(samDevices);

GroupThreadItem _resetLine(String by, {String id = 'reset-1'}) =>
    GroupThreadItem(
      message: pb.GroupMessage(
        id: id,
        groupId: kGroupId,
        senderId: by,
        event: GroupEventKind.GROUP_EVENT_KIND_ENCRYPTION_RESET,
        createdAt: Timestamp.fromDateTime(DateTime.now()),
      ),
      kind: GroupItemKind.system,
    );

void main() {
  late FakeGroupChats chats;

  setUp(() => chats = FakeGroupChats());

  Future<void> pumpThread(
    WidgetTester tester,
    GroupThread thread, {
    bool resetOn = true,
  }) async {
    chats.thread = thread;
    final onboarding = _MockOnboardingBloc();
    when(() => onboarding.state)
        .thenReturn(_State({kFeatureGroups, if (resetOn) kFeatureGroupsReset}));
    final cubit = GroupThreadCubit(chats, kGroupId);
    addTearDown(cubit.close);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(brightness: Brightness.light),
        home: MultiBlocProvider(
          providers: [
            BlocProvider<OnboardingBloc>.value(value: onboarding),
            BlocProvider.value(value: cubit..load()),
          ],
          child: GroupThreadScreen(
            ownUserId: kOwnId,
            onOpenInfo: () {},
            onBack: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  GroupThread stopped({
    bool admin = true,
    GroupRepair repair = _repair,
    List<String> samDevices = const ['sam-phone-000000'],
  }) => GroupThread(
    group: _group(admin: admin, samDevices: samDevices),
    items: [textItem('m1', 'see you there')],
    joined: false,
    repair: repair,
  );

  testWidgets('an admin sees whose device it was, reads the history, cannot '
      'send, and resets after confirming', (tester) async {
    await pumpThread(tester, stopped());
    expect(
      find.text(
        'An update from Sam\'s device couldn\'t be applied. $kGroupRepairAdmin',
      ),
      findsOneWidget,
    );
    expect(find.text(kGroupWaitingForWelcome), findsNothing);
    expect(find.text('see you there'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
    expect(find.text(kGroupRepairHint), findsOneWidget);
    final button = find.widgetWithText(AppPillButton, kGroupRepairReset);
    expect(tester.getSize(button).height, greaterThanOrEqualTo(48));

    // Cancelled: nothing happens.
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text(kGroupResetTitle), findsOneWidget);
    expect(find.textContaining('12345 67890 12345 67890'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(chats.calls.where((c) => c.startsWith('reset')), isEmpty);

    // Confirmed: the reset, then the thread as it is now, with its line.
    chats.refreshed = GroupThread(
      group: _group()..mlsGeneration = Int64(2),
      items: [textItem('m1', 'see you there'), _resetLine(kOwnId)],
    );
    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.tap(find.text(kGroupRepairReset).last);
    await tester.pumpAndSettle();
    expect(chats.calls, contains('reset $kGroupId 1'));
    expect(find.byKey(GroupThreadScreen.repairKey), findsNothing);
    expect(
      find.text(
        'You reset this group\'s encryption. New messages use new keys.',
      ),
      findsOneWidget,
    );
    expect(tester.widget<TextField>(find.byType(TextField)).enabled, isTrue);
  });

  testWidgets('a member, and an admin while resets are off, are told what '
      'happens next and get no button', (tester) async {
    for (final (admin, resetOn) in [(false, true), (true, false)]) {
      await pumpThread(tester, stopped(admin: admin), resetOn: resetOn);
      expect(
        find.textContaining(
          'Sam\'s device couldn\'t be applied. $kGroupRepairWaiting',
        ),
        findsOneWidget,
      );
      expect(find.text(kGroupRepairReset), findsNothing);
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
      expect(find.text('see you there'), findsOneWidget);
    }
  });

  testWidgets('a reset that fails says why and keeps the notice', (
    tester,
  ) async {
    await pumpThread(tester, stopped());
    await tester.tap(find.text(kGroupRepairReset));
    await tester.pumpAndSettle();
    chats.failNext = StateError('no');
    await tester.tap(find.text(kGroupRepairReset).last);
    await tester.pumpAndSettle();
    expect(find.text(groupErrorMessage(StateError('no'))), findsOneWidget);
    expect(find.byKey(GroupThreadScreen.repairKey), findsOneWidget);
    expect(
      tester
          .widget<AppPillButton>(
            find.widgetWithText(AppPillButton, kGroupRepairReset),
          )
          .onPressed,
      isNotNull,
    );
  });

  test('the cause names what is known', () {
    String cause(
      GroupRepair repair, {
      List<String> samDevices = const ['sam-phone-000000'],
    }) => groupRepairCause(
      _group(samDevices: samDevices),
      repair,
      ownUserId: kOwnId,
    );
    GroupRepair by(String user, String device) => GroupRepair(
      generation: 1,
      epoch: 1,
      senderId: user,
      senderDeviceId: device,
    );
    const failed = 'couldn\'t be applied.';
    expect(cause(_repair), 'An update from Sam\'s device $failed');
    expect(
      cause(_repair, samDevices: ['sam-phone-000000', 'sam-tablet-00000']),
      'An update from one of Sam\'s devices $failed',
    );
    // Its leaf may be gone from the list by now: it still counts.
    expect(
      cause(_repair, samDevices: ['sam-tablet-00000']),
      'An update from one of Sam\'s devices $failed',
    );
    // A commit from before the server stored the device.
    expect(cause(by('u-sam', '')), 'An update from Sam $failed');
    expect(cause(by(kOwnId, '')), 'An update from you $failed');
    expect(
      cause(by(kOwnId, 'mine-0000000000')),
      'An update from your device $failed',
    );
    // A deleted account, and someone who left.
    expect(cause(by('', '')), 'An update to this group $failed');
    expect(
      cause(by('u-gone', 'gone-00000000000')),
      'An update from Someone\'s device $failed',
    );
    expect(groupRepairCode(by('u-sam', '')), isNull);
  });

  test('the reset line and the inbox say who did it', () {
    final g = _group();
    String line(String by) =>
        groupSystemLine(g, _resetLine(by).message, ownUserId: kOwnId);
    expect(
      line('u-ada'),
      'Ada reset this group\'s encryption. New messages use new keys.',
    );
    g
      ..lastEvent = GroupEventKind.GROUP_EVENT_KIND_ENCRYPTION_RESET
      ..lastSenderId = 'u-ada';
    expect(
      groupInboxSnippet(g, ownUserId: kOwnId, senderName: 'Ada'),
      'Ada reset the group\'s encryption',
    );
    expect(groupInboxSnippet(g, ownUserId: kOwnId), 'Encryption reset');
  });

  testWidgets('what may work later is tried again without a push', (
    tester,
  ) async {
    const wait = Duration(minutes: 1);
    chats.thread = GroupThread(
      group: _group(),
      items: const [],
      retryAfter: wait,
    );
    final cubit = GroupThreadCubit(chats, kGroupId);
    await cubit.load();
    chats.refreshed = GroupThread(
      group: _group(),
      items: [textItem('m1', 'there it is')],
    );
    await tester.pump(wait - const Duration(seconds: 1));
    expect(chats.calls, isNot(contains('refresh')));
    await tester.pump(const Duration(seconds: 1));
    expect(cubit.state.thread!.items.single.text, 'there it is');
    // Settled: no more tries.
    await tester.pump(wait * 3);
    expect(chats.calls.where((c) => c == 'refresh'), hasLength(1));
    unawaited(cubit.close());
  });
}
