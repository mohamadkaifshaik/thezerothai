import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/messages/groups/domain/group_chats.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_cubits.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_info_screen.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../features/messages/groups/fake_group_chats.dart';
import '../support/fakes/scheduled_flags.dart';
import '../support/helpers/screen_golden.dart';
import '../support/helpers/screen_looks.dart';

// How a group's info page looks, and the question asked before leaving.

void main() {
  setUpAll(loadScreenFonts);

  Future<void> open(WidgetTester tester, ScreenLook look) async {
    tester.view.physicalSize = look.size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final chats = FakeGroupChats()
      ..thread = GroupThread(group: aGroup(), items: const []);
    final cubit = GroupThreadCubit(chats, kGroupId);
    addTearDown(cubit.close);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(brightness: look.brightness),
        home: BlocProvider<OnboardingBloc>.value(
          value: onboardingWithFlags(const {}),
          child: BlocProvider.value(
            value: cubit..load(),
            child: GroupInfoScreen(
              ownUserId: kOwnId,
              onBack: () {},
              onLeft: () {},
              pickPeople: (_, {exclude = const {}, max = 31}) async => null,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  pictureScreen('group_info', open);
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
