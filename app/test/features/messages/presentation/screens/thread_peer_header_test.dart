import 'package:dzeroth/core/icons/dz_icon.dart';
import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/messages/presentation/thread_screen.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/shared/widgets/user/verified_badge.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/helpers/dz_finders.dart';
import '../../../../support/rigs/theme_harness.dart';

/// The tick after the peer's name in the thread header (and the draft
/// thread's): person for `subscriptionVerified`, brand for `verified` (brand
/// wins), spoken once in the header's label.
void main() {
  common.AuthorSnapshot peer({
    bool brand = false,
    bool subscriber = false,
    String name = 'Peer a',
  }) => common.AuthorSnapshot(
    userId: 'u-a',
    handle: 'peera',
    displayName: name,
    verified: brand,
    subscriptionVerified: subscriber,
  );

  /// The header as an app bar title, inside a router with the peer's
  /// profile page.
  Future<void> pumpHeader(
    WidgetTester tester,
    ThreadPeerHeader header, {
    MatrixEnv env = const MatrixEnv(
      brightness: Brightness.light,
      size: Size(360, 800),
      textScale: 1,
    ),
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = env.size;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => Scaffold(
            appBar: AppBar(
              title: header,
              actions: const [DzIcon(DzIcons.info)],
            ),
          ),
        ),
        GoRoute(
          path: AppRouter.profilePath('peera'),
          builder: (context, state) =>
              const Scaffold(body: Text('profile peera')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(
          size: env.size,
          textScaler: TextScaler.linear(env.textScale),
        ),
        child: MaterialApp.router(
          theme: buildAppTheme(brightness: env.brightness),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final encrypted in [false, true]) {
    for (final (brand, subscriber, kind) in const [
      (false, true, VerifiedKind.plus),
      (true, false, VerifiedKind.brand),
      (true, true, VerifiedKind.brand),
      (false, false, null),
    ]) {
      testWidgets('encrypted=$encrypted verified=$brand '
          'subscriptionVerified=$subscriber shows ${kind?.name ?? 'no tick'}', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        await pumpHeader(
          tester,
          ThreadPeerHeader(
            peer: peer(brand: brand, subscriber: subscriber),
            encrypted: encrypted,
          ),
        );
        final badges = find.byType(VerifiedBadge);
        expect(badges, kind == null ? findsNothing : findsOneWidget);
        if (kind != null) {
          expect(tester.widget<VerifiedBadge>(badges).kind, kind);
        }
        final second = encrypted ? 'End-to-end encrypted' : '@peera';
        expect(
          tester.getSemantics(find.byType(ThreadPeerHeader)).label,
          kind == null
              ? 'Peer a, $second, View profile'
              : 'Peer a, ${kind.label}, $second, View profile',
        );
        expect(
          find.bySemanticsLabel(RegExp('Verified brand|Plus subscriber')),
          kind == null ? findsNothing : findsOneWidget,
        );
        handle.dispose();
      });
    }
  }

  for (final encrypted in [false, true]) {
    forEachThemeAndWidth('encrypted=$encrypted: a long name with the tick '
        'gives way, the tick stays, nothing overflows', (tester, env) async {
      const long = 'A very long display name that cannot possibly fit here';
      await pumpHeader(
        tester,
        ThreadPeerHeader(
          peer: peer(subscriber: true, name: long),
          encrypted: encrypted,
        ),
        env: env,
      );
      expect(tester.takeException(), isNull);
      final tick = tester.getRect(find.byType(VerifiedBadge));
      final name = tester.getRect(find.text(long));
      final info = tester.getRect(findDz(DzIcons.info));
      expect(tick.left, greaterThanOrEqualTo(name.right));
      expect(tick.right, lessThanOrEqualTo(info.left));
    }, textScales: kMatrixTextScalesLarge);
  }

  testWidgets('the tick keeps the header at its height', (tester) async {
    await pumpHeader(tester, ThreadPeerHeader(peer: peer()));
    final plain = tester.getSize(find.byType(ThreadPeerHeader)).height;
    await pumpHeader(tester, ThreadPeerHeader(peer: peer(brand: true)));
    expect(find.byType(VerifiedBadge), findsOneWidget);
    expect(tester.getSize(find.byType(ThreadPeerHeader)).height, plain);
  });

  testWidgets('a tap on the tick opens its sheet; elsewhere the header still '
      'opens the profile', (tester) async {
    await pumpHeader(tester, ThreadPeerHeader(peer: peer(brand: true)));

    await tester.tap(find.byType(VerifiedBadge));
    await tester.pumpAndSettle();
    expect(find.byType(VerifiedSheet), findsOneWidget);
    expect(find.text('profile peera'), findsNothing);

    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.byType(VerifiedSheet), findsNothing);

    await tester.tap(find.text('@peera'));
    await tester.pumpAndSettle();
    expect(find.text('profile peera'), findsOneWidget);
  });
}
