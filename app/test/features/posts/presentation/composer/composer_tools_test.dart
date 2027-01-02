import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:dzeroth/core/icons/dz_icons.dart';

import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/app/session_wiring.dart' show UnexpectedErrorReporter;
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_event.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_state.dart';
import 'package:dzeroth/features/engagement/domain/engagement_feature_flag.dart';
import 'package:dzeroth/features/media/data/image/gif_source.dart';
import 'package:dzeroth/features/media/data/image/image_picker_service.dart';
import 'package:dzeroth/features/media/data/image/recent_photos_source.dart';
import 'package:dzeroth/features/media/data/upload/media_repository.dart';
import 'package:dzeroth/features/media/domain/image_processor.dart';
import 'package:dzeroth/features/media/domain/media_feature_flag.dart';
import 'package:dzeroth/features/media/presentation/widgets/attachment_grid.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/posts/data/posts_repository.dart';
import 'package:dzeroth/features/posts/domain/composer_attachment_rules.dart';
import 'package:dzeroth/features/posts/domain/content_label.dart';
import 'package:dzeroth/features/posts/domain/posts_feature_flag.dart';
import 'package:dzeroth/features/posts/domain/reply_audience.dart';
import 'package:dzeroth/features/posts/presentation/composer/composer_screen.dart';
import 'package:dzeroth/features/posts/presentation/drafts/pending_posts_cubit.dart';
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/fakes/fake_recent_photos.dart';
import '../../../../support/fixtures/media_fixtures.dart';
import '../../../../support/helpers/composer_tools.dart';

class MockPostsRepository extends Mock implements PostsRepository {}

class MockAuthBloc extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

class MockOnboardingBloc extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

void main() {
  setUpAll(registerMediaFallbacks);

  late MockPostsRepository posts;
  late MockMediaRepository media;
  late FakeImagePicker picker;
  late MockAuthBloc authBloc;
  late MockOnboardingBloc onboardingBloc;
  late PendingPostsCubit pending;

  setUp(() {
    stubPhotoGallery();
    posts = MockPostsRepository();
    media = MockMediaRepository();
    picker = FakeImagePicker();
    authBloc = MockAuthBloc();
    onboardingBloc = MockOnboardingBloc();
    pending = PendingPostsCubit();
    whenListen(
      authBloc,
      const Stream<AuthState>.empty(),
      initialState: const AuthState(status: AuthStatus.authenticated),
    );
    when(() => posts.subFeatureEnabled(any())).thenReturn(true);
  });

  tearDown(() => pending.close());

  Future<void> open(
    WidgetTester tester, {
    RecentPhotosSource? recent,
    CameraPhotoService? camera,
    Size size = const Size(390, 960),
    double textScale = 1,
  }) async {
    whenListen(
      onboardingBloc,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(
        status: OnboardingStatus.ready,
        profile: identity.Profile(userId: 'me', handle: 'kaif.dev'),
        enabledFeatures: const {
          kFeaturePosts,
          kFeatureMedia,
          kFeatureEngagement,
          kFeaturePolls,
          kFeatureGif,
          kFeatureScheduledPosts,
          kFeatureReplyAudience,
          kFeatureContentLabels,
        },
      ),
    );
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => const Scaffold(body: Text('home page')),
        ),
        GoRoute(
          path: '/compose',
          builder: (context, state) => const ComposerScreen(),
        ),
      ],
    );
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<PostsRepository>.value(value: posts),
          RepositoryProvider<MediaRepository>.value(value: media),
          RepositoryProvider<ImagePickerService>.value(value: picker),
          RepositoryProvider<ImageProcessor>.value(value: FakeImageProcessor()),
          RepositoryProvider<GifSource>.value(value: FakeGifSource()),
          RepositoryProvider<GifPreparer>.value(value: FakeGifPreparer()),
          RepositoryProvider<UnexpectedErrorReporter>.value(
            value: (error, stack) {},
          ),
          if (recent != null)
            RepositoryProvider<RecentPhotosSource>.value(value: recent),
          if (camera != null)
            RepositoryProvider<CameraPhotoService>.value(value: camera),
        ],
        child: MultiBlocProvider(
          providers: [
            BlocProvider<AuthBloc>.value(value: authBloc),
            BlocProvider<OnboardingBloc>.value(value: onboardingBloc),
            BlocProvider<PendingPostsCubit>.value(value: pending),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            theme: appLightTheme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(textScale)),
              child: child!,
            ),
          ),
        ),
      ),
    );
    unawaited(router.push('/compose'));
    await tester.pumpAndSettle();
  }

  Finder recentPhoto(int n) =>
      find.bySemanticsLabel(RegExp('^Recent photo $n(,|\$)'));

  Future<void> tapRecent(WidgetTester tester, int n) async {
    await tester.tap(recentPhoto(n));
    await tester.pumpAndSettle();
  }

  Future<void> openPhotos(WidgetTester tester) async {
    await addMedia(tester, 'Photos');
  }

  group('one row of tools', () {
    testWidgets('opens ready to type, with every tool in one row', (
      tester,
    ) async {
      await open(tester);
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.focusNode?.hasFocus, isTrue);
      final row = [
        for (final tip in [
          'Add photos or video',
          'Add poll',
          'Add emoji',
          'Schedule post',
          'Write an article',
        ])
          tester.getRect(find.byTooltip(tip)),
      ];
      expect(row.map((r) => r.center.dy.round()).toSet(), hasLength(1));
      for (var i = 1; i < row.length; i++) {
        expect(row[i].left, greaterThanOrEqualTo(row[i - 1].right));
      }
    });

    testWidgets('the keyboard lifts the tools, the words stay above them', (
      tester,
    ) async {
      await open(tester, size: const Size(390, 844));
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      final tool = tester.getRect(find.byTooltip('Add emoji'));
      expect(tool.bottom, lessThanOrEqualTo(844 - 300));
      expect(tool.bottom, greaterThan(844 - 300 - 56));
      expect(
        tester.getRect(find.byType(TextField)).bottom,
        lessThanOrEqualTo(tool.top),
      );
    });

    testWidgets('the photo tool opens the recent photos in place of the '
        'keyboard; the words close them', (tester) async {
      await open(tester, recent: FakeRecentPhotos());
      expect(find.text('Recent'), findsNothing);
      await openPhotos(tester);
      expect(find.text('Recent'), findsOneWidget);
      // As tall as the photos, no more: the rest is for the words.
      expect(tester.getRect(find.text('Recent')).top, greaterThan(960 - 200));
      final focus = tester.widget<TextField>(find.byType(TextField)).focusNode!;
      expect(focus.hasFocus, isFalse, reason: 'no keyboard over the photos');
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      expect(find.text('Recent'), findsNothing);
      expect(focus.hasFocus, isTrue);
    });

    testWidgets('the photos fit a small phone at twice the text size', (
      tester,
    ) async {
      await open(
        tester,
        recent: FakeRecentPhotos(),
        size: const Size(320, 640),
        textScale: 2,
      );
      await openPhotos(tester);
      expect(find.text('Recent'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Back closes the photos first, then leaves', (tester) async {
      await open(tester, recent: FakeRecentPhotos());
      await openPhotos(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Recent'), findsNothing);
      expect(find.byType(ComposerScreen), findsOneWidget);
      // Nothing typed: the next Back leaves.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('home page'), findsOneWidget);
    });

    testWidgets('who can reply and the label sit above the words', (
      tester,
    ) async {
      await open(tester);
      expect(
        tester.getRect(composerPill(DzIcons.reply)).bottom,
        lessThan(tester.getRect(find.byType(TextField)).top),
      );
    });
  });

  group('label', () {
    testWidgets('is at the foot of who can reply; once chosen it has a pill', (
      tester,
    ) async {
      await open(tester);
      expect(composerPill(DzIcons.tag), findsNothing);
      await tester.tap(composerPill(DzIcons.reply));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Label this post'));
      await tester.pumpAndSettle();
      expect(find.text('Who can reply?'), findsNothing);
      expect(find.text('Label this post'), findsOneWidget);
      await tester.tap(find.text('Opinion').last);
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Label: Opinion'), findsOneWidget);
    });
  });

  group('recent photos', () {
    testWidgets('without the strip (Android, web, desktop) the tool opens '
        'the picker', (tester) async {
      await open(tester);
      await openPhotos(tester);
      expect(picker.calls, 1);
      expect(find.text('Recent'), findsNothing);
    });

    testWidgets('asks for access, then shows the photos', (tester) async {
      final recent = FakeRecentPhotos(state: RecentPhotosAccess.denied);
      await open(tester, recent: recent);
      await openPhotos(tester);
      expect(find.text('See your recent photos here'), findsOneWidget);
      expect(recentPhoto(1), findsNothing);
      // The whole library is there without that access.
      expect(find.text('All photos'), findsOneWidget);

      await tester.tap(find.text('Allow'));
      await tester.pumpAndSettle();
      expect(recent.requests, 1);
      expect(find.text('Recent'), findsOneWidget);
      expect(recentPhoto(1), findsOneWidget);
      expect(find.text('All photos'), findsOneWidget);
    });

    testWidgets('refused twice: offers the settings instead', (tester) async {
      final recent = FakeRecentPhotos(
        state: RecentPhotosAccess.denied,
        afterRequest: RecentPhotosAccess.denied,
      );
      await open(tester, recent: recent);
      await openPhotos(tester);
      await tester.tap(find.text('Allow'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open settings'));
      await tester.pumpAndSettle();
      expect(recent.settings, 1);
    });

    testWidgets('tapping photos attaches them in order, with numbers', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await open(tester, recent: FakeRecentPhotos());
      await openPhotos(tester);

      await tapRecent(tester, 1);
      await tapRecent(tester, 3);
      expect(find.byType(AttachmentTile), findsNWidgets(2));
      expect(
        find.bySemanticsLabel('Recent photo 1, attached as photo 1'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Recent photo 3, attached as photo 2'),
        findsOneWidget,
      );
      expect(find.text('2 selected'), findsOneWidget);
      // A strip pick never opens the editor by itself.
      expect(find.text('Edit image'), findsNothing);

      // Tapping a chosen photo takes it off; the other moves up.
      await tapRecent(tester, 1);
      expect(find.byType(AttachmentTile), findsOneWidget);
      expect(
        find.bySemanticsLabel('Recent photo 3, attached as photo 1'),
        findsOneWidget,
      );
      expect(find.text('1 selected'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('removing the tile in the post clears the badge', (
      tester,
    ) async {
      await open(tester, recent: FakeRecentPhotos());
      await openPhotos(tester);
      await tapRecent(tester, 2);
      await tester.ensureVisible(find.byTooltip('Remove photo 1'));
      await tester.tap(find.byTooltip('Remove photo 1'));
      await tester.pumpAndSettle();
      expect(find.byType(AttachmentTile), findsNothing);
      expect(find.bySemanticsLabel('Recent photo 2'), findsOneWidget);
    });

    testWidgets('limited access offers Manage', (tester) async {
      // Two shared photos: the Manage tile follows them in view.
      final recent = FakeRecentPhotos(
        state: RecentPhotosAccess.limited,
        count: 2,
      );
      await open(tester, recent: recent);
      await openPhotos(tester);
      await tester.tap(find.bySemanticsLabel('Choose which photos to share'));
      await tester.pumpAndSettle();
      expect(recent.manages, 1);
    });

    testWidgets('the panel leads to a video and a GIF, until a photo is in', (
      tester,
    ) async {
      await open(tester, recent: FakeRecentPhotos());
      await openPhotos(tester);
      expect(find.widgetWithText(AppPillButton, 'Video'), findsOneWidget);
      expect(find.widgetWithText(AppPillButton, 'GIF'), findsOneWidget);
      await tapRecent(tester, 1);
      expect(find.widgetWithText(AppPillButton, 'Video'), findsNothing);
      expect(find.widgetWithText(AppPillButton, 'GIF'), findsNothing);
    });
  });

  group('camera', () {
    testWidgets('the Camera tile adds the shot', (tester) async {
      final camera = FakeCamera()..next = imageBytes('z');
      await open(tester, camera: camera, recent: FakeRecentPhotos());
      await openPhotos(tester);
      await tester.tap(find.bySemanticsLabel('Take a photo'));
      await tester.pumpAndSettle();
      expect(camera.shots, 1);
      expect(find.byType(AttachmentTile), findsOneWidget);
    });

    testWidgets('a cancelled shot adds nothing', (tester) async {
      final camera = FakeCamera();
      await open(tester, camera: camera, recent: FakeRecentPhotos());
      await openPhotos(tester);
      await tester.tap(find.bySemanticsLabel('Take a photo'));
      await tester.pumpAndSettle();
      expect(camera.shots, 1);
      expect(find.byType(AttachmentTile), findsNothing);
    });

    testWidgets('without the strip (Android) Camera is in the menu', (
      tester,
    ) async {
      final camera = FakeCamera()..next = imageBytes('z');
      await open(tester, camera: camera);
      await addMedia(tester, 'Camera');
      expect(camera.shots, 1);
      expect(picker.calls, 0);
      expect(find.byType(AttachmentTile), findsOneWidget);
    });
  });
}
