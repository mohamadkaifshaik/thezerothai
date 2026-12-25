import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_event.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_state.dart';
import 'package:dzeroth/features/location/data/location_repository.dart';
import 'package:dzeroth/features/location/domain/location_models.dart';
import 'package:dzeroth/features/location/presentation/area_picker_screen.dart';
import 'package:dzeroth/features/location/presentation/widgets/area_picture.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/helpers/dz_finders.dart';
import '../../../support/fakes/fake_location_repository.dart';
import '../../../support/helpers/geometry.dart';

class _MockAuth extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

/// What the page under the picker got: nothing yet, or its answer.
class _Answer {
  bool popped = false;
  AreaRef? area;
}

Future<_Answer> _open(
  WidgetTester tester,
  FakeLocationRepository repository, {
  double width = 390,
  double height = 844,
  double textScale = 1,
  AreaRef? chosen,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, height);
  addTearDown(tester.view.reset);
  final auth = _MockAuth();
  whenListen(
    auth,
    const Stream<AuthState>.empty(),
    initialState: const AuthState(status: AuthStatus.authenticated),
  );
  final answer = _Answer();
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (context, _) => Scaffold(
          body: TextButton(
            onPressed: () async {
              answer.area = await context.push<AreaRef>(
                '/area-picker',
                extra: chosen,
              );
              answer.popped = true;
            },
            child: const Text('open'),
          ),
        ),
      ),
      GoRoute(
        path: '/area-picker',
        pageBuilder: (_, state) => AreaPickerPage.of(state),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    RepositoryProvider<LocationRepository>.value(
      value: repository,
      child: BlocProvider<AuthBloc>.value(
        value: auth,
        child: MaterialApp.router(
          theme: buildAppTheme(brightness: Brightness.light),
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return answer;
}

Finder _button(String label) => find.widgetWithText(AppPillButton, label);

FakeLocationRepository _repository() => FakeLocationRepository()
  ..counts = {
    fakeCityBlr.id: const AreaPlans(plans: 40),
    fakeAreaOne.id: const AreaPlans(plans: 12),
    fakeAreaTwo.id: const AreaPlans.few(),
  };

void main() {
  test('the words for a number of plans', () {
    expect(const AreaPlans.few().label, 'A few plans');
    expect(const AreaPlans(plans: 5).label, '5 plans');
    expect(const AreaPlans(plans: 19).label, '19 plans');
    expect(const AreaPlans(plans: 20).label, 'About 20 plans');
  });

  for (final width in const <double>[390, 744, 1440]) {
    testWidgets('at ${width.toInt()}: areas under their city with their '
        'plans; a tap ticks one, the button answers with it', (tester) async {
      final answer = await _open(tester, _repository(), width: width);
      expect(find.text('All of Testville'), findsOneWidget);
      expect(find.text('About 40 plans'), findsOneWidget);
      expect(find.text('12 plans'), findsOneWidget);
      expect(find.text('A few plans'), findsOneWidget);
      expect(
        tester.widget<AppPillButton>(_button('Use this area')).onPressed,
        isNull,
      );

      await tester.tap(find.text('Beta Layout'));
      await tester.pumpAndSettle();
      expect(answer.popped, isFalse);
      expect(findDz(DzIcons.check), findsOneWidget);
      // The drawing confirms the choice where there is room for it.
      expect(
        find.byType(AreaPicture),
        width < 600 ? findsNothing : findsOneWidget,
      );

      await tester.tap(_button('Use Beta Layout'));
      await tester.pumpAndSettle();
      expect(answer.area, fakeAreaTwo);
    });
  }

  testWidgets('the area in use is ticked from the start', (tester) async {
    final handle = tester.ensureSemantics();
    final answer = await _open(tester, _repository(), chosen: fakeAreaOne);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Alpha Nagar, 12 plans')),
      isSemantics(isButton: true, isSelected: true, hasSelectedState: true),
    );
    await tester.tap(_button('Use Alpha Nagar'));
    await tester.pumpAndSettle();
    expect(answer.area, fakeAreaOne);
    handle.dispose();
  });

  testWidgets('a whole city says so on the button', (tester) async {
    final answer = await _open(tester, _repository());
    await tester.tap(find.text('All of Testville'));
    await tester.pumpAndSettle();
    await tester.tap(_button('Use all of Testville'));
    await tester.pumpAndSettle();
    expect(answer.area, fakeCityBlr);
  });

  testWidgets('no counts, or none that load: the areas alone', (tester) async {
    final repository = _repository()
      ..countsError = const NetworkException('offline');
    await _open(tester, repository);
    expect(find.text('Alpha Nagar'), findsOneWidget);
    expect(find.textContaining('plans'), findsNothing);
  });

  testWidgets('search narrows, by another name too; nothing found says so', (
    tester,
  ) async {
    await _open(tester, _repository());
    await tester.enterText(find.byType(TextField), 'bee');
    await tester.pumpAndSettle();
    expect(find.text('Beta Layout'), findsOneWidget);
    expect(find.text('Alpha Nagar'), findsNothing);

    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();
    expect(find.text('No areas match'), findsOneWidget);
  });

  testWidgets('wide: a dialog that Cancel, and a tap beside it, close with no '
      'answer', (tester) async {
    final answer = await _open(tester, _repository(), width: 1440, height: 900);
    final card = tester.getRect(
      find
          .descendant(of: find.byType(Dialog), matching: find.byType(Material))
          .first,
    );
    expect(card.size, const Size(760, 600));
    await tester.tap(find.text('Alpha Nagar'));
    await tester.pumpAndSettle();
    await tester.tap(_button('Cancel'));
    await tester.pumpAndSettle();
    expect(answer.popped, isTrue);
    expect(answer.area, isNull);
  });

  for (final width in const <double>[320, 600, 1024]) {
    testWidgets('text scale 2.0 at ${width.toInt()}: nothing overflows', (
      tester,
    ) async {
      await _open(
        tester,
        _repository(),
        width: width,
        textScale: 2,
        chosen: fakeAreaOne,
      );
      expectNoOverflow(tester);
    });
  }
}
