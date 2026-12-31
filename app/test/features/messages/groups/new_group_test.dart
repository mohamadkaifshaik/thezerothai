import 'dart:async';

import 'package:dzeroth/features/messages/domain/people_source.dart';
import 'package:dzeroth/features/messages/groups/domain/group_crypto.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_copy.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_member_picker.dart';
import 'package:dzeroth/features/messages/groups/presentation/new_group_screen.dart';
import 'package:dzeroth/gen/dzeroth/beacons/v1/beacons.pb.dart' as beacons;
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_seats.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/fakes/fake_people_source.dart';
import '../../../support/fixtures/beacons_fixtures.dart';
import 'fake_group_chats.dart';

graph.UserListItem _person(String name) => graph.UserListItem(
  user: common.AuthorSnapshot(
    userId: 'u-${name.toLowerCase()}',
    handle: name.toLowerCase(),
    displayName: name,
  ),
);

/// Pages of one person each, and a search that finds who no page showed.
class _Paged implements PeopleSource {
  bool fails = false;
  final searches = <String>[];

  @override
  Future<PeoplePage> page({
    required int pageSize,
    required String pageToken,
  }) async {
    if (fails) throw StateError('offline');
    return PeoplePage(
      items: [for (var i = 0; i < 30; i++) _person('Page$i')],
      nextPageToken: 'more',
    );
  }

  @override
  bool get searchesRemotely => true;

  @override
  Future<List<graph.UserListItem>> search(String query) async {
    searches.add(query);
    return [_person('Zara')];
  }
}

/// Making a group waits for [hold].
class _Slow extends FakeGroupChats {
  _Slow(this.hold);

  final Completer<void> hold;

  @override
  Future<pb.Group> create({
    required String name,
    required List<String> memberIds,
    String beaconId = '',
  }) async {
    await hold.future;
    return super.create(name: name, memberIds: memberIds, beaconId: beaconId);
  }
}

void main() {
  late FakeGroupChats chats;
  setUp(() => chats = FakeGroupChats());
  final people = [_person('Ada'), _person('Sam')];

  Future<List<pb.Group>> pumpNew(
    WidgetTester tester, {
    PeopleSource? source,
    PickPlan? pickPlan,
    double textScale = 1,
  }) async {
    final created = <pb.Group>[];
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: NewGroupScreen(
          chats: chats,
          people: source ?? FakePeopleSource(people: people),
          own: common.AuthorSnapshot(displayName: 'Me'),
          pickPlan: pickPlan,
          onCreated: created.add,
          onCancel: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    return created;
  }

  final name = find.byType(TextField).first;
  final search = find.byType(TextField).last;
  AppPillButton create(WidgetTester tester) => tester.widget<AppPillButton>(
    find.widgetWithText(AppPillButton, 'Create'),
  );
  AppSeats seats(WidgetTester tester) =>
      tester.widget<AppSeats>(find.byType(AppSeats));

  testWidgets('people take their seats; Create needs a name and one person', (
    tester,
  ) async {
    final created = await pumpNew(tester);
    expect(find.text('1 person so far'), findsOneWidget);
    expect((seats(tester).total, seats(tester).taken), (8, 1));
    expect(create(tester).onPressed, isNull);

    await tester.enterText(name, 'Trip');
    await tester.pump();
    expect(create(tester).onPressed, isNull);

    await tester.tap(find.text('Ada'));
    await tester.pump();
    await tester.tap(find.text('Sam'));
    await tester.pump();
    expect(find.text('3 people so far'), findsOneWidget);
    expect(seats(tester).faces.map((f) => f.name), ['Me', 'Ada', 'Sam']);

    // A second tap gives the seat back.
    await tester.tap(find.text('Ada'));
    await tester.pump();
    expect(seats(tester).taken, 2);

    await tester.tap(find.text('Create'));
    // The spinner stays until the route is replaced: no settle.
    await tester.pump();
    await tester.pump();
    expect(chats.calls, ['create Trip u-sam']);
    expect(created.single.name, 'Trip');
  });

  testWidgets('Back does not leave while the group is being created', (
    tester,
  ) async {
    final hold = Completer<void>();
    chats = _Slow(hold);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => NewGroupScreen(
                  chats: chats,
                  people: FakePeopleSource(people: people),
                  onCreated: (_) {},
                  onCancel: () {},
                ),
              ),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    );
    Future<void> frames() async {
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.enterText(name, 'Trip');
    await tester.tap(find.text('Ada'));
    await tester.pump();
    await tester.tap(find.text('Create'));
    await tester.pump();
    await tester.binding.handlePopRoute();
    await frames();
    expect(find.byType(NewGroupScreen), findsOneWidget);

    // Nothing holds it once the group could not be made.
    hold.completeError(StateError('offline'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(NewGroupScreen), findsNothing);
  });

  testWidgets('a person is one check for a screen reader', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpNew(tester);
    final ada = find.bySemanticsLabel(RegExp('^Ada'));
    expect(
      tester.getSemantics(ada),
      isSemantics(hasCheckedState: true, isChecked: false, hasTapAction: true),
    );
    await tester.tap(find.text('Ada'));
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(ada),
      isSemantics(hasCheckedState: true, isChecked: true),
    );
    handle.dispose();
  });

  testWidgets('the search keeps who was chosen, and asks the server for '
      'people not loaded', (tester) async {
    final source = _Paged();
    await pumpNew(tester, source: source);
    await tester.enterText(search, 'z');
    await tester.pumpAndSettle();
    expect(source.searches, isEmpty);
    expect(find.text('No one you follow matches'), findsOneWidget);
    await tester.enterText(search, 'zar');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(source.searches, ['zar']);
    await tester.tap(find.text('Zara'));
    await tester.pump();
    await tester.enterText(search, '');
    await tester.pumpAndSettle();
    expect(seats(tester).faces.last.name, 'Zara');
    expect(find.text('Page0'), findsOneWidget);
  });

  testWidgets('people that cannot be loaded: said, with Try again', (
    tester,
  ) async {
    final source = _Paged()..fails = true;
    await pumpNew(tester, source: source);
    expect(find.text("Couldn't load people. Try again."), findsOneWidget);
    source.fails = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Page0'), findsOneWidget);
  });

  testWidgets('the plan it is for: chosen, taken off, sent', (tester) async {
    final plan = beaconView(
      id: '1234567890123456789',
      title: 'Doubles',
      startAt: DateTime.now().add(const Duration(days: 1)),
    );
    beacons.BeaconView? answer;
    await pumpNew(tester, pickPlan: (_) async => answer);
    Future<void> menu(String row) async {
      await tester.tap(find.byTooltip('More options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(row));
      await tester.pumpAndSettle();
    }

    await menu(kGroupChoosePlan);
    expect(find.text('Doubles'), findsNothing);

    answer = plan;
    await menu(kGroupChoosePlan);
    expect(find.text('Doubles'), findsOneWidget);
    await menu(kGroupPlanOff);
    expect(find.text('Doubles'), findsNothing);

    await menu(kGroupChoosePlan);
    await tester.enterText(name, 'Trip');
    await tester.tap(find.text('Ada'));
    await tester.pump();
    await tester.tap(find.text('Create'));
    await tester.pump();
    expect(chats.calls, ['create Trip u-ada plan 1234567890123456789']);
  });

  testWidgets('plans off: no plan is asked for', (tester) async {
    await pumpNew(tester);
    expect(find.byTooltip('More options'), findsNothing);
  });

  testWidgets('an encrypted group says nothing of it', (tester) async {
    chats.encrypts = true;
    await pumpNew(tester);
    expect(find.text(kGroupPlainNote), findsNothing);
  });

  testWidgets('plaintext note when this device cannot encrypt', (tester) async {
    await pumpNew(tester);
    expect(find.text(kGroupPlainNote), findsOneWidget);
  });

  testWidgets('e2ee_required without encryption: note and no Create', (
    tester,
  ) async {
    chats.blocksCreate = true;
    await pumpNew(tester);
    expect(find.text(kGroupCreateNeedsEncryption), findsOneWidget);
    expect(find.text(kGroupPlainNote), findsNothing);
    await tester.enterText(name, 'Trip');
    await tester.tap(find.text('Ada'));
    await tester.pumpAndSettle();
    expect(create(tester).onPressed, isNull);
    expect(chats.calls, isEmpty);
  });

  testWidgets('a refused create shows the error and allows a retry', (
    tester,
  ) async {
    const refusal = GroupCryptoException(
      GroupCryptoFailure.memberHasNoDevice,
      'u-ada',
    );
    chats.failNext = refusal;
    final created = await pumpNew(tester);
    await tester.enterText(name, 'Trip');
    await tester.tap(find.text('Ada'));
    await tester.pump();
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();
    expect(created, isEmpty);
    expect(find.text(groupErrorMessage(refusal)), findsOneWidget);
    expect(create(tester).onPressed, isNotNull);
  });

  testWidgets('add people to a group: a full group takes no more', (
    tester,
  ) async {
    List<String>? answer;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => answer = await Navigator.push(
              context,
              MaterialPageRoute<List<String>>(
                builder: (_) => GroupMemberPicker(
                  source: FakePeopleSource(
                    people: [...people, _person('Taken')],
                  ),
                  exclude: const {'u-taken'},
                  max: 1,
                ),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Taken'), findsNothing);
    await tester.tap(find.text('Ada'));
    await tester.pumpAndSettle();
    expect(find.text('A group can have up to 2 people.'), findsOneWidget);
    await tester.tap(find.text('Sam'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add (1)'));
    await tester.pumpAndSettle();
    expect(answer, ['u-ada']);
  });

  for (final size in const [Size(320, 640), Size(480, 640)]) {
    testWidgets('${size.width.toInt()} at twice the text: it all fits', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpNew(tester, textScale: 2, pickPlan: (_) async => null);
      expect(tester.takeException(), isNull);
    });
  }
}
