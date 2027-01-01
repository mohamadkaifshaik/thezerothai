import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/notifications/presentation/widgets/notification_row.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/stories/data/stories_repository.dart';
import 'package:dzeroth/features/stories/presentation/full_story_screen.dart';
import 'package:dzeroth/features/stories/presentation/widgets/contributor_badge.dart';
import 'package:dzeroth/features/stories/presentation/widgets/full_story_impact_card.dart';
import 'package:dzeroth/features/stories/presentation/widgets/full_story_sheet.dart';
import 'package:dzeroth/features/stories/presentation/widgets/quick_full_story_sheet.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/gen/dzeroth/notifications/v1/notifications.pb.dart'
    as notifications;
import 'package:dzeroth/gen/dzeroth/notifications/v1/notifications.pbenum.dart';
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as posts;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pbenum.dart';
import 'package:dzeroth/gen/dzeroth/stories/v1/stories.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/stories/v1/stories.pbenum.dart';
import 'package:dzeroth/shared/widgets/post/card/post_action_bar.dart';
import 'package:dzeroth/shared/widgets/post/card/post_card.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

import '../features/stories/fake_stories_repository.dart';
import '../support/helpers/screen_golden.dart';
import '../support/helpers/screen_looks.dart';

// How Full Story looks: its button in the action row, the quick form, the
// notes, and what a contributor sees of their own impact.

class _Onboarding extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

class _Graph extends Mock implements GraphRepository {}

final _now = DateTime.utc(2026, 12, 28, 12);

void main() {
  setUpAll(loadScreenFonts);

  late FakeStoriesRepository repo;

  Future<void> show(
    WidgetTester tester,
    ScreenLook look,
    Widget Function(BuildContext context) body,
  ) async {
    tester.view.physicalSize = look.size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = look.textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final onboarding = _Onboarding();
    whenListen(
      onboarding,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(
        status: OnboardingStatus.ready,
        enabledFeatures: const {'posts', 'full_story', 'story_rewards'},
        profile: identity.Profile(
          userId: 'me',
          createdAt: Timestamp.fromDateTime(
            _now.subtract(const Duration(days: 400)),
          ),
        ),
      ),
    );
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<GraphRepository>.value(value: _Graph()),
          RepositoryProvider<StoriesRepository>.value(value: repo),
        ],
        child: BlocProvider<OnboardingBloc>.value(
          value: onboarding,
          child: MaterialApp(
            theme: look.brightness == Brightness.dark
                ? appDarkTheme
                : appLightTheme,
            home: Scaffold(body: Builder(builder: body)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  pb.StoryNode live(
    String id,
    String summary, {
    bool linked = true,
    ContributorTier? by,
    required StoryReason reason,
    int helpful = 12,
  }) {
    final n =
        storyNode(
            id,
            summary: summary,
            status: StoryNodeStatus.STORY_NODE_STATUS_PUBLISHED,
            helpful: helpful,
          )
          ..reason = reason
          ..createdAt = Timestamp.fromDateTime(
            _now.subtract(const Duration(days: 2)),
          );
    if (!linked) {
      n
        ..clearSourceUrl()
        ..clearSourceDomain();
    }
    if (by != null) {
      n
        ..author = common.AuthorSnapshot(
          userId: 'u7',
          handle: 'asha',
          displayName: 'Asha',
        )
        ..authorTier = by;
    }
    return n;
  }

  setUp(() {
    repo = FakeStoriesRepository(
      detail: StoryDetail(
        summary: storySummary(status: StoryStatus.STORY_STATUS_VERIFIED),
        published: [
          live(
            'p1',
            'Filmed in 2019, during the first repair works.',
            by: ContributorTier.CONTRIBUTOR_TIER_TRUSTED_CONTRIBUTOR,
            reason: StoryReason.STORY_REASON_OLD_CLIP,
          ),
          live(
            'p2',
            'The bridge reopened the following spring.',
            linked: false,
            reason: StoryReason.STORY_REASON_LATER_UPDATE,
            helpful: 6,
          ),
        ],
        pending: [
          storyNode(
              'n1',
              summary: 'Nobody was on the bridge: it closed in March.',
              helpful: 3,
            )
            ..unhelpfulCount = 1
            ..viewerVote = StoryVote.STORY_VOTE_HELPFUL
            ..reason = StoryReason.STORY_REASON_MISLEADING
            ..createdAt = Timestamp.fromDateTime(
              _now.subtract(const Duration(hours: 11)),
            ),
          storyNode('n2', summary: 'Look at the old road sign.', mine: true)
            ..reason = StoryReason.STORY_REASON_OLD_CLIP
            ..createdAt = Timestamp.fromDateTime(
              _now.subtract(const Duration(hours: 1)),
            ),
        ],
      ),
    );
    repo.stats[''] = pb.ContributorStats(
      helpfulCount: 18,
      ratedCount: 21,
      accuracyPercent: 85,
      contextPoints: Int64(245),
      peopleHelped: Int64(12480),
      tier: ContributorTier.CONTRIBUTOR_TIER_CONTEXT_BUILDER,
      nextTier: ContributorTier.CONTRIBUTOR_TIER_TRUSTED_CONTRIBUTOR,
      nextTierHelpfulCount: 50,
      nextTierAccuracyPercent: 88,
      hasNotes: true,
    );
  });

  PostCard card(
    int i,
    String text,
    pb.StorySummary? story, {
    pb.StorySummary? quoting,
  }) => PostCard(
    view: posts.PostView(
      post: posts.Post(
        postId: '$i'.padLeft(19, '0'),
        kind: quoting == null
            ? PostKind.POST_KIND_POST
            : PostKind.POST_KIND_QUOTE,
        embedded: quoting == null
            ? null
            : posts.EmbeddedPost(
                postId: '9'.padLeft(19, '0'),
                text: 'The new bridge collapsed this morning!',
                author: common.AuthorSnapshot(
                  userId: 'u9',
                  handle: 'bob',
                  displayName: 'Bob Iyer',
                ),
                story: quoting,
              ),
        text: text,
        author: common.AuthorSnapshot(
          userId: 'u$i',
          handle: 'alice',
          displayName: 'Alice Rao',
        ),
        createdAt: Timestamp.fromDateTime(
          _now.subtract(const Duration(hours: 3)),
        ),
        replyCount: Int64(12),
        repostCount: Int64(3),
        likeCount: Int64(148),
        story: story,
      ),
    ),
    now: _now,
    viewerUserId: 'me',
    actions: PostActions(
      onReply: () {},
      onRepost: () {},
      onLike: () {},
      onBookmark: () {},
      onShare: () {},
    ),
  );

  pictureScreen(
    'full_story_row',
    (tester, look) => show(
      tester,
      look,
      (_) => SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            width: look.width > 600 ? 600 : look.width,
            child: SingleChildScrollView(
              child: Column(
                children: [
                  card(1, 'Nobody has added context here.', null),
                  card(
                    2,
                    'A note here waits for ratings.',
                    storySummary(published: 0, pending: 1, title: ''),
                  ),
                  card(
                    3,
                    'The new bridge collapsed this morning!',
                    storySummary(
                      lead:
                          'This clip is from 2019, when the old bridge was '
                          'taken down on purpose. The new one is open.',
                    ),
                  ),
                  card(
                    4,
                    'They are giving away phones, just sign up with your card.',
                    storySummary(
                      status: StoryStatus.STORY_STATUS_DISPUTED,
                      lead: 'The company says it runs no such offer.',
                      leadSource: '',
                      reason: StoryReason.STORY_REASON_SCAM_OR_FAKE,
                    ),
                  ),
                  card(
                    5,
                    'Can you believe this?',
                    null,
                    quoting: storySummary(
                      lead: 'The bridge in the clip was replaced in 2020.',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
    looks: [...kScreenLooks, kPhoneLargeText],
  );

  pictureScreen('full_story_page', (tester, look) {
    pb.NoteToRate waiting(
      int i,
      String post,
      pb.StoryNode node, {
      int media = 0,
    }) => pb.NoteToRate(
      node: node,
      storyId: 's$i',
      postId: '$i'.padLeft(19, '0'),
      postAuthor: common.AuthorSnapshot(
        userId: 'u$i',
        handle: 'alice',
        displayName: 'Alice Rao',
      ),
      postText: post,
      postMediaCount: media,
    );
    repo.toRatePages[''] = pb.ListNotesToRateResponse(
      notes: [
        waiting(
          1,
          'They are giving away phones, just sign up with your card.',
          repo.detail.pending.first,
          media: 2,
        ),
        waiting(
          2,
          'The new bridge collapsed this morning!',
          storyNode('n3', summary: 'The bridge was closed for repairs.')
            ..reason = StoryReason.STORY_REASON_MISSING_CONTEXT
            ..createdAt = Timestamp.fromDateTime(
              _now.subtract(const Duration(hours: 2)),
            ),
        ),
      ],
    );
    return show(tester, look, (_) => FullStoryScreen(now: _now));
  }, looks: [...kScreenLooks, kPhoneLargeText]);

  pictureScreen('full_story_quick_form', (tester, look) async {
    await show(
      tester,
      look,
      (context) => Center(
        child: TextButton(
          onPressed: () => showQuickFullStorySheet(
            context,
            repository: repo,
            postId: 'post1',
            onAnswer: (_) {},
          ),
          child: const Text('open'),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('quick-story-reason-oldClip')));
    await tester.pump();
    await tester.enterText(
      find.byKey(const ValueKey('quick-story-summary')),
      'This clip is from the 2019 floods, not from this week.',
    );
    // No caret: it blinks.
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
  }, looks: [...kScreenLooks, kPhoneLargeText]);

  Future<void> openNotes(WidgetTester tester, ScreenLook look) async {
    await show(
      tester,
      look,
      (context) => Center(
        child: TextButton(
          onPressed: () => showFullStorySheet(
            context,
            repository: repo,
            postId: 'post1',
            summary: repo.detail.summary,
            onAnswer: (_) {},
            now: _now,
          ),
          child: const Text('open'),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  pictureScreen(
    'full_story_notes',
    openNotes,
    looks: [...kScreenLooks, kPhoneLargeText],
  );

  pictureScreen('full_story_rating', (tester, look) async {
    repo.detail = StoryDetail(
      summary: storySummary(published: 0, pending: 2, title: ''),
      published: const [],
      pending: repo.detail.pending,
    );
    await openNotes(tester, look);
  });

  pictureScreen(
    'full_story_impact',
    (tester, look) => show(
      tester,
      look,
      (_) => SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            width: look.width > 600 ? 600 : look.width,
            child: SingleChildScrollView(
              child: Column(
                spacing: AppSpacing.md,
                children: [
                  const FullStoryImpact(userId: 'me', own: true),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: AppSpacing.md),
                    child: FullStoryInvitation(),
                  ),
                  for (final tier in ContributorTier.values.skip(1))
                    Wrap(
                      spacing: AppSpacing.sm,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ContributorBadge(tier: tier),
                        ContributorBadge(tier: tier, compact: true),
                      ],
                    ),
                  for (final type in const [
                    NotificationType.NOTIFICATION_TYPE_STORY_IMPACT_MILESTONE,
                    NotificationType.NOTIFICATION_TYPE_STORY_CONTEXT_ON_POST,
                    NotificationType.NOTIFICATION_TYPE_STORY_NOTE_PUBLISHED,
                    NotificationType.NOTIFICATION_TYPE_STORY_NOTE_DECLINED,
                  ])
                    NotificationRow(
                      notification: notifications.Notification(
                        id: type.name,
                        type: type,
                        milestone: Int64(250),
                        createdAt: Timestamp.fromDateTime(
                          _now.subtract(const Duration(minutes: 20)),
                        ),
                      ),
                      unread: true,
                      now: _now,
                      onTap: () {},
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
    looks: [...kScreenLooks, kPhoneLargeText],
  );
}
