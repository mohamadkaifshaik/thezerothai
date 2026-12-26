import '../../../support/helpers/dz_finders.dart';

import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/features/messages/data/message_outbox.dart';
import 'package:dzeroth/features/messages/domain/e2ee/pipeline/encrypted_messaging.dart'
    show SendProblem, SendProgress, UnsentDiscard;
import 'package:dzeroth/features/messages/groups/domain/group_chats.dart';
import 'package:dzeroth/features/messages/groups/domain/group_crypto.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_cubits.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_thread_screen.dart';
import 'package:dzeroth/features/messages/presentation/e2ee/encryption_copy.dart';
import 'package:dzeroth/features/messages/presentation/widgets/outgoing_bubble.dart';
import 'package:dzeroth/features/messages/presentation/widgets/message_bubble.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_group_chats.dart';

// What a group thread shows of the messages that wait in the outbox, and the
// draft of its field.

void main() {
  late FakeGroupChats chats;
  final at = DateTime.now();

  setUp(() {
    chats = FakeGroupChats()
      ..queues = true
      ..thread = GroupThread(
        group: aGroup(encrypted: true),
        items: [textItem('m1', 'hi all', at: at)],
      );
  });

  GroupOutgoing waiting(
    String id,
    String text,
    SendProgress progress, [
    SendProblem problem = SendProblem.none,
  ]) => GroupOutgoing(
    localId: id,
    text: text,
    at: at,
    progress: progress,
    problem: problem,
  );

  void tell() => chats.outbox.add(GroupOutboxEvent(kGroupId));

  Future<GroupThreadCubit> pump(
    WidgetTester tester, {
    OutboxLease? drafts,
  }) async {
    final cubit = GroupThreadCubit(chats, kGroupId, drafts: drafts);
    addTearDown(cubit.close);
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

  testWidgets('a sent text leaves the field at once and shows as sending, '
      'waiting, then as any other message', (tester) async {
    final cubit = await pump(tester);
    chats.waiting = GroupQueue(
      messages: [waiting('l1', 'on my way', SendProgress.sending)],
    );
    await tester.enterText(find.byType(EditableText), 'on my way');
    await tester.pump();
    await tester.tap(find.byTooltip('Send message'));
    tell();
    await tester.pump();
    await tester.pump();
    expect(chats.calls, contains('send on my way'));
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).controller.text,
      isEmpty,
    );
    expect(find.text('on my way'), findsOneWidget);
    expect(find.text(kOutgoingSendingText), findsOneWidget);

    chats.waiting = GroupQueue(
      messages: [waiting('l1', 'on my way', SendProgress.waiting)],
    );
    tell();
    await tester.pump();
    await tester.pump();
    expect(find.text(kOutgoingWaitingText), findsOneWidget);

    chats.waiting = const GroupQueue();
    chats.outbox.add(
      GroupOutboxEvent(
        kGroupId,
        sent: textItem('m2', 'on my way', from: kOwnId, at: at).message,
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('on my way'), findsOneWidget);
    expect(find.byKey(MessageBubble.statusKey), findsNothing);
    expect(cubit.state.thread!.items, hasLength(2));
  });

  testWidgets('a refused one is tapped to send again, or discarded; both '
      'targets are 48 dp', (tester) async {
    chats.thread = chats.thread!.withQueue(
      GroupQueue(
        messages: [
          waiting(
            'l1',
            'too fast',
            SendProgress.notSent,
            SendProblem.retryable,
          ),
        ],
      ),
    );
    await pump(tester);
    expect(find.text(kOutgoingNotSentText), findsOneWidget);
    await tester.tap(find.text('too fast'));
    await tester.pump();
    expect(chats.calls, contains('retry l1'));
    final discard = find.widgetWithText(AppPillButton, kUnsentDiscardAction);
    expect(tester.getSize(discard).height, greaterThanOrEqualTo(48));
    final bubble = find.ancestor(
      of: find.text('too fast'),
      matching: find.byType(InkWell),
    );
    expect(tester.getSize(bubble.first).height, greaterThanOrEqualTo(48));
    chats.discard = UnsentDiscard.held;
    await tester.tap(discard);
    await tester.pump();
    expect(chats.calls, contains('discard l1'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text(unsentDiscardText(UnsentDiscard.held)!), findsOneWidget);
  });

  testWidgets('a message set aside: the owner\'s words and Delete', (
    tester,
  ) async {
    chats.thread = chats.thread!.withQueue(
      const GroupQueue(unreadable: [(handle: 'unreadable-0', aside: true)]),
    );
    await pump(tester);
    expect(
      find.text("One message couldn't be sent from this device."),
      findsOneWidget,
    );
    await tester.tap(find.text(kUnsentUnreadableDeleteAction));
    await tester.pump();
    expect(chats.calls, contains('deleteUnreadable unreadable-0'));
  });

  testWidgets('the field keeps its draft, takes one the vault brings back, '
      'and gets it back after an edit', (tester) async {
    final outbox = MessageOutbox();
    await pump(tester, drafts: outbox.lease());
    String field() =>
        tester.widget<EditableText>(find.byType(EditableText)).controller.text;
    outbox.restore({
      'grp:$kGroupId': const StoredComposer(draft: 'from last time'),
    });
    await tester.pump();
    expect(field(), 'from last time');
    await tester.enterText(find.byType(EditableText), 'and more');
    expect(outbox.draftOf('grp:$kGroupId'), 'and more');

    chats.thread = GroupThread(
      group: aGroup(encrypted: true),
      items: [textItem('m9', 'my own', from: kOwnId, at: at)],
    );
    await tester.pumpWidget(const SizedBox());
    await pump(tester, drafts: outbox.lease());
    expect(field(), 'and more');
    await tester.longPress(find.text('my own'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    expect(field(), 'my own');
    expect(outbox.draftOf('grp:$kGroupId'), 'and more');
    await tester.tap(findDz(DzIcons.close));
    await tester.pump();
    expect(field(), 'and more');
  });
}
