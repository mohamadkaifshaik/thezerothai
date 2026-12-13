import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/widgets/layout/responsive_scaffold.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('Batch 5 & 6 shell/router regressions', () {
    testWidgets(
      'M-9: ResponsiveScaffold preserves body state across 600dp and 1200dp breakpoints',
      (tester) async {
        final widthNotifier = ValueNotifier<double>(400);
        addTearDown(widthNotifier.dispose);

        final destinations = const [
          AppNavDestination(
            icon: Icons.home_outlined,
            selectedIcon: Icons.home,
            label: 'Home',
          ),
          AppNavDestination(
            icon: Icons.search_outlined,
            selectedIcon: Icons.search,
            label: 'Explore',
          ),
        ];

        await tester.pumpWidget(
          MaterialApp(
            theme: appLightTheme,
            home: ValueListenableBuilder<double>(
              valueListenable: widthNotifier,
              builder: (context, width, _) => MediaQuery(
                data: MediaQueryData(size: Size(width, 800)),
                child: SizedBox(
                  width: width,
                  height: 800,
                  child: ResponsiveScaffold(
                    destinations: destinations,
                    selectedIndex: 0,
                    onDestinationSelected: (_) {},
                    body: const _StatefulCounterProbe(),
                  ),
                ),
              ),
            ),
          ),
        );

        expect(find.text('count=0'), findsOneWidget);
        await tester.tap(find.text('inc'));
        await tester.pump();
        expect(find.text('count=1'), findsOneWidget);

        // Cross into tablet (800dp)
        widthNotifier.value = 800;
        await tester.pump();
        expect(find.text('count=1'), findsOneWidget);

        // Cross into desktop (1280dp)
        widthNotifier.value = 1280;
        await tester.pump();
        expect(find.text('count=1'), findsOneWidget);

        // Cross back into phone (400dp)
        widthNotifier.value = 400;
        await tester.pump();
        expect(find.text('count=1'), findsOneWidget);
      },
    );

    testWidgets(
      'H-9: StatefulShellRoute.indexedStack preserves branch state across tab switches and resets on sign-out',
      (tester) async {
        final router = GoRouter(
          initialLocation: '/home',
          routes: [
            GoRoute(
              path: '/welcome',
              builder: (_, _) => const Scaffold(body: Text('Welcome')),
            ),
            StatefulShellRoute.indexedStack(
              builder: (context, state, shell) => Scaffold(
                body: shell,
                bottomNavigationBar: BottomNavigationBar(
                  currentIndex: shell.currentIndex,
                  onTap: (i) => shell.goBranch(i),
                  items: const [
                    BottomNavigationBarItem(
                      icon: Icon(Icons.home),
                      label: 'Home',
                    ),
                    BottomNavigationBarItem(
                      icon: Icon(Icons.explore),
                      label: 'Explore',
                    ),
                  ],
                ),
              ),
              branches: [
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: '/home',
                      builder: (_, _) => const _StatefulCounterProbe(),
                    ),
                  ],
                ),
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: '/explore',
                      builder: (_, _) => const Center(child: Text('Explore')),
                    ),
                  ],
                ),
              ],
            ),
          ],
        );
        addTearDown(router.dispose);

        await tester.pumpWidget(
          MaterialApp.router(theme: appLightTheme, routerConfig: router),
        );
        await tester.pumpAndSettle();

        expect(find.text('count=0'), findsOneWidget);
        await tester.tap(find.text('inc'));
        await tester.pump();
        expect(find.text('count=1'), findsOneWidget);

        // Switch to Explore branch
        await tester.tap(find.text('Explore'));
        await tester.pumpAndSettle();
        expect(find.text('Explore'), findsWidgets);

        // Switch back to Home branch — state must be preserved!
        await tester.tap(find.text('Home'));
        await tester.pumpAndSettle();
        expect(find.text('count=1'), findsOneWidget);

        // Sign-out navigates outside the shell -> disposes branches
        router.go('/welcome');
        await tester.pumpAndSettle();
        expect(find.text('Welcome'), findsOneWidget);

        // Sign back in -> fresh state (no leak across accounts)
        router.go('/home');
        await tester.pumpAndSettle();
        expect(find.text('count=0'), findsOneWidget);
      },
    );
  });
}

class _StatefulCounterProbe extends StatefulWidget {
  const _StatefulCounterProbe();

  @override
  State<_StatefulCounterProbe> createState() => _StatefulCounterProbeState();
}

class _StatefulCounterProbeState extends State<_StatefulCounterProbe> {
  int _count = 0;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text('count=$_count'),
      TextButton(
        onPressed: () => setState(() => _count++),
        child: const Text('inc'),
      ),
    ],
  );
}
