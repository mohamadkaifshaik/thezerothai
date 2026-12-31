import 'dart:async';

import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/communities/data/communities_repository.dart';
import 'package:dzeroth/features/communities/presentation/create_community_screen.dart';
import 'package:dzeroth/gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:dzeroth/shared/widgets/primitives/inputs/app_text_field.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/helpers/geometry.dart';
import '../../../../support/rigs/theme_harness.dart';

class _MockCommunities extends Mock implements CommunitiesRepository {}

/// Create a Community at 360 / 600 / 1200 dp, light and dark, text
/// scale 1.0 / 1.3 / 2.0.
void main() {
  late _MockCommunities repo;

  setUpAll(() {
    registerFallbackValue(<pb.CommunityRule>[]);
  });

  setUp(() {
    repo = _MockCommunities();
    when(() => repo.enabled).thenReturn(true);
  });

  Future<void> open(WidgetTester tester, {MatrixEnv? env}) => pumpThemed(
    tester,
    RepositoryProvider<CommunitiesRepository>.value(
      value: repo,
      child: const CreateCommunityScreen(),
    ),
    brightness: env?.brightness ?? Brightness.light,
    size: env?.size ?? const Size(360, 800),
    textScale: env?.textScale ?? 1.0,
    useScaffold: false,
  );

  // The label is drawn above the field now (AppTextField, R10b), not inside it.
  Finder field(String label) => find.descendant(
    of: find.byWidgetPredicate((w) => w is AppTextField && w.label == label),
    matching: find.byType(TextField),
  );

  Future<void> fillName(WidgetTester tester, [String name = 'Chess club']) =>
      tester.enterText(field('Name'), name);

  final create = find.widgetWithText(AppPillButton, 'Create');

  bool createEnabled(WidgetTester tester) =>
      tester.widget<AppPillButton>(create).onPressed != null;

  /// Opens the rules, which start with one to write.
  Future<void> openRules(WidgetTester tester) async {
    final row = find.byKey(const ValueKey('community-rules'));
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
  }

  void neverCreated() => verifyNever(
    () => repo.createCommunity(
      idempotencyKey: any(named: 'idempotencyKey'),
      name: any(named: 'name'),
      description: any(named: 'description'),
      rules: any(named: 'rules'),
    ),
  );

  forEachThemeAndWidth(
    'the form fits, and its rules with two of them',
    (tester, env) async {
      await open(tester, env: env);
      expectNoOverflow(tester);
      expect(find.text('New community'), findsOneWidget);
      await openRules(tester);
      await tester.ensureVisible(find.text('Add a rule'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add a rule'));
      await tester.pumpAndSettle();
      expectNoOverflow(tester);
      expect(find.text('Rule 1'), findsOneWidget);
      expect(find.text('Rule 2'), findsOneWidget);
    },
    textScales: kMatrixTextScalesLarge,
    height: 3000,
  );

  testWidgets('Create without a name says so and sends nothing; typing '
      'clears it', (tester) async {
    await open(tester);
    await tester.tap(create);
    await tester.pumpAndSettle();
    expect(find.text('Give your community a name.'), findsOneWidget);
    await fillName(tester);
    await tester.pump();
    expect(find.text('Give your community a name.'), findsNothing);
    neverCreated();
  });

  testWidgets('an over-long name or an invisible character says so and sends '
      'nothing', (tester) async {
    await open(tester);
    await fillName(tester, 'x' * 31);
    await tester.tap(create);
    await tester.pumpAndSettle();
    expect(find.text('At most 30 characters.'), findsOneWidget);
    await fillName(tester);
    await tester.enterText(field('Description'), 'a\u200Bb');
    await tester.tap(create);
    await tester.pumpAndSettle();
    expect(
      find.text('Use plain text, with no invisible characters.'),
      findsOneWidget,
    );
    neverCreated();
  });

  testWidgets('rules: up to 10, then the button says so; remove works; an '
      'empty one is dropped, one without a title is not', (tester) async {
    await open(tester);
    await openRules(tester);
    for (var i = 1; i < 10; i++) {
      await tester.ensureVisible(find.text('Add a rule'));
      await tester.tap(find.text('Add a rule'));
      await tester.pumpAndSettle();
    }
    expect(find.text('Most rules added (10)'), findsOneWidget);
    await tester.ensureVisible(find.byTooltip('Remove rule 10'));
    await tester.tap(find.byTooltip('Remove rule 10'));
    await tester.pumpAndSettle();
    expect(find.text('Add a rule'), findsOneWidget);

    await tester.ensureVisible(field('Rule 1 details'));
    await tester.enterText(field('Rule 1 details'), 'No insults.');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Give the rule a title.'), findsWidgets);
    await tester.enterText(field('Rule 1 title'), 'Be kind');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('community-rules')),
        matching: find.text('1'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('closing the rules without Done keeps the old ones', (
    tester,
  ) async {
    await open(tester);
    await openRules(tester);
    await tester.enterText(field('Rule 1 title'), 'Be kind');
    await tester.tap(find.byTooltip('Close').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(AppPillButton, 'Discard'));
    await tester.pumpAndSettle();
    expect(find.text('Add'), findsOneWidget);
  });

  testWidgets('Create sends name, description and rules once', (tester) async {
    final answer = Completer<pb.CreateCommunityResponse>();
    when(
      () => repo.createCommunity(
        idempotencyKey: any(named: 'idempotencyKey'),
        name: any(named: 'name'),
        description: any(named: 'description'),
        rules: any(named: 'rules'),
      ),
    ).thenAnswer((_) => answer.future);
    await open(tester);
    await fillName(tester);
    await tester.enterText(field('Description'), 'Openings and endgames');
    await openRules(tester);
    await tester.enterText(field('Rule 1 title'), 'Be kind');
    await tester.enterText(field('Rule 1 details'), 'No insults.');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    await tester.tap(create);
    await tester.pump();
    final captured =
        verify(
              () => repo.createCommunity(
                idempotencyKey: any(named: 'idempotencyKey'),
                name: 'Chess club',
                description: 'Openings and endgames',
                rules: captureAny(named: 'rules'),
              ),
            ).captured.single
            as List<pb.CommunityRule>;
    expect(captured.single.title, 'Be kind');
    expect(captured.single.text, 'No insults.');
    // In flight: the button is disabled, so a second tap sends nothing.
    expect(createEnabled(tester), isFalse);
    answer.completeError(const NetworkException('offline'));
    await tester.pumpAndSettle();
  });

  testWidgets('Private sends a private community; a server with them off '
      'says so', (tester) async {
    when(
      () => repo.createCommunity(
        idempotencyKey: any(named: 'idempotencyKey'),
        name: any(named: 'name'),
        description: any(named: 'description'),
        rules: any(named: 'rules'),
        private: true,
      ),
    ).thenThrow(
      const FeatureDisabledException('off', feature: 'private_communities'),
    );
    await open(tester);
    await fillName(tester);
    final toggle = find.byKey(const ValueKey('community-private-switch'));
    await tester.ensureVisible(toggle);
    expect(tester.getSize(toggle).height, greaterThanOrEqualTo(48));
    await tester.tap(toggle);
    await tester.pump();
    await tester.ensureVisible(create);
    await tester.tap(create);
    await tester.pumpAndSettle();
    verify(
      () => repo.createCommunity(
        idempotencyKey: any(named: 'idempotencyKey'),
        name: 'Chess club',
        description: any(named: 'description'),
        rules: any(named: 'rules'),
        private: true,
      ),
    ).called(1);
    expect(
      find.textContaining("Private communities aren't available yet"),
      findsOneWidget,
    );
  });

  testWidgets('a failure keeps the form and shows a friendly message', (
    tester,
  ) async {
    when(
      () => repo.createCommunity(
        idempotencyKey: any(named: 'idempotencyKey'),
        name: any(named: 'name'),
        description: any(named: 'description'),
        rules: any(named: 'rules'),
      ),
    ).thenThrow(
      const LimitReachedException('limit', quota: 'communities_owned'),
    );
    await open(tester);
    await fillName(tester);
    await tester.pump();
    await tester.tap(create);
    await tester.pumpAndSettle();

    expect(find.text('You can own up to 2 communities.'), findsOneWidget);
    expect(find.text('Chess club'), findsOneWidget);
    expect(createEnabled(tester), isTrue);
  });

  testWidgets('a retry of the same payload reuses the idempotency key', (
    tester,
  ) async {
    final keys = <String>[];
    when(
      () => repo.createCommunity(
        idempotencyKey: any(named: 'idempotencyKey'),
        name: any(named: 'name'),
        description: any(named: 'description'),
        rules: any(named: 'rules'),
      ),
    ).thenAnswer((invocation) async {
      keys.add(invocation.namedArguments[#idempotencyKey] as String);
      throw const NetworkException('offline');
    });
    await open(tester);
    await fillName(tester);
    await tester.pump();
    await tester.tap(create);
    await tester.pumpAndSettle();
    await tester.tap(create);
    await tester.pumpAndSettle();

    expect(keys.length, 2);
    expect(keys[0], keys[1]);
  });

  testWidgets('a picked category is sent; none picked sends none', (
    tester,
  ) async {
    when(
      () => repo.createCommunity(
        idempotencyKey: any(named: 'idempotencyKey'),
        name: any(named: 'name'),
        description: any(named: 'description'),
        rules: any(named: 'rules'),
        category: any(named: 'category'),
      ),
    ).thenAnswer((_) => Completer<pb.CreateCommunityResponse>().future);
    await open(tester);
    await fillName(tester);
    final music = find.byKey(
      const ValueKey('category-COMMUNITY_CATEGORY_MUSIC'),
    );
    await tester.ensureVisible(music);
    await tester.pumpAndSettle();
    expect(tester.getSize(music).height, greaterThanOrEqualTo(46));
    await tester.tap(music);
    await tester.pump();
    await tester.ensureVisible(create);
    await tester.pumpAndSettle();
    await tester.tap(create);
    await tester.pump();
    verify(
      () => repo.createCommunity(
        idempotencyKey: any(named: 'idempotencyKey'),
        name: 'Chess club',
        description: any(named: 'description'),
        rules: any(named: 'rules'),
        category: pb.CommunityCategory.COMMUNITY_CATEGORY_MUSIC,
      ),
    ).called(1);
  });

  forEachThemeAndWidth('the category pills wrap and fit', (tester, env) async {
    await open(tester, env: env);
    final picker = find.byType(CommunityCategoryPicker);
    await tester.ensureVisible(picker);
    await tester.pumpAndSettle();
    expectNoOverflow(tester);
    for (final label in ['Sports', 'Learning', 'Other']) {
      expect(
        find.descendant(of: picker, matching: find.text(label)),
        findsOneWidget,
      );
    }
  }, textScales: kMatrixTextScalesLarge);

  group('leaving', () {
    /// The form over a page called "below".
    Future<void> openOver(WidgetTester tester, {pb.Community? existing}) async {
      await pumpThemed(
        tester,
        RepositoryProvider<CommunitiesRepository>.value(
          value: repo,
          child: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => RepositoryProvider.value(
                    value: repo as CommunitiesRepository,
                    child: CreateCommunityScreen(existing: existing),
                  ),
                ),
              ),
              child: const Text('below'),
            ),
          ),
        ),
        size: const Size(360, 800),
      );
      await tester.tap(find.text('below'));
      await tester.pumpAndSettle();
    }

    Finder dialogButton(String label) =>
        find.widgetWithText(AppPillButton, label);

    testWidgets('nothing written: Close leaves at once', (tester) async {
      await openOver(tester);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.text('below'), findsOneWidget);
    });

    testWidgets('Close asks before dropping what was written', (tester) async {
      await openOver(tester);
      await fillName(tester);
      await tester.pump();
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Discard this community?'), findsOneWidget);

      await tester.tap(dialogButton('Keep editing'));
      await tester.pumpAndSettle();
      expect(find.text('Chess club'), findsWidgets);

      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      await tester.tap(dialogButton('Discard'));
      await tester.pumpAndSettle();
      expect(find.text('below'), findsOneWidget);
    });

    testWidgets('Back asks too, for an edit', (tester) async {
      await openOver(
        tester,
        existing: pb.Community(communityId: '7', name: 'Chess club'),
      );
      await fillName(tester, 'Chess circle');
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Discard your changes?'), findsOneWidget);
    });

    testWidgets('Back does not leave while it is being created', (
      tester,
    ) async {
      final answer = Completer<pb.CreateCommunityResponse>();
      when(
        () => repo.createCommunity(
          idempotencyKey: any(named: 'idempotencyKey'),
          name: any(named: 'name'),
          description: any(named: 'description'),
          rules: any(named: 'rules'),
          category: any(named: 'category'),
        ),
      ).thenAnswer((_) => answer.future);
      await openOver(tester);
      await fillName(tester);
      await tester.tap(create);
      await tester.pump();
      await tester.binding.handlePopRoute();
      // The page going away takes a few frames; the spinner never settles.
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(find.byType(CreateCommunityScreen), findsOneWidget);
      expect(find.text('Discard this community?'), findsNothing);
    });

    testWidgets('the rules ask before dropping one that was written', (
      tester,
    ) async {
      await openOver(tester);
      await openRules(tester);
      await tester.enterText(field('Rule 1 title'), 'Be kind');
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Discard your changes?'), findsOneWidget);

      await tester.tap(dialogButton('Discard'));
      await tester.pumpAndSettle();
      expect(find.text('New community'), findsOneWidget);
    });
  });
}
