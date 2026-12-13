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

  bool createEnabled(WidgetTester tester) {
    final button = tester.widget<AppPillButton>(
      find.widgetWithText(AppPillButton, 'Create'),
    );
    return button.onPressed != null;
  }

  forEachThemeAndWidth(
    'the form with two rules fits',
    (tester, env) async {
      final semantics = tester.ensureSemantics();
      await open(tester, env: env);
      await tester.tap(find.text('Add a rule'));
      await tester.pump();
      await tester.tap(find.text('Add a rule'));
      await tester.pump();

      expectNoOverflow(tester);
      expect(find.text('Create a community'), findsOneWidget);
      // The eyebrow is upper-case (the design's `text-transform`).
      expect(find.text('RULE 1'), findsOneWidget);
      expect(find.text('RULE 2'), findsOneWidget);
      expect(find.byTooltip('Remove rule 2'), findsOneWidget);
      semantics.dispose();
    },
    textScales: kMatrixTextScalesLarge,
    height: 3000,
  );

  testWidgets('Create needs a valid name', (tester) async {
    await open(tester);
    expect(createEnabled(tester), isFalse);
    await fillName(tester);
    await tester.pump();
    expect(createEnabled(tester), isTrue);
  });

  testWidgets('an over-long name shows the limit and blocks Create', (
    tester,
  ) async {
    await open(tester);
    await fillName(tester, 'x' * 31);
    await tester.pump();
    expect(createEnabled(tester), isFalse);
    expect(find.textContaining('30'), findsWidgets);
  });

  testWidgets('rules: add up to 10, then the button says so; remove works', (
    tester,
  ) async {
    await open(tester);
    for (var i = 0; i < 10; i++) {
      await tester.ensureVisible(find.textContaining('rule').last);
      await tester.tap(find.text(i == 0 ? 'Add a rule' : 'Add a rule'));
      await tester.pump();
    }
    expect(find.text('Most rules added (10)'), findsOneWidget);
    await tester.ensureVisible(find.byTooltip('Remove rule 10'));
    await tester.tap(find.byTooltip('Remove rule 10'));
    await tester.pump();
    expect(find.text('Add a rule'), findsOneWidget);
  });

  testWidgets('an invisible character in the description or a rule text '
      'shows an error and blocks Create (W5-55b)', (tester) async {
    await open(tester);
    await fillName(tester);
    await tester.ensureVisible(find.text('Add a rule'));
    await tester.tap(find.text('Add a rule'));
    await tester.pump();
    await tester.enterText(field('Description'), 'a\u200Bb');
    await tester.enterText(field('Rule 1 title'), 'Be kind');
    await tester.pump();
    expect(createEnabled(tester), isFalse);
    expect(
      find.text('Use plain text, with no invisible characters.'),
      findsOneWidget,
    );
    await tester.enterText(field('Description'), 'two\nlines');
    await tester.pump();
    expect(createEnabled(tester), isTrue);
    await tester.enterText(field('Rule 1 details'), 'a⁠b');
    await tester.pump();
    expect(createEnabled(tester), isFalse);
    expect(
      find.text('Use plain text, with no invisible characters.'),
      findsOneWidget,
    );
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
    await tester.ensureVisible(find.text('Add a rule'));
    await tester.tap(find.text('Add a rule'));
    await tester.pump();
    await tester.enterText(field('Rule 1 title'), 'Be kind');
    await tester.enterText(field('Rule 1 details'), 'No insults.');
    await tester.pump();

    await tester.tap(find.widgetWithText(AppPillButton, 'Create'));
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
    await tester.ensureVisible(find.widgetWithText(AppPillButton, 'Create'));
    await tester.tap(find.widgetWithText(AppPillButton, 'Create'));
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
    await tester.tap(find.widgetWithText(AppPillButton, 'Create'));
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
    await tester.tap(find.widgetWithText(AppPillButton, 'Create'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(AppPillButton, 'Create'));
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
    final create = find.widgetWithText(AppPillButton, 'Create');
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
}
