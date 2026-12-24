import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/beacons/data/beacons_repository.dart';
import 'package:dzeroth/features/messages/groups/domain/group_chats.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_cubits.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_info_screen.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_thread_screen.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../features/messages/groups/fake_group_chats.dart';
import '../support/fakes/fake_beacons_server.dart';
import '../support/fakes/scheduled_flags.dart';
import '../support/fixtures/beacons_fixtures.dart';
import '../support/helpers/screen_golden.dart';
import '../support/helpers/screen_looks.dart';

// How a group chat and its info page look, and the question before leaving.

void main() {
  setUpAll(loadScreenFonts);

  // Fixed days: a picture must not change with the calendar.
  final plan = beaconView(
    title: 'Doubles, all levels',
    venue: 'Koramangala Indoor Courts',
    startAt: DateTime(2099, 12, 26, 7),
    accepted: 2,
  );
  pb.Group doubles() => aGroup(name: 'Doubles, Saturday', encrypted: true)
    ..beaconId = plan.beacon.beaconId
    ..members[0].user.displayName = 'Ira Menon'
    ..members[1].user.displayName = 'Vikram Shetty'
    ..members[2].user.displayName = 'Venkatanarasimharajuvaripeta Subramaniam';

  Future<void> open(
    WidgetTester tester,
    ScreenLook look, {
    pb.Group? group,
    Widget? page,
    List<GroupThreadItem> items = const [],
  }) async {
    tester.view.physicalSize = look.size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final chats = FakeGroupChats()
      ..thread = GroupThread(group: group ?? doubles(), items: items);
    final cubit = GroupThreadCubit(chats, kGroupId);
    addTearDown(cubit.close);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(brightness: look.brightness),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(look.textScale)),
          child: child!,
        ),
        home: MultiRepositoryProvider(
          providers: [
            BlocProvider<OnboardingBloc>.value(
              value: onboardingWithFlags(const {'beacons'}),
            ),
            RepositoryProvider<BeaconsRepository>.value(
              value: FakeBeaconsServer()..public.add(plan),
            ),
            BlocProvider<GroupThreadCubit>.value(value: cubit..load()),
          ],
          child:
              page ??
              GroupInfoScreen(
                ownUserId: kOwnId,
                onBack: () {},
                onLeft: () {},
                pickPeople: (_, {exclude = const {}, max = 31}) async => null,
                pickPlan: (_) async => null,
              ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  pictureScreen('group_info', open, looks: [...kScreenLooks, kPhoneLargeText]);
  pictureScreen('group_chat', (tester, look) async {
    final day = DateTime(2024, 3, 5, 9);
    await open(
      tester,
      look,
      items: [
        textItem('m1', 'Morning all', from: 'u-sam', at: day),
        textItem(
          'm2',
          'Court 3 is ours at seven. Be there ten minutes early, they give '
          'it away otherwise.',
          from: 'u-sam',
          at: day,
        ),
        textItem('m3', 'I can pick someone up from Indiranagar', at: day),
        textItem('m4', 'Me please, thanks!', from: kOwnId, at: day),
      ],
      page: GroupThreadScreen(
        ownUserId: kOwnId,
        onOpenInfo: () {},
        onBack: () {},
        onSearch: () {},
        now: () => DateTime(2024, 3, 5, 10),
      ),
    );
  }, looks: [...kScreenLooks, kPhoneLargeText]);
  pictureScreen('group_leave', (tester, look) async {
    await open(tester, look);
    final leave = find.text('Leave group');
    await tester.scrollUntilVisible(
      leave,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(leave);
    await tester.pumpAndSettle();
    await tester.tap(leave);
    await tester.pumpAndSettle();
    expect(find.text('Leave group?'), findsOneWidget);
  }, looks: kOverlayLooks);
}
