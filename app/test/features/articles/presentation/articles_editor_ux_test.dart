// Phase 4 of the Articles upgrade: the editor's toolbar follows the block
// being edited, keyboard shortcuts, Enter in lists and headings, inserting
// at the caret, a one-line title, the publish checklist, image uploads that
// show progress and can be cancelled, and the publish dialog.
import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:dzeroth/core/feature_flags/speech_feature_flags.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/speech/speech_service.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/articles/data/article_local_drafts.dart';
import 'package:dzeroth/features/articles/domain/article.dart';
import 'package:dzeroth/features/articles/domain/articles_repository.dart';
import 'package:dzeroth/features/articles/presentation/editor/article_text_controller.dart';
import 'package:dzeroth/features/articles/presentation/articles_screen.dart';
import 'package:dzeroth/features/media/data/image/image_picker_service.dart';
import 'package:dzeroth/features/media/data/upload/media_repository.dart';
import 'package:dzeroth/features/media/domain/image_processor.dart';
import 'package:dzeroth/features/media/domain/processed_image.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/posts/domain/reply_audience.dart';
import 'package:dzeroth/gen/dzeroth/media/v1/media.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/media/v1/media.pbenum.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:dzeroth/shared/widgets/primitives/overlays/app_dialog.dart';
import 'package:dzeroth/shared/widgets/speech/dictation_button.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../../support/fakes/failing_image_cache.dart';
import '../../../support/fakes/fake_speech.dart';

class _Onboarding extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

class _Picker extends Mock implements ImagePickerService {}

class _Processor extends Mock implements ImageProcessor {}

class _Media extends Mock implements MediaRepository {}

ArticleBlock _text(ArticleBlockKind kind, String text, {bool bold = false}) =>
    ArticleBlock(
      kind: kind,
      runs: [
        ArticleTextRun(text: text, marks: [if (bold) ArticleMark.bold]),
      ],
    );

class _Repo implements ArticlesRepository {
  @override
  Future<ArticleRecord> update(
    ArticleDraft draft, {
    required int expectedRevision,
  }) => throw UnimplementedError();

  _Repo(this.record);
  ArticleRecord record;
  final saved = <ArticleDraft>[];

  @override
  bool get canChooseReplyAudience => false;

  @override
  Future<ArticleRecord> create() async => record;

  @override
  Future<ArticleRecord> get(String id) async => record;

  @override
  Future<ArticlePage> list({
    required bool published,
    String pageToken = '',
  }) async => const ArticlePage([]);

  @override
  Future<ArticleRecord> save(
    ArticleDraft draft, {
    required int expectedRevision,
  }) async {
    saved.add(draft);
    return record = ArticleRecord(
      draft: draft.revise(expectedRevision: expectedRevision),
      updatedAt: DateTime.now().toUtc(),
      coverUrl: record.coverUrl,
    );
  }

  @override
  Future<void> delete(ArticleRecord article) async {}

  @override
  Future<ArticleRecord> publish(
    ArticleRecord article, {
    required String idempotencyKey,
    String caption = '',
    ReplyAudience replyAudience = ReplyAudience.everyone,
  }) async => article;
}

ArticleRecord _draft(
  List<ArticleBlock> blocks, {
  String title = 'Harbour notes',
  String? coverMediaId,
  String coverUrl = '',
}) => ArticleRecord(
  draft: ArticleDraft(
    id: 'draft',
    authorId: 'owner',
    revision: 1,
    title: title,
    blocks: blocks,
    coverMediaId: coverMediaId,
  ),
  updatedAt: DateTime.now().toUtc(),
  coverUrl: coverUrl,
);

late _Picker _picker;
late _Processor _processor;
late _Media _media;

Future<_Repo> _open(
  WidgetTester tester,
  ArticleRecord record, {
  ArticleLocalDrafts? local,
  Size size = const Size(1280, 900),
  SpeechService? speech,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  final onboarding = _Onboarding();
  whenListen(
    onboarding,
    const Stream<OnboardingState>.empty(),
    initialState: OnboardingState(
      status: OnboardingStatus.ready,
      enabledFeatures: {
        kFeatureArticleImages,
        if (speech != null) kFeatureLocalDictation,
      },
    ),
  );
  final repo = _Repo(record);
  await tester.pumpWidget(
    MultiRepositoryProvider(
      providers: [
        if (local != null)
          RepositoryProvider<ArticleLocalDrafts>.value(value: local),
        RepositoryProvider<ArticlesRepository>.value(value: repo),
        RepositoryProvider<ImagePickerService>.value(value: _picker),
        RepositoryProvider<ImageProcessor>.value(value: _processor),
        RepositoryProvider<MediaRepository>.value(value: _media),
        if (speech != null)
          RepositoryProvider<SpeechService>.value(value: speech),
      ],
      child: BlocProvider<OnboardingBloc>.value(
        value: onboarding,
        child: MaterialApp(
          theme: appLightTheme,
          home: const ArticlesScreen(articleId: 'draft'),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return repo;
}

/// The text fields of the blocks, in order (not the title).
Finder _blockFields() => find.byWidgetPredicate(
  (w) => w is TextField && w.controller is ArticleTextController,
);

ArticleTextController _controller(WidgetTester tester, int index) =>
    tester.widget<TextField>(_blockFields().at(index)).controller!
        as ArticleTextController;

String _styleLabel(WidgetTester tester) => tester
    .widget<Text>(find.byKey(const ValueKey('article-style-label')))
    .data!;

bool _selected(WidgetTester tester, String tooltip) =>
    tester
        .widget<IconButton>(
          find.ancestor(
            of: find.byTooltip(tooltip),
            matching: find.byType(IconButton),
          ),
        )
        .isSelected ??
    false;

final _image = ProcessedImage(
  fullBytes: Uint8List.fromList(List.filled(16, 1)),
  thumbBytes: Uint8List.fromList(List.filled(8, 1)),
  width: 10,
  height: 10,
  fullMd5: 'full',
  thumbMd5: 'thumb',
  blurhash: '',
);

class _Damaged extends InMemoryArticleLocalDrafts {
  bool discarded = false;
  @override
  Future<LocalArticleDraft?> read(String id) async {
    if (!discarded) {
      throw UnreadableArticleDraft(() async {
        discarded = true;
      });
    }
    return null;
  }
}

void main() {
  testWidgets('a block is spoken instead of typed; moving to another one ends '
      'it', (tester) async {
    final speech = FakeSpeech(here: packsFor(['en']));
    await _open(
      tester,
      _draft([
        _text(ArticleBlockKind.paragraph, 'One.', bold: true),
        _text(ArticleBlockKind.paragraph, 'Two.'),
      ]),
      speech: speech.service,
    );
    await tester.tap(_blockFields().first);
    await tester.pumpAndSettle();
    _controller(tester, 0).selection = const TextSelection.collapsed(offset: 4);
    await tester.pump();
    await tester.tap(find.byKey(DictationButton.buttonKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    speech.engine.live!.add((finished: wordsOf('And more'), open: ''));
    await tester.pump();
    expect(_controller(tester, 0).text, 'One. And more');
    expect(speech.mic.on, isTrue);
    await tester.tap(_blockFields().at(1));
    await tester.pumpAndSettle();
    expect(speech.mic.on, isFalse);
    expect(_controller(tester, 1).text, 'Two.');
  });

  testWidgets('discard requires confirmation before editing resumes', (
    tester,
  ) async {
    final local = _Damaged();
    await _open(tester, _draft([]), local: local);
    await tester.tap(find.text('Discard local draft'));
    await tester.pumpAndSettle();
    expect(local.discarded, isFalse);
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(local.discarded, isTrue);
    expect(find.text('Discard local draft'), findsNothing);
  });
  setUpAll(() {
    registerFallbackValue(MediaPurpose.MEDIA_PURPOSE_POST);
    registerFallbackValue(ImagePurpose.post);
    registerFallbackValue(Uint8List(0));
  });

  setUp(() {
    CachedNetworkImageProvider.defaultCacheManager = FailingImageCacheManager();
    _picker = _Picker();
    _processor = _Processor();
    _media = _Media();
  });

  testWidgets('the style label and the mark buttons follow the caret', (
    tester,
  ) async {
    await _open(
      tester,
      _draft([
        _text(ArticleBlockKind.heading1, 'Before you go'),
        _text(ArticleBlockKind.paragraph, 'Pack water', bold: true),
      ]),
    );
    await tester.tap(_blockFields().at(0));
    await tester.pumpAndSettle();
    expect(_styleLabel(tester), 'Heading');
    expect(_selected(tester, 'Bold'), isFalse);

    await tester.tap(_blockFields().at(1));
    await tester.pumpAndSettle();
    expect(_styleLabel(tester), 'Body text');
    _controller(tester, 1).selection = const TextSelection(
      baseOffset: 0,
      extentOffset: 4,
    );
    await tester.pump();
    expect(_selected(tester, 'Bold'), isTrue);
    expect(_selected(tester, 'Italic'), isFalse);
    expect(find.byTooltip('Underline'), findsOneWidget);
    // What is not in view is under the text style.
    await tester.tap(find.byTooltip('Text style'));
    await tester.pumpAndSettle();
    for (final name in ['Strikethrough', 'Inline code', 'Numbered list']) {
      expect(find.text(name), findsOneWidget);
    }
  });

  testWidgets('Ctrl+B and Ctrl+I format the selection', (tester) async {
    await _open(tester, _draft([_text(ArticleBlockKind.paragraph, 'Pack')]));
    await tester.tap(_blockFields().first);
    await tester.pumpAndSettle();
    final controller = _controller(tester, 0);
    controller.selection = const TextSelection(baseOffset: 0, extentOffset: 4);
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyI);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(
      controller.runs.single.marks,
      containsAll([ArticleMark.bold, ArticleMark.italic]),
    );
    expect(controller.text, 'Pack');
  });

  testWidgets('Enter continues a list, and Enter on an empty item ends it', (
    tester,
  ) async {
    await _open(
      tester,
      _draft([_text(ArticleBlockKind.numberedListItem, 'Pack water')]),
    );
    await tester.enterText(_blockFields().first, 'Pack water\nTell a friend');
    await tester.pumpAndSettle();
    expect(_blockFields(), findsNWidgets(2));
    expect(_controller(tester, 0).text, 'Pack water');
    expect(_controller(tester, 1).text, 'Tell a friend');
    expect(find.text('2. '), findsOneWidget);

    await tester.enterText(_blockFields().at(1), 'Tell a friend\n');
    await tester.pumpAndSettle();
    expect(_blockFields(), findsNWidgets(3));
    expect(find.text('3. '), findsOneWidget);
    // The new item has the caret.
    expect(
      tester.widget<TextField>(_blockFields().at(2)).focusNode!.hasFocus,
      isTrue,
    );
    await tester.enterText(_blockFields().at(2), '\n');
    await tester.pumpAndSettle();
    expect(_blockFields(), findsNWidgets(3));
    expect(find.text('3. '), findsNothing);
    expect(_styleLabel(tester), 'Body text');
  });

  testWidgets('Enter in a heading starts body text after it', (tester) async {
    await _open(tester, _draft([_text(ArticleBlockKind.heading2, 'Gear')]));
    await tester.enterText(_blockFields().first, 'Gear\nBoots first.');
    await tester.pumpAndSettle();
    expect(_controller(tester, 0).text, 'Gear');
    expect(_controller(tester, 1).text, 'Boots first.');
    expect(_styleLabel(tester), 'Body text');
  });

  testWidgets('a divider goes after the block being edited, with body text '
      'after it to keep writing in', (tester) async {
    final repo = await _open(
      tester,
      _draft([
        _text(ArticleBlockKind.paragraph, 'First'),
        _text(ArticleBlockKind.paragraph, 'Last'),
      ]),
    );
    await tester.tap(_blockFields().first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Text style'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Divider'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    final kinds = repo.saved.last.blocks.map((b) => b.kind).toList();
    expect(kinds, [
      ArticleBlockKind.paragraph,
      ArticleBlockKind.divider,
      ArticleBlockKind.paragraph,
    ]);
    expect(_controller(tester, 1).text, 'Last');
    expect(
      tester.widget<TextField>(_blockFields().at(1)).focusNode!.hasFocus,
      isTrue,
    );
  });

  testWidgets('the title is one line: a pasted line break becomes a space', (
    tester,
  ) async {
    await _open(tester, _draft([_text(ArticleBlockKind.paragraph, 'Body')]));
    final title = find.byKey(const Key('article-title'));
    await tester.enterText(title, 'Harbour\nnotes');
    await tester.pump();
    expect(tester.widget<TextField>(title).controller!.text, 'Harbour notes');
  });

  testWidgets('Publish stays enabled and says what is missing', (tester) async {
    await _open(
      tester,
      _draft([_text(ArticleBlockKind.paragraph, '')], title: ''),
    );
    final publish = find.widgetWithText(AppPillButton, 'Publish');
    expect(tester.widget<AppPillButton>(publish).onPressed, isNotNull);
    await tester.tap(publish);
    await tester.pumpAndSettle();
    expect(find.text('Not ready to publish'), findsOneWidget);
    expect(find.text('Add a title.'), findsOneWidget);
    expect(find.text('Write the article, or add an image.'), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(find.text('Not ready to publish'), findsNothing);
  });

  group('image upload', () {
    Future<void> insertImage(WidgetTester tester) async {
      await tester.tap(_blockFields().first);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Add image'));
      await tester.pump();
      await tester.pump();
    }

    setUp(() {
      when(() => _picker.pickImages(limit: any(named: 'limit')))
          .thenAnswer((_) async => [Uint8List(4)]);
      when(() => _processor.process(any(), any()))
          .thenAnswer((_) async => _image);
    });

    testWidgets('shows its progress where it goes, and Cancel removes it', (
      tester,
    ) async {
      final reserve = Completer<List<pb.UploadTarget>>();
      when(
        () => _media.createUpload(
          idempotencyKey: any(named: 'idempotencyKey'),
          purpose: any(named: 'purpose'),
          images: any(named: 'images'),
        ),
      ).thenAnswer((_) => reserve.future);
      final repo = await _open(
        tester,
        _draft([_text(ArticleBlockKind.paragraph, 'Body')]),
      );
      await insertImage(tester);
      expect(find.text('Uploading image…'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      // The rest of the editor stays usable meanwhile.
      final publish = find.widgetWithText(AppPillButton, 'Publish');
      expect(tester.widget<AppPillButton>(publish).onPressed, isNotNull);
      await tester.tap(publish);
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Wait for images to finish uploading.'), findsOneWidget);
      await tester.tap(find.text('Keep editing'));
      await tester.pump(const Duration(milliseconds: 500));

      await tester.tap(find.widgetWithText(AppPillButton, 'Cancel'));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Uploading image…'), findsNothing);
      // The reservation answering later puts nothing in the article.
      reserve.completeError(const NetworkException('late'));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(
        repo.saved.every(
          (d) => d.blocks.every((b) => b.kind != ArticleBlockKind.image),
        ),
        isTrue,
      );
    });

    testWidgets('a failed upload offers Retry and Remove', (tester) async {
      when(
        () => _media.createUpload(
          idempotencyKey: any(named: 'idempotencyKey'),
          purpose: any(named: 'purpose'),
          images: any(named: 'images'),
        ),
      ).thenThrow(const NetworkException('offline'));
      await _open(tester, _draft([_text(ArticleBlockKind.paragraph, 'Body')]));
      await insertImage(tester);
      await tester.pumpAndSettle();
      expect(find.text(kNetworkFailureMessage), findsOneWidget);
      expect(find.widgetWithText(AppPillButton, 'Retry'), findsOneWidget);
      await tester.tap(find.widgetWithText(AppPillButton, 'Remove'));
      await tester.pumpAndSettle();
      expect(find.text(kNetworkFailureMessage), findsNothing);
    });
  });

  testWidgets('the publish dialog: a plain audience row, the cover in the '
      'preview, and a caption limit in code points', (tester) async {
    await _open(
      tester,
      _draft(
        [_text(ArticleBlockKind.paragraph, 'Body of the notes')],
        coverMediaId: '1111111111111111111',
        coverUrl: 'https://cdn.example/cover.jpg',
      ),
    );
    await tester.tap(find.widgetWithText(AppPillButton, 'Publish'));
    await tester.pumpAndSettle();
    expect(find.text('Publish Article'), findsOneWidget);
    final audience = find.byKey(const ValueKey('publish-audience'));
    expect(audience, findsOneWidget);
    expect(
      find.ancestor(of: audience, matching: find.byType(ListTile)),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('publish-preview-cover')), findsOneWidget);
    // 140 two-code-point flags fill the 280 limit; one more is refused.
    final caption = find.byKey(
      const ValueKey('field-Add a caption to your article'),
    );
    final flags = '\u{1F1EB}\u{1F1F7}' * 140;
    await tester.enterText(caption, flags);
    await tester.pump();
    await tester.enterText(caption, '$flags!');
    await tester.pump();
    expect(tester.widget<TextField>(caption).controller!.text, flags);
  });

  testWidgets('a caption of too many lines is said before it is sent', (
    tester,
  ) async {
    await _open(
      tester,
      _draft([_text(ArticleBlockKind.paragraph, 'Body of the notes')]),
    );
    await tester.tap(find.widgetWithText(AppPillButton, 'Publish'));
    await tester.pumpAndSettle();
    final caption = find.byKey(
      const ValueKey('field-Add a caption to your article'),
    );
    final publish = find.descendant(
      of: find.byType(AppDialog),
      matching: find.widgetWithText(AppPillButton, 'Publish'),
    );
    await tester.enterText(caption, 'x\n' * 10 + 'x');
    await tester.pump();
    expect(find.text('Use at most 10 lines.'), findsOneWidget);
    expect(tester.widget<AppPillButton>(publish).onPressed, isNull);
    await tester.enterText(caption, '${'x\n' * 9}x\n\n');
    await tester.pump();
    expect(find.text('Use at most 10 lines.'), findsNothing);
    expect(tester.widget<AppPillButton>(publish).onPressed, isNotNull);
  });
}
