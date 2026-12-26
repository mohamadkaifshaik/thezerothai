import 'package:dzeroth/core/feature_flags/shells_feature_flag.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/router/shell_entries.dart';
import 'package:dzeroth/core/storage/session_epoch.dart';
import 'package:dzeroth/features/creator_insights/data/creator_insights_repository.dart';
import 'package:dzeroth/features/creator_insights/domain/creator_insights_feature_flag.dart';
import 'package:dzeroth/features/premium/domain/subscription_models.dart';
import 'package:dzeroth/features/premium/presentation/bloc/subscription_cubit.dart';
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:fixnum/fixnum.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as pb;

import '../support/fakes/free_upsell_repository.dart';
import '../support/fixtures/creator_insights_fixtures.dart';
import '../support/helpers/screen_golden.dart';
import '../support/helpers/screen_looks.dart';
import '../support/rigs/shells_harness.dart';

// How Creator Studio and the Plus page look.

final _profile = identity.Profile(
  userId: 'uid-1',
  handle: 'ira',
  displayName: 'Ira Menon',
  followersCount: Int64(342),
  followingCount: Int64(128),
  postsCount: Int64(128),
  createdAt: pb.Timestamp.fromDateTime(DateTime.utc(2026, 3, 15, 12)),
);

const _views = [
  210, 260, 240, 310, 520, 610, 330, 280, 300, 350, 420, 690, 840, 460, //
];

identity.CreatorTopPost _post(String text, int views, int likes, int replies) =>
    identity.CreatorTopPost(
      postId: '$views',
      text: text,
      viewCount: Int64(views),
      likeCount: Int64(likes),
      replyCount: Int64(replies),
    );

final _insights = identity.GetCreatorInsightsResponse(
  windowDays: 14,
  current: identity.CreatorInsightsTotals(
    impressions: Int64(5900),
    engagements: Int64(412),
    followersGained: Int64(26),
    followersLost: Int64(4),
  ),
  previous: identity.CreatorInsightsTotals(
    impressions: Int64(5000),
    engagements: Int64(438),
    followersGained: Int64(17),
    followersLost: Int64(6),
  ),
  impressionsChangePct: 18,
  engagementsChangePct: -6,
  days: [
    for (final (i, views) in _views.indexed)
      identity.CreatorInsightsDay(
        date: '202612${10 + i}',
        impressions: Int64(views),
      ),
  ],
  topPosts: [
    _post('Third Wave, corner table, forty minutes.', 1900, 71, 6),
    _post('Ask me for a pen recommendation.', 1400, 160, 21),
    _post('Quiet study hour, State Central Library', 620, 18, 4),
    _post('', 480, 44, 3),
  ],
);

/// A store that sells Plus for ₹99.
class _Store extends FreeUpsellRepository {
  @override
  Future<List<SubscriptionOffering>> getOfferings(String uid) async => const [
    SubscriptionOffering(
      packageIdentifier: 'plus-monthly',
      productIdentifier: 'plus',
      tier: SubscriptionTier.plus,
      localizedPrice: '₹99',
      billingPeriod: 'monthly',
    ),
  ];
}

void main() {
  setUpAll(loadScreenFonts);

  Future<ShellsApp> open(
    WidgetTester tester,
    ScreenLook look, {
    String location = AppRouter.creatorStudioPath,
    bool insights = true,
  }) async {
    final repo = MockCreatorInsightsRepository();
    when(
      () => repo.load(
        windowDays: any(named: 'windowDays'),
        refresh: any(named: 'refresh'),
      ),
    ).thenAnswer((_) async => _insights);
    final subscription = SubscriptionCubit(
      repository: _Store(),
      sessionEpoch: SessionEpoch(),
    );
    addTearDown(subscription.close);
    await subscription.setAccount('uid-1');
    return pumpShellsApp(
      tester,
      location: location,
      size: look.size,
      brightness: look.brightness,
      textScale: look.textScale,
      flags: {kFeatureShells, if (insights) kFeatureCreatorInsights},
      profile: _profile,
      wrap: (app) => RepositoryProvider<CreatorInsightsRepository>.value(
        value: repo,
        child: BlocProvider.value(value: subscription, child: app),
      ),
    );
  }

  pictureScreen(
    'creator_studio',
    open,
    looks: [...kScreenLooks, kPhoneLargeText],
  );
  pictureScreen('creator_studio_end', (tester, look) async {
    await open(tester, look);
    await tester.drag(
      find.byKey(const ValueKey('insights-scroll')),
      const Offset(0, -2000),
    );
    await tester.pumpAndSettle();
  }, looks: [kPhoneLight, kPhoneLargeText]);
  pictureScreen(
    'creator_studio_counts',
    (tester, look) => open(tester, look, insights: false),
    looks: [kPhoneLight, kTabletLight],
  );
  pictureScreen('plus', (tester, look) async {
    final app = await open(tester, look);
    app.router.router.push(AppRouter.premiumPath, extra: kShellPushExtra);
    await tester.pumpAndSettle();
  }, looks: [...kScreenLooks, kPhoneLargeText]);
}
