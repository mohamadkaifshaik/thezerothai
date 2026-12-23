import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/app/session_wiring.dart' show UnexpectedErrorReporter;
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_event.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_state.dart';
import 'package:dzeroth/features/media/data/image/image_picker_service.dart';
import 'package:dzeroth/features/media/data/upload/media_repository.dart';
import 'package:dzeroth/features/media/domain/image_processor.dart';
import 'package:dzeroth/features/media/domain/media_feature_flag.dart';
import 'package:dzeroth/features/media/presentation/widgets/alt_text_editor.dart';
import 'package:dzeroth/features/media/presentation/widgets/attachment_grid.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor.dart';
import 'package:dzeroth/shared/widgets/primitives/inputs/app_form_header.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/posts/data/posts_repository.dart';
import 'package:dzeroth/features/posts/presentation/drafts/pending_posts_cubit.dart';
import 'package:dzeroth/features/posts/presentation/composer/composer_screen.dart';
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/fixtures/media_fixtures.dart';
import '../../../../support/fixtures/posts_fixtures.dart';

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
    when(
      () => posts.createPost(
        idempotencyKey: any(named: 'idempotencyKey'),
        text: any(named: 'text'),
        replyToPostId: any(named: 'replyToPostId'),
        mediaIds: any(named: 'mediaIds'),
        mediaAltTexts: any(named: 'mediaAltTexts'),
      ),
    ).thenAnswer((_) async => postView(1));
  });

  tearDown(() => pending.close());

  Future<void> open(
    WidgetTester tester, {
    bool mediaOn = true,
    ThemeData? theme,
    double textScale = 1,
    Size? size,
    ImageProcessor? processor,
  }) async {
    whenListen(
      onboardingBloc,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(
        status: OnboardingStatus.ready,
        profile: identity.Profile(userId: 'me', handle: 'me'),
        enabledFeatures: {if (mediaOn) kFeatureMedia},
      ),
    );
    if (size != null) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }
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
          RepositoryProvider<ImageProcessor>.value(
            value: processor ?? FakeImageProcessor(),
          ),
          RepositoryProvider<UnexpectedErrorReporter>.value(
            value: (error, stack) {},
          ),
        ],
        child: MultiBlocProvider(
          providers: [
            BlocProvider<AuthBloc>.value(value: authBloc),
            BlocProvider<OnboardingBloc>.value(value: onboardingBloc),
            BlocProvider<PendingPostsCubit>.value(value: pending),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            theme: theme ?? appLightTheme,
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

  AppPillButton postButton(WidgetTester tester) =>
      tester.widget<AppPillButton>(find.widgetWithText(AppPillButton, 'Post'));

  Future<void> addPhotos(WidgetTester tester, List<String> tags) =>
      pickPhotos(tester, picker, tags);

  testWidgets('media flag off: no photo button, text posting unchanged', (
    tester,
  ) async {
    await open(tester, mediaOn: false);

    expect(find.byTooltip('Add photos'), findsNothing);
    expect(find.byIcon(Icons.image_outlined), findsNothing);
    expect(postButton(tester).onPressed, isNull);
  });

  testWidgets('adding a photo shows a tile and enables Post with no text', (
    tester,
  ) async {
    await open(tester);
    expect(postButton(tester).onPressed, isNull);

    await addPhotos(tester, ['a']);

    expect(find.bySemanticsLabel('Photo 1 of 1'), findsOneWidget);
    expect(find.byTooltip('Remove photo 1'), findsOneWidget);
    expect(postButton(tester).onPressed, isNotNull);
  });

  group('a single pick opens the editor', () {
    testWidgets('one photo into an empty composer opens it once; Next '
        'leaves the photo attached', (tester) async {
      await open(tester);
      picker.next = [imageBytes('a')];
      await tester.tap(find.byTooltip('Add photos'));
      await tester.pumpAndSettle();

      expect(find.text('Edit image'), findsOneWidget);
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(find.text('Edit image'), findsNothing);
      expect(find.bySemanticsLabel('Photo 1 of 1'), findsOneWidget);
    });

    for (final available in [true, false]) {
      testWidgets('the editor opened by the pick offers Save to gallery only '
          'where it works (available: $available)', (tester) async {
        stubPhotoGallery(available: available);
        await open(tester);
        picker.next = [imageBytes('a')];
        await tester.tap(find.byTooltip('Add photos'));
        await tester.pumpAndSettle();

        final editor = tester.widget<PhotoEditorView>(
          find.byType(PhotoEditorView),
        );
        expect(editor.onSaveToGallery != null, available);
      });
    }

    testWidgets('two photos go straight to the composer', (tester) async {
      await open(tester);
      picker.next = [imageBytes('a'), imageBytes('b')];
      await tester.tap(find.byTooltip('Add photos'));
      await tester.pumpAndSettle();

      expect(find.text('Edit image'), findsNothing);
      expect(find.bySemanticsLabel('Photo 1 of 2'), findsOneWidget);
    });

    testWidgets('a second single pick does not open it', (tester) async {
      await open(tester);
      await addPhotos(tester, ['a']);
      picker.next = [imageBytes('b')];
      await tester.tap(find.byTooltip('Add photos'));
      await tester.pumpAndSettle();

      expect(find.text('Edit image'), findsNothing);
      expect(find.bySemanticsLabel('Photo 2 of 2'), findsOneWidget);
    });

    testWidgets('opens once the photo is ready when the tile was already '
        'showing it being prepared', (tester) async {
      final processor = FakeImageProcessor(gated: true);
      await open(tester, processor: processor);
      picker.next = [imageBytes('a')];
      await tester.tap(find.byTooltip('Add photos'));
      await tester.pump();
      await tester.pump();
      expect(find.bySemanticsLabel('Photo 1 of 1, preparing'), findsOneWidget);
      expect(find.text('Edit image'), findsNothing);

      processor.release();
      await tester.pumpAndSettle();

      expect(find.text('Edit image'), findsOneWidget);
    });

    testWidgets('a photo removed while it is prepared does not open it', (
      tester,
    ) async {
      final processor = FakeImageProcessor(gated: true);
      await open(tester, processor: processor);
      picker.next = [imageBytes('a')];
      await tester.tap(find.byTooltip('Add photos'));
      await tester.pump();
      await tester.pump();
      await tester.tap(find.byTooltip('Remove photo 1'));
      await tester.pumpAndSettle();

      expect(find.text('Edit image'), findsNothing);
      expect(processor.waiting, 0);
    });

    testWidgets('closed with ✕, it does not open again when the layout '
        'changes', (tester) async {
      await open(tester, size: const Size(500, 900));
      picker.next = [imageBytes('a')];
      await tester.tap(find.byTooltip('Add photos'));
      await tester.pumpAndSettle();
      expect(find.text('Edit image'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Edit image'), findsNothing);

      for (final width in [700.0, 360.0, 1200.0]) {
        tester.view.physicalSize = Size(width, 900);
        await tester.pumpAndSettle();
        expect(find.text('Edit image'), findsNothing, reason: 'at $width dp');
      }
    });
  });

  testWidgets('removing the only photo disables Post again', (tester) async {
    await open(tester);
    await addPhotos(tester, ['a']);

    await tester.tap(find.byTooltip('Remove photo 1'));
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Photo 1 of 1'), findsNothing);
    expect(postButton(tester).onPressed, isNull);
  });

  testWidgets('twenty photos: the add button is disabled', (tester) async {
    await open(tester);
    await addPhotos(tester, List.generate(20, (i) => i.toString()));

    expect(find.byTooltip('20 photos is the limit'), findsOneWidget);
    final button = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.image_outlined),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('Post uploads the photos then creates the post and closes', (
    tester,
  ) async {
    stubHappyUpload(media);
    await open(tester);
    await addPhotos(tester, ['a', 'b']);
    await tester.enterText(find.byType(TextField), 'two cats');
    await tester.pump();

    await tester.tap(find.widgetWithText(AppPillButton, 'Post'));
    await tester.pumpAndSettle();

    verify(
      () => posts.createPost(
        idempotencyKey: any(named: 'idempotencyKey'),
        text: 'two cats',
        replyToPostId: any(named: 'replyToPostId'),
        mediaIds: ['m1', 'm2'],
        mediaAltTexts: any(named: 'mediaAltTexts'),
      ),
    ).called(1);
    expect(find.text('home page'), findsOneWidget);
  });

  testWidgets('upload progress shows while sending and locks the tiles', (
    tester,
  ) async {
    final gate = Completer<void>();
    stubHappyUpload(media, onPut: (_) => gate.future);
    await open(tester);
    await addPhotos(tester, ['a']);

    await tester.tap(find.widgetWithText(AppPillButton, 'Post'));
    await tester.pump();
    await tester.pump();

    expect(find.bySemanticsLabel('Photo 1 of 1, uploading'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    final remove = tester.widget<IconButton>(
      find.ancestor(
        of: find.byTooltip('Remove photo 1'),
        matching: find.byType(IconButton),
      ),
    );
    expect(remove.onPressed, isNull);

    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('home page'), findsOneWidget);
  });

  testWidgets('Close is disabled and back is blocked while sending', (
    tester,
  ) async {
    final gate = Completer<void>();
    stubHappyUpload(media, onPut: (_) => gate.future);
    await open(tester);
    await addPhotos(tester, ['a']);

    await tester.tap(find.widgetWithText(AppPillButton, 'Post'));
    await tester.pump();
    await tester.pump();

    final cancel = tester.widget<IconButton>(
      find.ancestor(
        of: find.byTooltip('Close'),
        matching: find.byType(IconButton),
      ),
    );
    expect(cancel.onPressed, isNull);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byTooltip('Close'), findsOneWidget);

    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('home page'), findsOneWidget);
  });

  testWidgets('Cancel with photos attached asks before discarding', (
    tester,
  ) async {
    await open(tester);
    await addPhotos(tester, ['a']);

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Discard this post?'), findsOneWidget);

    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Close'), findsOneWidget);

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(find.text('home page'), findsOneWidget);
  });

  testWidgets('a picker failure shows a snackbar', (tester) async {
    await open(tester);
    picker.failWith = StateError('denied');

    await tester.tap(find.byTooltip('Add photos'));
    await tester.pumpAndSettle();

    expect(find.textContaining("Couldn't open your photos"), findsOneWidget);
  });

  testWidgets('a rejected photo is explained and the post is not created', (
    tester,
  ) async {
    stubHappyUpload(media, result: (id) => rejectedResult(id, 'Not allowed'));
    await open(tester);
    await addPhotos(tester, ['a']);

    await tester.tap(find.widgetWithText(AppPillButton, 'Post'));
    await tester.pumpAndSettle();

    // The reason shows twice: on the tile and in the snackbar.
    expect(find.text('Not allowed'), findsNWidgets(2));
    expect(
      find.bySemanticsLabel(
        'Photo 1 of 1, was not accepted. Not allowed. Remove it.',
      ),
      findsOneWidget,
    );
    expect(postButton(tester).onPressed, isNull);
    verifyNever(
      () => posts.createPost(
        idempotencyKey: any(named: 'idempotencyKey'),
        text: any(named: 'text'),
        replyToPostId: any(named: 'replyToPostId'),
        mediaIds: any(named: 'mediaIds'),
        mediaAltTexts: any(named: 'mediaAltTexts'),
      ),
    );
  });

  testWidgets('a network failure says the photos were not sent and Post '
      'retries', (tester) async {
    var fail = true;
    stubHappyUpload(
      media,
      onPut: (_) async {
        if (fail) throw const NetworkException('offline');
      },
    );
    await open(tester);
    await addPhotos(tester, ['a']);

    await tester.tap(find.widgetWithText(AppPillButton, 'Post'));
    await tester.pumpAndSettle();

    expect(find.textContaining('photos were not sent'), findsOneWidget);
    expect(postButton(tester).onPressed, isNotNull);

    fail = false;
    await tester.tap(find.widgetWithText(AppPillButton, 'Post'));
    await tester.pumpAndSettle();
    expect(find.text('home page'), findsOneWidget);
  });

  testWidgets('photo quota and nomedia degraded mode have their own words', (
    tester,
  ) async {
    stubHappyUpload(media);
    when(
      () => media.createUpload(
        idempotencyKey: any(named: 'idempotencyKey'),
        purpose: any(named: 'purpose'),
        images: any(named: 'images'),
      ),
    ).thenThrow(const DegradedModeException('nomedia'));
    await open(tester);
    await addPhotos(tester, ['a']);

    await tester.tap(find.widgetWithText(AppPillButton, 'Post'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Photo uploads are paused'), findsOneWidget);
  });

  testWidgets('alt text can be added and is announced as edit', (tester) async {
    await open(tester);
    await addPhotos(tester, ['a']);

    await tester.tap(find.bySemanticsLabel('Add description for photo 1'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'a cat on a sofa');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(
      find.bySemanticsLabel('Edit description for photo 1'),
      findsOneWidget,
    );
  });

  testWidgets(
    'dark mode, text scale 2.0, narrow: no overflow with 56dp tools',
    (tester) async {
      await open(
        tester,
        theme: appDarkTheme,
        textScale: 2,
        size: const Size(320, 640),
      );
      await addPhotos(tester, List.generate(20, (i) => i.toString()));

      expect(tester.takeException(), isNull);
      final add = tester.getSize(find.byType(AddPhotoButton));
      expect(add, const Size.square(56));
      final tile = find.byType(AttachmentTile).first;
      expect(tester.getSize(tile), const Size(120, 150));
      final clip = tester.widget<ClipRRect>(
        find.descendant(of: tile, matching: find.byType(ClipRRect)).first,
      );
      expect(clip.borderRadius, BorderRadius.circular(12));
    },
  );

  group('alt text editor (W2-10)', () {
    final editor = find.byType(AltTextEditorView);
    final editorField = find.descendant(
      of: editor,
      matching: find.byType(TextField),
    );
    final editorCancel = find.descendant(
      of: editor,
      matching: find.text('Cancel'),
    );
    final tileAlt = find.descendant(
      of: find.byType(AttachmentTile),
      matching: find.byType(TextButton),
    );

    Future<void> openEditor(WidgetTester tester) async {
      // On a short phone at large text the tile can sit below the fold.
      final alt = find.bySemanticsLabel(
        RegExp('(Add|Edit) description for photo'),
      );
      await tester.ensureVisible(alt);
      await tester.pumpAndSettle();
      await tester.tap(alt);
      await tester.pumpAndSettle();
    }

    Future<void> save(WidgetTester tester) async {
      await tester.tap(find.widgetWithText(AppPillButton, 'Save'));
      await tester.pumpAndSettle();
    }

    String fieldText(WidgetTester tester) =>
        tester.widget<TextField>(editorField).controller!.text;

    testWidgets('opens from the tile with preview, title, field and counter', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await open(tester);
      await addPhotos(tester, ['a']);
      expect(find.text('+ ALT'), findsOneWidget);

      await openEditor(tester);

      expect(editor, findsOneWidget);
      expect(find.text('Description'), findsWidgets);
      expect(
        find.descendant(of: editor, matching: find.byType(Image)),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Photo being described'), findsOneWidget);
      expect(
        find.bySemanticsLabel(
          RegExp('Characters remaining: $kMaxAltTextLength'),
        ),
        findsOneWidget,
      );
      expect(find.widgetWithText(AppPillButton, 'Save'), findsOneWidget);
      expect(editorCancel, findsOneWidget);
      handle.dispose();
    });

    testWidgets('the counter follows the text', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester);
      await addPhotos(tester, ['a']);
      await openEditor(tester);

      await tester.enterText(editorField, 'a cat');
      await tester.pump();

      expect(
        find.bySemanticsLabel(
          RegExp('Characters remaining: ${kMaxAltTextLength - 5}'),
        ),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('Save writes the text into the attachment, the tile reads ALT '
        'and Post sends it unchanged', (tester) async {
      stubHappyUpload(media);
      await open(tester);
      await addPhotos(tester, ['a']);

      await openEditor(tester);
      await tester.enterText(editorField, '  a cat on a sofa ');
      await save(tester);

      expect(editor, findsNothing);
      expect(find.text('ALT'), findsOneWidget);
      expect(find.text('+ ALT'), findsNothing);
      expect(
        find.bySemanticsLabel('Edit description for photo 1'),
        findsOneWidget,
      );

      await tester.tap(find.widgetWithText(AppPillButton, 'Post'));
      await tester.pumpAndSettle();
      verify(
        () => posts.createPost(
          idempotencyKey: any(named: 'idempotencyKey'),
          text: any(named: 'text'),
          replyToPostId: any(named: 'replyToPostId'),
          mediaIds: ['m1'],
          mediaAltTexts: ['a cat on a sofa'],
        ),
      ).called(1);
    });

    testWidgets('a set description is shown again and can be cleared', (
      tester,
    ) async {
      await open(tester);
      await addPhotos(tester, ['a']);
      await openEditor(tester);
      await tester.enterText(editorField, 'first');
      await save(tester);

      await openEditor(tester);
      expect(fieldText(tester), 'first');
      await tester.enterText(editorField, '');
      await save(tester);

      expect(find.text('+ ALT'), findsOneWidget);
    });

    testWidgets('Cancel discards the edit', (tester) async {
      await open(tester);
      await addPhotos(tester, ['a']);
      await openEditor(tester);
      await tester.enterText(editorField, 'first');
      await save(tester);

      await openEditor(tester);
      await tester.enterText(editorField, 'something else');
      await tester.tap(editorCancel);
      await tester.pumpAndSettle();

      expect(editor, findsNothing);
      await openEditor(tester);
      expect(fieldText(tester), 'first');
    });

    testWidgets('over the limit: the counter says so and Save is off', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await open(tester);
      await addPhotos(tester, ['a']);
      await openEditor(tester);
      AppPillButton saveButton() => tester.widget<AppPillButton>(
        find.widgetWithText(AppPillButton, 'Save'),
      );

      await tester.enterText(editorField, 'x' * (kMaxAltTextLength + 3));
      await tester.pump();
      expect(
        find.bySemanticsLabel(RegExp('Characters over the limit: 3')),
        findsOneWidget,
      );
      expect(saveButton().onPressed, isNull);

      await tester.enterText(editorField, 'x' * kMaxAltTextLength);
      await tester.pump();
      expect(saveButton().onPressed, isNotNull);
      handle.dispose();
    });

    testWidgets('the limit counts code points like the cubit (emoji)', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await open(tester);
      await addPhotos(tester, ['a']);
      await openEditor(tester);

      // A family emoji is one grapheme but 5 code points.
      await tester.enterText(editorField, '\u{1F468}‍\u{1F469}‍\u{1F467}');
      await tester.pump();

      expect(
        find.bySemanticsLabel(
          RegExp('Characters remaining: ${kMaxAltTextLength - 5}'),
        ),
        findsOneWidget,
      );
      handle.dispose();
    });

    for (final cancel in [false, true]) {
      testWidgets(
        'focus returns to the tile button after ${cancel ? 'Cancel' : 'Save'}',
        (tester) async {
          await open(tester);
          await addPhotos(tester, ['a']);
          await openEditor(tester);
          expect(
            tester.widget<TextButton>(tileAlt).focusNode!.hasFocus,
            isFalse,
          );

          if (cancel) {
            await tester.tap(editorCancel);
            await tester.pumpAndSettle();
          } else {
            await tester.enterText(editorField, 'a cat');
            await save(tester);
          }

          expect(
            tester.widget<TextButton>(tileAlt).focusNode!.hasFocus,
            isTrue,
          );
        },
      );
    }

    for (final (width, fullScreen) in [
      (360.0, true),
      (599.0, true),
      (600.0, false),
      (1200.0, false),
    ]) {
      testWidgets(
        'at $width dp it is ${fullScreen ? 'full-screen' : 'a centred dialog'}',
        (tester) async {
          await open(tester, size: Size(width, 900));
          await addPhotos(tester, ['a']);
          await openEditor(tester);

          expect(
            find.byType(Dialog),
            fullScreen ? findsNothing : findsOneWidget,
          );
          final box = tester.getRect(
            find.descendant(of: editor, matching: find.byType(AppFormHeader)),
          );
          if (fullScreen) {
            expect(box.left, 0);
            expect(box.width, width);
          } else {
            expect(box.width, lessThanOrEqualTo(440));
            expect(box.center.dx, closeTo(width / 2, 0.5));
          }
          expect(tester.takeException(), isNull);
        },
      );
    }

    for (final dark in [false, true]) {
      for (final scale in [1.0, 1.3, 2.0]) {
        testWidgets('${dark ? 'dark' : 'light'}, text scale $scale, 320 dp: no '
            'overflow, 48dp Save and Cancel', (tester) async {
          await open(
            tester,
            theme: dark ? appDarkTheme : appLightTheme,
            textScale: scale,
            size: const Size(320, 640),
          );
          await addPhotos(tester, ['a']);
          await openEditor(tester);
          await tester.enterText(editorField, 'a long description ' * 20);
          await tester.pump();

          expect(tester.takeException(), isNull);
          for (final target in [
            find.widgetWithText(AppPillButton, 'Save'),
            find.widgetWithText(AppPillButton, 'Cancel'),
          ]) {
            expect(
              tester.getSize(target).height,
              greaterThanOrEqualTo(AppSpacing.minTapTarget),
            );
          }
        });
      }
    }
  });

  // ---------------------------------------------------------------------
  // (tester): the alt text editor across the full responsive
  // matrix, with the soft keyboard open, and across a resize over 600 dp.
  // ---------------------------------------------------------------------

  group('W2-13 alt text editor matrix', () {
    final editor = find.byType(AltTextEditorView);
    final field = find.descendant(of: editor, matching: find.byType(TextField));
    Finder inEditor(Finder f) => find.descendant(of: editor, matching: f);

    Future<void> openEditor(WidgetTester tester) async {
      // On a short phone at large text the tile can sit below the fold.
      final alt = find.bySemanticsLabel(
        RegExp('(Add|Edit) description for photo'),
      );
      await tester.ensureVisible(alt);
      await tester.pumpAndSettle();
      await tester.tap(alt);
      await tester.pumpAndSettle();
    }

    for (final dark in [false, true]) {
      for (final width in const [360.0, 600.0, 1200.0]) {
        for (final scale in const [1.0, 1.3, 2.0]) {
          testWidgets(
            '${dark ? 'dark' : 'light'} ${width.toInt()}dp x$scale: header, '
            'preview, field and counter fit; 48dp Save and Cancel',
            (tester) async {
              await open(
                tester,
                theme: dark ? appDarkTheme : appLightTheme,
                textScale: scale,
                size: Size(width, 900),
              );
              await addPhotos(tester, ['a']);
              await openEditor(tester);
              await tester.enterText(field, 'a long description ' * 25);
              await tester.pump();

              expect(tester.takeException(), isNull);
              expect(editor, findsOneWidget);
              final screen = Rect.fromLTWH(0, 0, width, 900);
              for (final target in [
                inEditor(find.widgetWithText(AppPillButton, 'Save')),
                inEditor(find.widgetWithText(AppPillButton, 'Cancel')),
              ]) {
                final r = tester.getRect(target);
                expect(r.height, greaterThanOrEqualTo(AppSpacing.minTapTarget));
                expect(screen.inflate(0.5).contains(r.topLeft), isTrue);
                expect(screen.inflate(0.5).contains(r.bottomRight), isTrue);
              }
              final fieldRect = tester.getRect(field);
              expect(fieldRect.left, greaterThanOrEqualTo(0));
              expect(fieldRect.right, lessThanOrEqualTo(width));
              if (width >= 600) {
                expect(tester.getRect(editor).width, lessThanOrEqualTo(440));
              }
            },
          );
        }
      }
    }

    testWidgets('360 dp at 2.0 text scale with the soft keyboard open: Save '
        'and Cancel stay reachable and nothing overflows', (tester) async {
      await open(
        tester,
        theme: appDarkTheme,
        textScale: 2,
        size: const Size(360, 640),
      );
      await addPhotos(tester, ['a']);
      await openEditor(tester);

      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      await tester.enterText(field, 'a cat on a sofa');
      await tester.pump();

      expect(tester.takeException(), isNull);
      for (final target in [
        inEditor(find.widgetWithText(AppPillButton, 'Save')),
        inEditor(find.widgetWithText(AppPillButton, 'Cancel')),
      ]) {
        final r = tester.getRect(target);
        expect(r.bottom, lessThanOrEqualTo(640 - 300 + 0.5));
        expect(r.top, greaterThanOrEqualTo(0));
      }
      await tester.tap(inEditor(find.widgetWithText(AppPillButton, 'Save')));
      await tester.pumpAndSettle();
      expect(editor, findsNothing);
      expect(find.text('ALT'), findsOneWidget);
    });

    testWidgets('resizing across 600 dp while the editor is open keeps the '
        'text and does not throw', (tester) async {
      await open(tester, size: const Size(500, 900));
      await addPhotos(tester, ['a']);
      await openEditor(tester);
      await tester.enterText(field, 'half typed');
      await tester.pump();

      for (final width in [700.0, 520.0, 1200.0, 360.0]) {
        tester.view.physicalSize = Size(width, 900);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'at $width dp');
        expect(editor, findsOneWidget, reason: 'at $width dp');
        expect(
          tester.widget<TextField>(field).controller!.text,
          'half typed',
          reason: 'at $width dp',
        );
      }
      await tester.tap(inEditor(find.widgetWithText(AppPillButton, 'Save')));
      await tester.pumpAndSettle();
      expect(editor, findsNothing);
      expect(find.text('ALT'), findsOneWidget);
    });
  });
}
