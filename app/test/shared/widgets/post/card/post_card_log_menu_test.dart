import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/moderation/data/moderation_repository.dart';
import 'package:dzeroth/features/moderation/domain/content_challenges_feature_flag.dart';
import 'package:dzeroth/features/moderation/presentation/post_mod_log_sheet.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/moderation/v1/challenges.pb.dart';
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pbenum.dart';
import 'package:dzeroth/shared/widgets/post/card/post_card.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockOnboardingBloc extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

class _MockGraphRepository extends Mock implements GraphRepository {}

class _MockModeration extends Mock implements ModerationRepository {}

/// The menu of a post with a label opens its log; every other menu is as it
/// was.
void main() {
  late _MockModeration moderation;

  setUp(() {
    moderation = _MockModeration();
    when(() => moderation.postLog(any()))
        .thenAnswer((_) async => GetPostModLogResponse());
  });

  Future<void> openMenu(
    WidgetTester tester, {
    required ContentLabel label,
    bool on = true,
  }) async {
    final onboarding = _MockOnboardingBloc();
    whenListen(
      onboarding,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(
        status: OnboardingStatus.ready,
        enabledFeatures: {'posts', if (on) kFeatureContentChallenges},
      ),
    );
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<GraphRepository>.value(
            value: _MockGraphRepository(),
          ),
          RepositoryProvider<ModerationRepository>.value(value: moderation),
        ],
        child: BlocProvider<OnboardingBloc>.value(
          value: onboarding,
          child: MaterialApp(
            theme: appLightTheme,
            home: Scaffold(
              body: SingleChildScrollView(
                child: PostCard(
                  view: pb.PostView(
                    post: pb.Post(
                      postId: '42',
                      kind: PostKind.POST_KIND_POST,
                      text: 'Bridge down',
                      contentLabel: label,
                      author: common.AuthorSnapshot(
                        userId: 'u1',
                        handle: 'alice',
                      ),
                    ),
                  ),
                  now: DateTime(2026, 12, 23),
                  viewerUserId: 'me',
                  reportsEnabled: true,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    expect(find.text('Report post'), findsOneWidget);
  }

  testWidgets('a labelled post: the entry opens its log', (tester) async {
    await openMenu(tester, label: ContentLabel.CONTENT_LABEL_RUMOR);
    await tester.tap(find.text(kPostLogTitle));
    await tester.pumpAndSettle();
    expect(find.byType(PostLogSheet), findsOneWidget);
    verify(() => moderation.postLog('42')).called(1);
  });

  testWidgets('no label, or the feature off: no entry and no read', (
    tester,
  ) async {
    await openMenu(tester, label: ContentLabel.CONTENT_LABEL_UNSPECIFIED);
    expect(find.text(kPostLogTitle), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await openMenu(tester, label: ContentLabel.CONTENT_LABEL_FACT, on: false);
    expect(find.text(kPostLogTitle), findsNothing);
    verifyNever(() => moderation.postLog(any()));
  });
}
