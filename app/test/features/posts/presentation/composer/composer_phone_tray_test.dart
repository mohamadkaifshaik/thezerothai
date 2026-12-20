import 'dart:async';
import 'dart:typed_data';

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

import '../../../../support/fixtures/media_fixtures.dart';

class MockPostsRepository extends Mock implements PostsRepository {}

class MockAuthBloc extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

class MockOnboardingBloc extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

/// A photo library of [count] photos tagged 'a', 'b', ...: the composer's
/// fake processor reads the tag from the first byte. Thumbnails are null so
/// the strip draws its placeholder (no image decoding in a widget test).
class FakeRecentPhotos implements RecentPhotosSource {
  FakeRecentPhotos({
    this.state = RecentPhotosAccess.granted,
    this.afterRequest = RecentPhotosAccess.granted,
    int count = 5,
  }) : photos = [
         for (var i = 0; i < count; i++)
           RecentPhoto(
             id: 'p$i',
             loadThumbnail: () async => null,
             loadBytes: () async => imageBytes(String.fromCharCode(97 + i)),
           ),
       ];

  RecentPhotosAccess state;
  final RecentPhotosAccess afterRequest;
  final List<RecentPhoto> photos;
  int requests = 0;
  int manages = 0;
  int settings = 0;

  @override
  Future<RecentPhotosAccess> access() async => state;

  @override
  Future<RecentPhotosAccess> requestAccess() async {
    requests++;
    return state = afterRequest;
  }

  @override
  Future<List<RecentPhoto>> recent({int count = 30}) async =>
      photos.take(count).toList();

  @override
  Future<void> manageLimited() async => manages++;

  @override
  Future<void> openSettings() async => settings++;
}

class FakeCamera implements CameraPhotoService {
  Uint8List? next;
  int shots = 0;

  @override
  Future<Uint8List?> takePhoto() async {
    shots++;
    return next;
  }
}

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
    Size size = const Size(390, 844),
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

  // The open tray shows the strip's first photos on the reference phone.
  Future<void> tapRecent(WidgetTester tester, int n) async {
    await tester.tap(recentPhoto(n));
    await tester.pumpAndSettle();
  }

  group('identity and header', () {
    testWidgets('shows the handle and a back arrow', (tester) async {
      await open(tester);
      expect(find.text('@kaif.dev'), findsOneWidget);
      expect(find.byTooltip('Close'), findsOneWidget);
      // The phone composer waits for a tap before raising the keyboard, so
      // the tray is in view.
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.focusNode?.hasFocus ?? false, isFalse);
    });
  });

  group('tray', () {
    testWidgets('open on a tall phone, with named tiles', (tester) async {
      await open(tester);
      for (final label in ['Gallery', 'Video', 'GIF', 'Poll', 'Article']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.bySemanticsLabel('Hide attachments'), findsOneWidget);
    });

    testWidgets('the handle folds and unfolds it', (tester) async {
      await open(tester);
      await tester.tap(find.bySemanticsLabel('Hide attachments'));
      await tester.pumpAndSettle();
      expect(find.text('Gallery'), findsNothing);
      // Folded, the tools stay one tap away.
      expect(find.byTooltip('Add photos'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Show all attachments'));
      await tester.pumpAndSettle();
      expect(find.text('Gallery'), findsOneWidget);
    });

    testWidgets('starts folded on a short phone and at large text', (
      tester,
    ) async {
      await open(tester, size: const Size(360, 640));
      expect(find.bySemanticsLabel('Show all attachments'), findsOneWidget);
      await open(tester, textScale: 1.5);
      expect(find.bySemanticsLabel('Show all attachments'), findsOneWidget);
    });

    testWidgets('folds when a poll is added', (tester) async {
      await open(tester);
      await tester.tap(find.byTooltip('Add poll'));
      await tester.pumpAndSettle();
      expect(find.text('Gallery'), findsNothing);
      expect(find.bySemanticsLabel('Show all attachments'), findsOneWidget);
    });

    testWidgets('a short phone puts the settings in the chips row', (
      tester,
    ) async {
      await open(tester, size: const Size(360, 640));
      final reply = tester.getCenter(find.text('Everyone can reply'));
      final hashtag = tester.getCenter(find.byTooltip('Add hashtag'));
      expect(reply.dy, hashtag.dy);
      expect(reply.dx, lessThan(hashtag.dx));
    });
  });

  group('label pill', () {
    testWidgets('picks a label from the sheet and shows it', (tester) async {
      await open(tester);
      // The last pill of the settings row: scrolled into view first.
      await tester.ensureVisible(find.bySemanticsLabel('Add a label'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Add a label'));
      await tester.pumpAndSettle();
      expect(find.text('Label this post'), findsOneWidget);
      await tester.tap(find.text('Opinion').last);
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Label: Opinion'), findsOneWidget);
    });
  });

  group('recent photos strip', () {
    testWidgets('absent without a photo library (web and desktop)', (
      tester,
    ) async {
      await open(tester);
      expect(find.text('Recent'), findsNothing);
      expect(find.text('See your recent photos here'), findsNothing);
    });

    testWidgets('asks for access, then shows the photos', (tester) async {
      final recent = FakeRecentPhotos(state: RecentPhotosAccess.denied);
      await open(tester, recent: recent);
      expect(find.text('See your recent photos here'), findsOneWidget);
      expect(recentPhoto(1), findsNothing);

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
      await tester.tap(find.bySemanticsLabel('Choose which photos to share'));
      await tester.pumpAndSettle();
      expect(recent.manages, 1);
    });

    testWidgets('with a photo in, the Video tile says why it is off', (
      tester,
    ) async {
      await open(tester, recent: FakeRecentPhotos());
      await tapRecent(tester, 1);
      // Photos and a video cannot share a post: the Video tile says so.
      await tester.tap(find.text('Video'));
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsOneWidget);
    });
  });

  group('camera', () {
    testWidgets('the Camera tile adds the shot', (tester) async {
      final camera = FakeCamera()..next = imageBytes('z');
      await open(tester, camera: camera, recent: FakeRecentPhotos());
      expect(find.text('Camera'), findsWidgets);
      await tester.tap(find.byTooltip('Take a photo').first);
      await tester.pumpAndSettle();
      expect(camera.shots, 1);
      expect(find.byType(AttachmentTile), findsOneWidget);
    });

    testWidgets('a cancelled shot adds nothing', (tester) async {
      final camera = FakeCamera();
      await open(tester, camera: camera);
      await tester.tap(find.byTooltip('Take a photo').first);
      await tester.pumpAndSettle();
      expect(camera.shots, 1);
      expect(find.byType(AttachmentTile), findsNothing);
    });
  });
}
