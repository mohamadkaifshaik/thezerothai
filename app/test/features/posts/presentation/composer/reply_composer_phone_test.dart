import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/app/session_wiring.dart' show UnexpectedErrorReporter;
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/media/data/image/gif_source.dart';
import 'package:dzeroth/features/media/data/image/image_picker_service.dart';
import 'package:dzeroth/features/media/data/upload/media_repository.dart';
import 'package:dzeroth/features/media/domain/image_processor.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/posts/data/posts_repository.dart';
import 'package:dzeroth/features/posts/presentation/composer/reply_composer_screen.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:dzeroth/shared/widgets/user/verified_badge.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/fixtures/media_fixtures.dart';
import '../../../../support/fixtures/posts_fixtures.dart';
import '../../../../support/helpers/verified_ticks.dart';

class _Posts extends Mock implements PostsRepository {}

class _Onboarding extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

// The phone reply page (screen 42, 390 dp).
void main() {
  setUpAll(registerMediaFallbacks);

  late _Posts posts;
  late FakeImagePicker picker;
  late GoRouter router;

  setUp(() {
    stubPhotoGallery();
    posts = _Posts();
    picker = FakeImagePicker();
    when(() => posts.subFeatureEnabled(any())).thenReturn(true);
    when(() => posts.removedPosts).thenAnswer((_) => const Stream.empty());
    when(() => posts.getPost(any()))
        .thenAnswer((_) async => postView(1, text: 'Ship it #today with @fan'));
  });

  Future<void> open(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    final onboarding = _Onboarding();
    whenListen(
      onboarding,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(
        status: OnboardingStatus.ready,
        profile: identity.Profile(userId: 'me', handle: 'me'),
        enabledFeatures: const {'posts', 'replies', 'media', 'gif'},
      ),
    );
    router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: Text('Timeline')),
        ),
        GoRoute(
          path: '/c',
          builder: (_, _) => ReplyComposerScreen(postId: postId(1)),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<PostsRepository>.value(value: posts),
          RepositoryProvider<MediaRepository>.value(
            value: MockMediaRepository(),
          ),
          RepositoryProvider<ImagePickerService>.value(value: picker),
          RepositoryProvider<ImageProcessor>.value(value: FakeImageProcessor()),
          RepositoryProvider<GifSource>.value(value: FakeGifSource()),
          RepositoryProvider<GifPreparer>.value(value: FakeGifPreparer()),
          RepositoryProvider<UnexpectedErrorReporter>.value(
            value: (error, stack) {},
          ),
        ],
        child: BlocProvider<OnboardingBloc>.value(
          value: onboarding,
          child: MaterialApp.router(routerConfig: router, theme: appLightTheme),
        ),
      ),
    );
    unawaited(router.push('/c'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  Finder pill(String label) => find.widgetWithText(AppPillButton, label);

  testWidgets('header: close, title, Reply pill off until there is text', (
    tester,
  ) async {
    await open(tester);
    final header = tester.getRect(find.byKey(const ValueKey('reply-header')));
    expect(header.height, AppReplyPage.headerHeight);
    expect(find.byTooltip('Close'), findsOneWidget);
    expect(find.text('Reply'), findsNWidgets(2), reason: 'title and pill');
    expect(tester.widget<AppPillButton>(pill('Reply')).onPressed, isNull);
    expect(tester.getSize(pill('Reply')).height, greaterThanOrEqualTo(40));
    await tester.enterText(find.byType(TextField), 'On my way');
    await tester.pump();
    expect(tester.widget<AppPillButton>(pill('Reply')).onPressed, isNotNull);
  });

  testWidgets('a photo alone enables Reply', (tester) async {
    await open(tester);
    await pickPhotos(tester, picker, ['a']);
    expect(tester.widget<AppPillButton>(pill('Reply')).onPressed, isNotNull);
  });

  testWidgets('Reply reads Sending... while it goes', (tester) async {
    final done = Completer<pb.PostView>();
    when(
      () => posts.createPost(
        idempotencyKey: any(named: 'idempotencyKey'),
        text: any(named: 'text'),
        replyToPostId: any(named: 'replyToPostId'),
        mediaIds: any(named: 'mediaIds'),
        mediaAltTexts: any(named: 'mediaAltTexts'),
      ),
    ).thenAnswer((_) => done.future);
    await open(tester);
    await tester.enterText(find.byType(TextField), 'Hello');
    await tester.pump();
    await tester.tap(pill('Reply'));
    await tester.pump();
    expect(find.text('Sending…'), findsOneWidget);
    expect(tester.widget<AppPillButton>(pill('Sending…')).onPressed, isNull);
    done.complete(postView(2, text: 'Hello'));
    await tester.pumpAndSettle();
    expect(find.text('Timeline'), findsOneWidget, reason: 'popped back');
  });

  testWidgets('the answered post: rail, who and "Replying to"', (tester) async {
    await open(tester);
    final target = find.byKey(const ValueKey('reply-target'));
    expect(
      find.descendant(of: target, matching: find.text('@hu1')),
      findsOneWidget,
    );
    expect(find.text('Replying to @hu1'), findsOneWidget);
    final rail = tester.getRect(find.byKey(const ValueKey('reply-rail')));
    expect(rail.width, AppThread.railWidth);
    // The rail runs down to the viewer's avatar row.
    final field = tester.getRect(find.byType(TextField));
    expect(rail.bottom, lessThanOrEqualTo(field.top));
    expect(rail.height, greaterThan(AppThread.railGap));
    final text = tester.widget<RichText>(
      find.descendant(
        of: target,
        matching: find.textContaining('Ship it', findRichText: true),
      ),
    );
    expect(text.maxLines, AppReplyPage.targetMaxLines);
  });

  // An article post carries its cover in `media` and its title as the text
  // (or a caption): the page shows the article card, as the feed does.
  group('an article post', () {
    const title = 'Dzeroth want to become Google of social media';
    void stubArticle({String text = 'what suroj'}) {
      final view = postView(1, text: text);
      view.post.media.add(
        common.MediaRef(mediaId: 'cover', thumbUrl: 'https://t/cover'),
      );
      view.post.article = pb.ArticlePreview(
        articleId: 'a1',
        title: title,
        excerpt: 'conglomerate Alphabet Inc. in 2015',
        readMinutes: 2,
      );
      when(() => posts.getPost(any())).thenAnswer((_) async => view);
    }

    final target = find.byKey(const ValueKey('reply-target'));

    testWidgets('shows its article card, not the bare cover', (tester) async {
      stubArticle();
      await open(tester);
      Finder inTarget(Finder finder) =>
          find.descendant(of: target, matching: finder);
      expect(inTarget(find.text('what suroj')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('reply-target-article')),
        findsOneWidget,
      );
      expect(inTarget(find.text('ARTICLE · 2 MIN READ')), findsOneWidget);
      expect(inTarget(find.text(title)), findsOneWidget);
      expect(
        inTarget(find.text('conglomerate Alphabet Inc. in 2015')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('reply-target-media')), findsNothing);

      // The card does not open the article: the draft stays.
      await tester.tap(inTarget(find.text(title)));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('reply-target')), findsOneWidget);
    });

    testWidgets('a caption that is the title is shown once', (tester) async {
      stubArticle(text: title);
      await open(tester);
      expect(
        find.descendant(of: target, matching: find.text(title)),
        findsOneWidget,
      );
    });
  });

  // The answered post's author: the tick after the name, before the handle
  // and time; a long name gives way, the tick stays.
  group('the verified tick', () {
    void stubParent({
      String name = 'Hana',
      bool brand = false,
      bool subscriber = false,
    }) {
      final view = postView(1, text: 'Ship it');
      view.post.author.displayName = name;
      withTick(view.post.author, brand: brand, subscriber: subscriber);
      when(() => posts.getPost(any())).thenAnswer((_) async => view);
    }

    final target = find.byKey(const ValueKey('reply-target'));

    for (final (brand, subscriber, kind) in kTickCases) {
      testWidgets(tickCaseName(brand, subscriber, kind), (tester) async {
        stubParent(brand: brand, subscriber: subscriber);
        await open(tester);
        expect(shownTick(tester, within: target), kind);
      });
    }

    testWidgets('a long name gives way to the tick', (tester) async {
      const long =
          'A very long display name that would fill the whole line and more';
      stubParent(name: long, subscriber: true);
      await open(tester);
      expect(tester.takeException(), isNull);
      expectTickAfterName(tester, find.text(long), 390);
      final tick = tester.getRect(find.byType(VerifiedBadge));
      expect(tick.right, lessThanOrEqualTo(tester.getRect(target).right));
    });
  });

  group('counter', () {
    Text counter(WidgetTester tester, String shown) =>
        tester.widget<Text>(find.text(shown));

    testWidgets('what is left, amber from 20, then red', (tester) async {
      await open(tester);
      await tester.enterText(find.byType(TextField), 'abc');
      await tester.pump();
      expect(
        counter(tester, '277').style?.color,
        appLightTheme.colorScheme.onSurfaceVariant,
      );
      await tester.enterText(find.byType(TextField), 'x' * 261);
      await tester.pump();
      expect(counter(tester, '19').style?.color, AppPalette.amberOnLight);
      await tester.enterText(find.byType(TextField), 'x' * 281);
      await tester.pump();
      expect(counter(tester, '-1').style?.color, AppPalette.danger);
      expect(find.bySemanticsLabel('Characters over the limit: 1'), findsOne);
    });
  });

  testWidgets('toolbar: photo, GIF badge, counter under a hairline', (
    tester,
  ) async {
    await open(tester);
    expect(find.byTooltip('Add photos'), findsOneWidget);
    expect(find.byTooltip('Add a GIF'), findsOneWidget);
    expect(find.text('GIF'), findsOneWidget);
    final bar = tester.getRect(find.byKey(const ValueKey('reply-footer')));
    expect(
      tester.getSize(find.byTooltip('Add photos')).width,
      greaterThanOrEqualTo(AppReplyPage.toolTarget),
    );
    expect(tester.getRect(find.text('280')).bottom, lessThan(bar.bottom));
  });

  testWidgets('photo preview: 180 dp, remove and + ALT', (tester) async {
    await open(tester);
    await pickPhotos(tester, picker, ['a']);
    final remove = find.byTooltip('Remove photo 1');
    expect(remove, findsOneWidget);
    expect(find.text('+ ALT'), findsOneWidget);
    final tile = find.bySemanticsLabel('Photo 1 of 1');
    expect(tester.getSize(tile).height, AppReplyPage.photoHeight);
    final field = tester.getRect(find.byType(TextField));
    expect(tester.getSize(tile).width, closeTo(field.width, 0.5));
    await tester.tap(remove);
    await tester.pumpAndSettle();
    expect(find.text('+ ALT'), findsNothing);
    expect(find.bySemanticsLabel('Photo 1 of 1'), findsNothing);
  });

  group('discard sheet', () {
    testWidgets('Keep editing keeps the text; Discard leaves', (tester) async {
      await open(tester);
      await tester.enterText(find.byType(TextField), 'Keep this');
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Discard reply?'), findsOneWidget);
      expect(find.text('Your reply won’t be saved.'), findsOneWidget);
      expect(
        tester.getSize(find.widgetWithText(AppPillButton, 'Discard')).height,
        AppReplyPage.actionHeight,
      );
      expect(
        tester
            .getSize(find.widgetWithText(AppPillButton, 'Keep editing'))
            .height,
        AppReplyPage.actionHeight,
      );
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(find.text('Keep this'), findsOneWidget);
      expect(find.text('Discard reply?'), findsNothing);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(find.text('Timeline'), findsOneWidget);
    });

    testWidgets('an empty reply closes without asking', (tester) async {
      await open(tester);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Discard reply?'), findsNothing);
      expect(find.text('Timeline'), findsOneWidget);
    });
  });
}
