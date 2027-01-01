import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/widgets/shell/app_shell_scope.dart';
import 'package:dzeroth/core/widgets/shell/app_top_bar.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/shared/widgets/primitives/buttons/app_icon_button.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_avatar.dart';
import 'package:dzeroth/shared/widgets/primitives/display/dz_mark.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/helpers/geometry.dart';
import '../../../support/rigs/theme_harness.dart';

class _MockOnboardingBloc extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

const _phone = Size(390, 844);
const _wide = Size(1024, 768);

Future<void> _pump(
  WidgetTester tester,
  AppTopBar bar, {
  Size size = _phone,
  double textScale = 1,
  Brightness brightness = Brightness.light,
  VoidCallback? openDrawer,
  int pending = 0,
}) {
  final onboarding = _MockOnboardingBloc();
  whenListen(
    onboarding,
    const Stream<OnboardingState>.empty(),
    initialState: OnboardingState(
      status: OnboardingStatus.ready,
      enabledFeatures: const {'graph'},
      pendingFollowRequestCount: pending,
      profile: identity.Profile(
        userId: 'u1',
        handle: 'alice',
        isPrivate: pending > 0,
      ),
    ),
  );
  final page = CustomScrollView(slivers: [bar]);
  return pumpThemed(
    tester,
    BlocProvider<OnboardingBloc>.value(
      value: onboarding,
      child: openDrawer == null
          ? page
          : AppShellScope(openDrawer: openDrawer, child: page),
    ),
    size: size,
    textScale: textScale,
    brightness: brightness,
  );
}

AppIconButton _action(String tooltip) =>
    AppIconButton(icon: DzIcons.search, tooltip: tooltip, onPressed: () {});

double _height(WidgetTester tester) =>
    tester.getSize(find.byType(AppBar)).height;

void main() {
  for (final (size, row, start, end) in [
    (_phone, 60.0, 16.0, 8.0),
    (_wide, 68.0, 20.0, 12.0),
  ]) {
    final w = '${size.width.toInt()} dp';

    testWidgets('$w: a $row dp row over a hairline; the title $start in, the '
        'actions 4 apart and $end from the edge', (tester) async {
      await _pump(
        tester,
        AppTopBar(title: 'Plans', actions: [_action('One'), _action('Two')]),
        size: size,
      );
      expect(_height(tester), row + 1);
      expect(tester.getRect(find.text('Plans')).left, start);
      final style =
          tester.widget<Text>(find.text('Plans')).style ??
          DefaultTextStyle.of(tester.element(find.text('Plans'))).style;
      expect((style.fontSize, style.fontWeight), (22, FontWeight.w800));
      final one = tester.getRect(find.byTooltip('One'));
      final two = tester.getRect(find.byTooltip('Two'));
      expect(two.left - one.right, 4);
      expect(size.width - two.right, end);
      expect(one.size, const Size.square(44));
      // The account picture needs the phone shell's drawer.
      expect(find.byType(AppAvatar), findsNothing);
    });

    testWidgets('$w: Back stands before the title', (tester) async {
      var back = 0;
      await _pump(
        tester,
        AppTopBar(title: 'Plans', onBack: () => back++),
        size: size,
      );
      final button = tester.getRect(find.byTooltip('Back'));
      expect(button.left, start == 16 ? 4 : 8);
      expect(tester.getRect(find.text('Plans')).left - button.right, 4);
      await tester.tap(find.byTooltip('Back'));
      expect(back, 1);
    });
  }

  testWidgets('a tab bar rides under the row and has the only hairline', (
    tester,
  ) async {
    await _pump(
      tester,
      const AppTopBar(
        title: 'Plans',
        bottom: SizedBox(height: 49, child: Text('tabs')),
        bottomHeight: 49,
      ),
    );
    expect(_height(tester), 60 + 49);
    await _pump(tester, const AppTopBar(title: 'Plans', divider: false));
    expect(_height(tester), 60);
  });

  testWidgets('a search field fills the row', (tester) async {
    await _pump(
      tester,
      const AppTopBar.search(
        search: SizedBox(key: Key('field'), height: 48),
        searchHeight: 44,
      ),
    );
    final field = tester.getRect(find.byKey(const Key('field')));
    expect((field.left, field.right), (16, 390 - 12));
    expect(_height(tester), 60 + 1);
  });

  group('Home on a phone', () {
    const brand = AppTopBar.brand(title: 'Posts');

    testWidgets('the account picture starts the row and opens the drawer; the '
        'wordmark follows', (tester) async {
      final handle = tester.ensureSemantics();
      var opened = 0;
      await _pump(tester, brand, openDrawer: () => opened++);
      final avatar = tester.getRect(find.byType(AppAvatar));
      expect(avatar, const Rect.fromLTWH(16, 13, 34, 34));
      expect(
        tester.getRect(find.text('DZEROTH')).left,
        greaterThan(avatar.right),
      );
      expect(find.byType(DzLogo), findsNothing);
      expect(find.byKey(const ValueKey('account-menu-mark')), findsOneWidget);
      expect(find.byKey(const ValueKey('account-menu-waiting')), findsNothing);
      final button = find.bySemanticsLabel('Open account menu');
      expect(
        tester.getSemantics(button),
        isSemantics(isButton: true, hasTapAction: true),
      );
      expectMinTarget(tester, find.byType(AppAvatarButton));
      await tester.tap(find.byType(AppAvatarButton));
      expect(opened, 1);
      // The page's name, not the brand's, is its heading.
      expect(
        tester.getSemantics(find.bySemanticsLabel('Posts')),
        isSemantics(isHeader: true),
      );
      handle.dispose();
    });

    testWidgets('a waiting follow request shows as a dot and is spoken', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, brand, openDrawer: () {}, pending: 2);
      expect(
        find.byKey(const ValueKey('account-menu-waiting')),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Open account menu, follow requests waiting'),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('outside the shell the logo stands in its place', (
      tester,
    ) async {
      await _pump(tester, brand);
      expect(find.byType(AppAvatarButton), findsNothing);
      expect(
        tester.getRect(find.byType(DzLogo)),
        const Rect.fromLTWH(16, 14, 32, 32),
      );
      expect(tester.getRect(find.text('DZEROTH')).left, 16 + 32 + 10);
    });
  });

  testWidgets('in the phone shell every main page starts with the account '
      'picture, unless it has Back or someone searches', (tester) async {
    const field = SizedBox(key: Key('field'), height: 48);
    for (final (bar, shown) in [
      (const AppTopBar(title: 'Plans'), true),
      (const AppTopBar.search(search: field, searchHeight: 44), true),
      (
        const AppTopBar.search(search: field, searchHeight: 44, menu: false),
        false,
      ),
      (AppTopBar(title: 'Rankings', onBack: () {}), false),
    ]) {
      await _pump(tester, bar, openDrawer: () {});
      expect(
        find.byType(AppAvatarButton),
        shown ? findsOneWidget : findsNothing,
      );
      if (!shown) continue;
      final avatar = tester.getRect(find.byType(AppAvatar));
      expect(avatar.left, 16);
      final next = bar.title == null
          ? find.byKey(const Key('field'))
          : find.text('Plans');
      expect(tester.getRect(next).left, greaterThan(avatar.right));
    }
  });

  testWidgets('a large text size grows the row; a long title is drawn '
      'smaller, never cut', (tester) async {
    await _pump(
      tester,
      AppTopBar(
        title: 'Notifications',
        actions: [_action('One'), _action('Two')],
      ),
      size: const Size(320, 640),
      textScale: 2,
    );
    expect(tester.takeException(), isNull);
    expect(_height(tester), greaterThan(61));
    expect(
      find.ancestor(
        of: find.text('Notifications'),
        matching: find.byType(FittedBox),
      ),
      findsOneWidget,
    );
  });

  forEachThemeAndWidth('nothing overflows', (tester, env) async {
    for (final bar in [
      AppTopBar(title: 'Notifications', actions: [_action('One')]),
      const AppTopBar.brand(title: 'Posts'),
    ]) {
      await _pump(
        tester,
        bar,
        size: env.size,
        textScale: env.textScale,
        brightness: env.brightness,
        openDrawer: () {},
      );
      expectNoOverflow(tester);
      expect(
        tester.widget<AppBar>(find.byType(AppBar)).backgroundColor,
        buildAppTheme(brightness: env.brightness).colorScheme.surface,
      );
    }
  });
}
