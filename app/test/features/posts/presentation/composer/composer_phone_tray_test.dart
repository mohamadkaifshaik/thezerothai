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
    // Tall enough for the whole tray, the recent photos included.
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

  // The open tray shows the strip's first photos on the reference phone.
  Future<void> tapRecent(WidgetTester tester, int n) async {
    await tester.tap(recentPhoto(n));
    await tester.pumpAndSettle();
  }

  // The keyboard, as the phone reports it: a bottom inset.
  Future<void> keyboard(WidgetTester tester, double height) async {
    tester.view.viewInsets = FakeViewPadding(bottom: height);
    addTearDown(tester.view.resetViewInsets);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
  }

  // The bar that rides on the keyboard or the tray: where its # chip is.
  double barY(WidgetTester tester) =>
      tester.getCenter(find.byTooltip('Add hashtag')).dy;

  group('identity and header', () {
    testWidgets('opens ready to type, with the handle and a back arrow', (
      tester,
    ) async {
      await open(tester);
      expect(find.text('@kaif.dev'), findsOneWidget);
      expect(find.byTooltip('Close'), findsOneWidget);
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.focusNode?.hasFocus, isTrue);
    });
  });

  group('keyboard and tray share one panel', () {
    testWidgets('no keyboard: the tray rests in the panel, with named tiles', (
      tester,
    ) async {
      await open(tester);
      for (final label in ['Gallery', 'Video', 'GIF', 'Poll', 'Article']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.byTooltip('Show keyboard'), findsOneWidget);
    });

    testWidgets('the keyboard takes the tray\'s place; the bar sits on it', (
      tester,
    ) async {
      await open(tester, size: const Size(390, 844));
      await keyboard(tester, 300);
      expect(find.text('Gallery'), findsNothing);
      expect(find.byTooltip('Show attachments'), findsOneWidget);
      // The bar rides on the keyboard, and the text stays above the bar.
      final bar = tester.getRect(find.byTooltip('Add hashtag'));
      expect(bar.bottom, lessThanOrEqualTo(844 - 300));
      expect(bar.bottom, greaterThan(844 - 300 - 56));
      expect(
        tester.getRect(find.byType(TextField)).bottom,
        lessThanOrEqualTo(bar.top),
      );
    });

    testWidgets('+ swaps the keyboard for the tray, and back, in place', (
      tester,
    ) async {
      await open(tester, size: const Size(390, 844));
      await keyboard(tester, 300);
      final y = barY(tester);

      // + : the tray comes in at the keyboard's height as it goes.
      await tester.tap(find.byTooltip('Show attachments'));
      await tester.pump();
      expect(find.text('Gallery'), findsOneWidget);
      expect(barY(tester), y);
      await keyboard(tester, 0);
      expect(barY(tester), y, reason: 'the tray keeps the keyboard height');
      expect(find.text('Gallery'), findsOneWidget);
      // The text keeps its focus (and cursor) while the tray is up.
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.focusNode?.hasFocus, isTrue);

      // The keyboard button: the keyboard comes back over the same space.
      await tester.tap(find.byTooltip('Show keyboard'));
      await tester.pump();
      expect(barY(tester), y);
      await keyboard(tester, 300);
      expect(barY(tester), y);
      expect(find.text('Gallery'), findsNothing);
      expect(find.byTooltip('Show attachments'), findsOneWidget);
    });

    testWidgets('tapping the text brings the keyboard over the tray', (
      tester,
    ) async {
      await open(tester, size: const Size(390, 844));
      await keyboard(tester, 300);
      await tester.tap(find.byTooltip('Show attachments'));
      await keyboard(tester, 0);
      final y = barY(tester);
      await tester.tap(find.byType(TextField));
      await keyboard(tester, 300);
      expect(barY(tester), y);
      expect(find.text('Gallery'), findsNothing);
    });

    testWidgets('the handle closes the panel; + opens it again', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(find.bySemanticsLabel('Hide attachments'));
      await tester.pumpAndSettle();
      expect(find.text('Gallery'), findsNothing);
      // Closed, the bar rests at the bottom and the page reads in full.
      expect(barY(tester), greaterThan(960 - 60));
      await tester.tap(find.byTooltip('Show attachments'));
      await tester.pumpAndSettle();
      expect(find.text('Gallery'), findsOneWidget);
    });

    testWidgets('Back closes a tray opened with +, then asks to leave', (
      tester,
    ) async {
      await open(tester, size: const Size(390, 844));
      await keyboard(tester, 300);
      await tester.tap(find.byTooltip('Show attachments'));
      await keyboard(tester, 0);
      expect(find.text('Gallery'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Gallery'), findsNothing);
      expect(find.byType(ComposerScreen), findsOneWidget);
      // Nothing typed: the next Back leaves.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('home page'), findsOneWidget);
    });

    testWidgets('the post settings sit under the text, in the page', (
      tester,
    ) async {
      await open(tester);
      final reply = tester.getRect(find.text('Everyone can reply'));
      expect(
        reply.top,
        greaterThan(tester.getRect(find.byType(TextField)).bottom),
      );
      expect(
        reply.bottom,
        lessThan(tester.getRect(find.byTooltip('Add hashtag')).top),
      );
    });
  });

  group('label pill', () {
    testWidgets('picks a label from the sheet and shows it', (tester) async {
      await open(tester);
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
