import 'dart:async';

import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/communities/data/communities_repository.dart';
import 'package:dzeroth/features/communities/presentation/communities_screen.dart';
import 'package:dzeroth/features/communities/presentation/widgets/communities_phone.dart';
import 'package:dzeroth/features/search/data/search_repository.dart';
import 'package:dzeroth/gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import 'package:fixnum/fixnum.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/fakes/lists_flags_support.dart';
import '../../../../support/helpers/geometry.dart';
import '../../../../support/helpers/ui_tooltip_finder.dart';
import '../../../../support/rigs/communities_tablet_rig.dart'
    show showExploreTab;
import '../../../../support/rigs/theme_harness.dart';

class _MockCommunities extends Mock implements CommunitiesRepository {}

class _MockSearch extends Mock implements SearchRepository {}

pb.Community _community(
  int i, {
  pb.CommunityRole role = pb.CommunityRole.COMMUNITY_ROLE_NONE,
  int members = 3,
  String? name,
}) => pb.Community(
  communityId: 'c$i',
  name: name ?? 'Community $i',
  memberCount: Int64(members),
  viewerRole: role,
);

/// The Communities screen at 360 / 600 / 1200 dp, light and dark, text
/// scale 1.0 / 1.3 / 2.0.
void main() {
  late _MockCommunities repo;

  setUp(() {
    repo = _MockCommunities();
    when(() => repo.enabled).thenReturn(true);
  });

  void stubMine(List<pb.Community> mine, {bool canCreate = false}) {
    when(
      () => repo.listMyCommunities(
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
      ),
    ).thenAnswer(
      (_) async => MyCommunities(communities: mine, canCreate: canCreate),
    );
  }

  void stubDirectory(List<pb.Community> all) {
    when(
      () => repo.listCommunities(
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
      ),
    ).thenAnswer((_) async => CommunitiesPage(communities: all));
  }

  Future<void> open(WidgetTester tester, {MatrixEnv? env}) => pumpThemed(
    tester,
    RepositoryProvider<CommunitiesRepository>.value(
      value: repo,
      child: const CommunitiesScreen(),
    ),
    brightness: env?.brightness ?? Brightness.light,
    size: env?.size ?? const Size(360, 800),
    textScale: env?.textScale ?? 1.0,
    useScaffold: false,
  );

  forEachThemeAndWidth(
    'both sections fit: role badge, long names wrap, Join pills',
    (tester, env) async {
      stubMine([
        _community(
          1,
          role: pb.CommunityRole.COMMUNITY_ROLE_OWNER,
          name: 'Mine',
          members: 1,
        ),
      ]);
      stubDirectory([
        _community(
          2,
          name: 'A very long Community name that could fill the whole row',
        ),
        _community(3, role: pb.CommunityRole.COMMUNITY_ROLE_BANNED),
      ]);
      final semantics = tester.ensureSemantics();
      await open(tester, env: env);

      expectNoOverflow(tester);
      expect(find.text('Communities'), findsOneWidget);
      final phone = env.size.width < AppBreakpoints.mobile;
      expect(
        find.text(phone ? 'MY COMMUNITIES' : 'My communities'),
        findsOneWidget,
      );
      expect(find.text(phone ? 'EXPLORE' : 'Explore'), findsOneWidget);
      expect(find.text('1 member'), findsOneWidget);
      if (!phone) {
        expect(find.text('Owner'), findsOneWidget);
        expect(
          find.bySemanticsLabel(
            RegExp(r'^Mine, 1 member, Owner\nJoined Mine$'),
          ),
          findsOneWidget,
        );
      }
      await showExploreTab(tester);
      expectNoOverflow(tester);
      expect(find.text('Join'), findsOneWidget);
      expect(find.text('Banned'), findsOneWidget);
      expect(
        find.bySemanticsLabel(
          'Join A very long Community name that could fill the whole row',
        ),
        findsOneWidget,
      );
      semantics.dispose();
    },
    textScales: kMatrixTextScalesLarge,
  );

  testWidgets('one ListMyCommunities and one ListCommunities per open', (
    tester,
  ) async {
    stubMine([_community(1)]);
    stubDirectory([_community(2)]);
    await open(tester);
    verify(
      () => repo.listMyCommunities(
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
      ),
    ).called(1);
    verify(
      () => repo.listCommunities(
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
      ),
    ).called(1);
  });

  testWidgets('phone category asks the server; search filters the loaded '
      'communities', (tester) async {
    stubMine([_community(1, name: 'Chess club')]);
    stubDirectory([
      _community(2, name: 'Bengaluru Runners'),
      _community(3, name: 'Flutter India'),
    ]);
    when(
      () => repo.listCommunities(
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
        category: pb.CommunityCategory.COMMUNITY_CATEGORY_TECH,
      ),
    ).thenAnswer(
      (_) async => CommunitiesPage(
        communities: [
          _community(3, name: 'Flutter India')
            ..category = pb.CommunityCategory.COMMUNITY_CATEGORY_TECH,
        ],
      ),
    );
    await open(tester);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Chess club'), findsOneWidget);
    expect(find.text('Bengaluru Runners'), findsOneWidget);
    expect(find.text('Flutter India'), findsOneWidget);

    // The sort pills come first in the row: scroll it to the topic.
    await tester.ensureVisible(find.text('Tech'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tech'));
    await tester.pumpAndSettle();
    expect(find.text('Chess club'), findsOneWidget);
    expect(find.text('Bengaluru Runners'), findsNothing);
    expect(find.text('Flutter India'), findsOneWidget);

    await tester.tap(find.byUiTooltip('Search communities'));
    await tester.pumpAndSettle();
    final search = find.byType(TextField);
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.enterText(search, 'runners');
    await tester.pumpAndSettle();
    expect(find.text('Flutter India'), findsNothing);

    await tester.ensureVisible(find.text('For you'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('For you'));
    await tester.pumpAndSettle();
    expect(find.text('Chess club'), findsNothing);
    expect(find.text('Bengaluru Runners'), findsOneWidget);
    await tester.tap(find.byUiTooltip('Close search'));
    await tester.pumpAndSettle();
    expect(search, findsNothing);
    expect(find.text('Chess club'), findsOneWidget);
    expect(find.text('Flutter India'), findsOneWidget);

    verify(
      () => repo.listCommunities(
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
        category: pb.CommunityCategory.COMMUNITY_CATEGORY_TECH,
      ),
    ).called(1);
  });

  testWidgets('can_create false: no Create entry', (tester) async {
    stubMine([]);
    stubDirectory([]);
    await open(tester);
    expect(find.byType(CreateCommunityCard), findsNothing);
  });

  testWidgets('can_create true: the Create entry shows', (tester) async {
    stubMine([], canCreate: true);
    stubDirectory([]);
    await open(tester);
    expect(find.byType(CreateCommunityCard), findsOneWidget);
  });

  testWidgets('empty sections show a sentence each', (tester) async {
    stubMine([]);
    stubDirectory([]);
    await open(tester);
    expect(
      find.textContaining("haven't joined any Communities"),
      findsOneWidget,
    );
    await showExploreTab(tester);
    expect(find.text('No Communities to explore yet.'), findsOneWidget);
  });

  testWidgets('loading shows skeletons before the answers', (tester) async {
    final mine = Completer<MyCommunities>();
    final dir = Completer<CommunitiesPage>();
    when(
      () => repo.listMyCommunities(
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
      ),
    ).thenAnswer((_) => mine.future);
    when(
      () => repo.listCommunities(
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
      ),
    ).thenAnswer((_) => dir.future);
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(brightness: Brightness.light),
        home: RepositoryProvider<CommunitiesRepository>.value(
          value: repo,
          child: const CommunitiesScreen(),
        ),
      ),
    );
    await tester.pump();
    expect(find.bySemanticsLabel('Loading your Communities'), findsOneWidget);
    // The default test view is wide, so switch tabs without settling the
    // skeleton animations.
    await tester.tap(find.text('Explore'));
    await tester.pump();
    expect(
      find.bySemanticsLabel('Loading Communities to explore'),
      findsOneWidget,
    );
    mine.complete(const MyCommunities(communities: [], canCreate: false));
    dir.complete(const CommunitiesPage(communities: []));
    await tester.pumpAndSettle();
    semantics.dispose();
  });

  testWidgets('directory error: Retry reloads, My Communities stays', (
    tester,
  ) async {
    stubMine([_community(1, name: 'Mine')]);
    var calls = 0;
    when(
      () => repo.listCommunities(
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
      ),
    ).thenAnswer((_) async {
      if (calls++ == 0) throw const NetworkException('offline');
      return CommunitiesPage(communities: [_community(2, name: 'Found')]);
    });
    await open(tester);

    expect(find.text('Mine'), findsOneWidget);
    await showExploreTab(tester);
    expect(find.text('Found'), findsNothing);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Found'), findsOneWidget);
  });

  testWidgets('Join is optimistic and rolls back with a message', (
    tester,
  ) async {
    stubMine([]);
    stubDirectory([_community(2, name: 'Chess')]);
    final answer = Completer<pb.Community>();
    when(
      () => repo.joinCommunity(
        idempotencyKey: any(named: 'idempotencyKey'),
        communityId: 'c2',
      ),
    ).thenAnswer((_) => answer.future);
    await open(tester);
    await showExploreTab(tester);

    await tester.tap(find.text('Join'));
    await tester.pump();
    expect(find.text('Joined'), findsOneWidget);
    expect(find.text('Join'), findsNothing);

    answer.completeError(const NetworkException('offline'));
    await tester.pumpAndSettle();
    expect(find.text('Join'), findsOneWidget);
    expect(find.text('Joined'), findsNothing);
    expect(find.textContaining('No connection'), findsOneWidget);
  });

  testWidgets('Join succeeds: the row stays Joined', (tester) async {
    stubMine([]);
    stubDirectory([_community(2, name: 'Chess')]);
    when(
      () => repo.joinCommunity(
        idempotencyKey: any(named: 'idempotencyKey'),
        communityId: 'c2',
      ),
    ).thenAnswer(
      (_) async => _community(2, role: pb.CommunityRole.COMMUNITY_ROLE_MEMBER),
    );
    await open(tester);
    await showExploreTab(tester);

    await tester.tap(find.text('Join'));
    await tester.pumpAndSettle();
    expect(find.text('Joined'), findsOneWidget);
    expect(find.byKey(const ValueKey('mine-c2')), findsOneWidget);
  });

  testWidgets('a Join refused as banned says so', (tester) async {
    stubMine([]);
    stubDirectory([_community(2, name: 'Chess')]);
    when(
      () => repo.joinCommunity(
        idempotencyKey: any(named: 'idempotencyKey'),
        communityId: 'c2',
      ),
    ).thenThrow(CommunityForbiddenException(CommunityForbiddenReason.banned));
    await open(tester);
    await showExploreTab(tester);

    await tester.tap(find.text('Join'));
    await tester.pumpAndSettle();
    expect(find.text('Banned'), findsOneWidget);
  });

  group('server name search', () {
    late _MockSearch search;

    setUp(() {
      search = _MockSearch();
    });

    void stubSearch(String query, List<pb.Community> rows, {String? next}) {
      when(
        () => search.searchCommunities(
          query,
          pageToken: any(named: 'pageToken'),
          pageSize: any(named: 'pageSize'),
        ),
      ).thenAnswer(
        (_) async =>
            SearchCommunitiesPage(communities: rows, nextPageToken: next),
      );
    }

    Future<void> openWith(
      WidgetTester tester, {
      required Set<String> features,
      Size size = const Size(360, 800),
    }) => pumpThemed(
      tester,
      withListsFlags(
        features,
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider<CommunitiesRepository>.value(value: repo),
            RepositoryProvider<SearchRepository>.value(value: search),
          ],
          child: const CommunitiesScreen(),
        ),
      ),
      brightness: Brightness.light,
      size: size,
      textScale: 1.0,
      useScaffold: false,
    );

    Future<void> type(
      WidgetTester tester,
      String text, {
      bool phone = true,
    }) async {
      if (phone) {
        await tester.tap(find.byUiTooltip('Search communities'));
        await tester.pumpAndSettle();
      }
      await tester.enterText(find.byType(TextField), text);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
    }

    for (final size in const [Size(360, 800), Size(1200, 900)]) {
      final phone = size.width < AppBreakpoints.mobile;
      testWidgets(
        'finds a community outside the loaded rows (${size.width} dp)',
        (tester) async {
          stubMine(const []);
          stubDirectory([_community(2, name: 'Chess club')]);
          stubSearch('ches', [
            _community(2, name: 'Chess club'),
            _community(7, name: 'Chess masters'),
          ]);
          await openWith(tester, features: {'search_lists'}, size: size);
          if (!phone) await showExploreTab(tester);
          await type(tester, 'ches', phone: phone);

          expect(find.text('Chess club'), findsOneWidget);
          expect(find.text('Chess masters'), findsOneWidget);
          expect(find.text('MORE COMMUNITIES'), findsOneWidget);
          expect(find.text('2 Communities match "ches"'), findsOneWidget);
          expectNoOverflow(tester);
        },
      );
    }

    testWidgets('nothing loaded or found says nothing matches', (tester) async {
      stubMine(const []);
      stubDirectory([
        for (var i = 0; i < 50; i++) _community(i, name: 'Club $i'),
      ]);
      stubSearch('zz', const []);
      await openWith(tester, features: {'search_lists'});
      await type(tester, 'zz');
      // The server searched every Community, so this is not "among the
      // Communities shown".
      expect(find.text('No Communities match.'), findsWidgets);
    });

    testWidgets('one character, or search_lists off, asks nothing', (
      tester,
    ) async {
      stubMine(const []);
      stubDirectory([_community(2, name: 'Chess club')]);
      await openWith(tester, features: const {});
      await type(tester, 'ches');
      await tester.enterText(find.byType(TextField), 'c');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      verifyNever(
        () => search.searchCommunities(
          any(),
          pageToken: any(named: 'pageToken'),
          pageSize: any(named: 'pageSize'),
        ),
      );
    });

    testWidgets('the server is asked once the typing pauses', (tester) async {
      stubMine(const []);
      stubDirectory(const []);
      stubSearch('chess', const []);
      await openWith(tester, features: {'search_lists'});
      await tester.tap(find.byUiTooltip('Search communities'));
      await tester.pumpAndSettle();
      for (final text in ['ch', 'che', 'ches', 'chess']) {
        await tester.enterText(find.byType(TextField), text);
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      verify(
        () => search.searchCommunities(
          any(),
          pageToken: any(named: 'pageToken'),
          pageSize: any(named: 'pageSize'),
        ),
      ).called(1);
    });
  });

  testWidgets('Top and New switch the directory order', (tester) async {
    stubMine(const []);
    stubDirectory([_community(1, name: 'Biggest')]);
    when(
      () => repo.listCommunities(
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
        sort: pb.CommunityDirectorySort.COMMUNITY_DIRECTORY_SORT_NEW,
      ),
    ).thenAnswer(
      (_) async =>
          CommunitiesPage(communities: [_community(9, name: 'Newest')]),
    );
    await open(tester);
    expect(find.text('Biggest'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('sort-newest')));
    await tester.pumpAndSettle();
    expect(find.text('Newest'), findsOneWidget);
    expect(find.text('Biggest'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('sort-top')));
    await tester.pumpAndSettle();
    expect(find.text('Biggest'), findsOneWidget);
  });

  forEachThemeAndWidth('Show more loads the next page and fits', (
    tester,
    env,
  ) async {
    stubMine(const []);
    when(
      () => repo.listCommunities(
        pageSize: any(named: 'pageSize'),
        pageToken: '',
      ),
    ).thenAnswer(
      (_) async => CommunitiesPage(
        communities: [_community(1, name: 'First page')],
        nextPageToken: 't1',
      ),
    );
    when(
      () => repo.listCommunities(
        pageSize: any(named: 'pageSize'),
        pageToken: 't1',
      ),
    ).thenAnswer(
      (_) async =>
          CommunitiesPage(communities: [_community(2, name: 'Second page')]),
    );
    await open(tester, env: env);
    await showExploreTab(tester);
    final more = find.byKey(const ValueKey('communities-show-more'));
    await tester.scrollUntilVisible(
      more,
      100,
      scrollable: find.byType(Scrollable).first,
    );
    expectNoOverflow(tester);
    expect(tester.getSize(more).height, greaterThanOrEqualTo(48));
    await tester.tap(more);
    await tester.pumpAndSettle();
    expect(find.text('Second page'), findsOneWidget);
    expect(more, findsNothing);
  }, textScales: kMatrixTextScalesLarge);
}
