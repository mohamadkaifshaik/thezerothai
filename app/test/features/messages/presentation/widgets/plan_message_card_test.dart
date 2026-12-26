import 'package:dzeroth/features/beacons/data/beacons_repository.dart';
import 'package:dzeroth/features/beacons/presentation/bloc/plans_session.dart';
import 'package:dzeroth/features/messages/presentation/widgets/message_bubble.dart';
import 'package:dzeroth/features/messages/presentation/widgets/plan_message_card.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_seats.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/fakes/fake_beacons_server.dart';
import '../../../../support/fakes/scheduled_flags.dart';
import '../../../../support/fixtures/beacons_fixtures.dart';
import '../../../../support/fixtures/messaging_fixtures.dart';

/// A plan shared by its link in a chat.
void main() {
  late FakeBeaconsServer server;
  late PlansSession plans;
  const link = 'https://dzeroth.com/plans/$kBeaconIdA';

  setUp(() {
    server = FakeBeaconsServer()
      ..public.add(
        beaconView(
          title: 'Doubles, all levels',
          startAt: DateTime.now().add(const Duration(days: 2)),
          accepted: 2,
        ),
      );
    plans = PlansSession(repository: server);
    addTearDown(plans.dispose);
  });

  Future<void> pump(
    WidgetTester tester,
    List<String> texts, {
    bool links = true,
    bool own = false,
    Set<String> flags = const {'beacons'},
  }) async {
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => Scaffold(
            body: ListView(
              children: [
                for (final (i, text) in texts.indexed)
                  MessageBubble(
                    message: msg(i + 1, text: text, fromSelf: own),
                    peerName: 'Sam',
                    now: kMsgBase,
                    firstOfGroup: true,
                    lastOfGroup: true,
                    linksEnabled: links,
                    onOpenLink: (_) {},
                  ),
              ],
            ),
          ),
        ),
        GoRoute(
          path: '/plans/:id',
          builder: (_, state) => Text('plan ${state.pathParameters['id']}'),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          BlocProvider<OnboardingBloc>.value(value: onboardingWithFlags(flags)),
          RepositoryProvider<BeaconsRepository>.value(value: server),
          RepositoryProvider<PlansSession>.value(value: plans),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
  }

  int asked() => server.calls.where((c) => c == 'get').length;

  testWidgets('the card in place of the link, with its seats; a tap opens it', (
    tester,
  ) async {
    await pump(tester, [link]);
    expect(find.text('Doubles, all levels'), findsOneWidget);
    expect(find.byType(AppSeats), findsOneWidget);
    expect(find.textContaining('dzeroth.com'), findsNothing);
    await tester.tap(find.text('Doubles, all levels'));
    await tester.pumpAndSettle();
    expect(find.text('plan $kBeaconIdA'), findsOneWidget);
  });

  testWidgets('the words with it stay', (tester) async {
    await pump(tester, ['Join us? $link'], own: true);
    final words = find.text('Join us?', findRichText: true);
    final card = find.byType(PlanMessageCard);
    expect(words, findsOneWidget);
    expect(find.text('Doubles, all levels'), findsOneWidget);
    // The card stands under the bubble of the words, not in it.
    final bubble = find.byWidgetPredicate(
      (w) => '${w.key}'.contains('bubble-'),
    );
    expect(find.descendant(of: bubble, matching: words), findsOneWidget);
    expect(find.descendant(of: bubble, matching: card), findsNothing);
    expect(
      tester.getTopLeft(card).dy,
      greaterThan(tester.getBottomLeft(words).dy),
    );
  });

  testWidgets('one plan in several messages is asked for once', (tester) async {
    await pump(tester, [link, 'Again: $link', link]);
    expect(find.text('Doubles, all levels'), findsNWidgets(3));
    expect(asked(), 1);
  });

  testWidgets('a plan this person may not see says so', (tester) async {
    server.public.clear();
    await pump(tester, [link]);
    expect(find.text(kSharedPlanUnseen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('links off (a request from a stranger) or plans off: the text, '
      'and nothing is asked for', (tester) async {
    await pump(tester, [link], links: false);
    expect(find.byType(PlanMessageCard), findsNothing);
    await pump(tester, [link], flags: const {});
    expect(find.byType(PlanMessageCard), findsNothing);
    expect(asked(), 0);
    expect(find.textContaining('/plans/', findRichText: true), findsOneWidget);
  });

  testWidgets('spoken as one message with the plan', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester, ['Join us? $link']);
    expect(
      find.bySemanticsLabel(RegExp(r'^Sam sent a plan, Join us\?')),
      findsOneWidget,
    );
    handle.dispose();
  });
}
