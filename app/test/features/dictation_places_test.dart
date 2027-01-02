import 'package:dzeroth/core/feature_flags/speech_feature_flags.dart';
import 'package:dzeroth/core/speech/speech_service.dart';
import 'package:dzeroth/core/translation/translation_service.dart';
import 'package:dzeroth/core/translation/translation_settings.dart';
import 'package:dzeroth/features/posts/data/posts_repository.dart';
import 'package:dzeroth/features/posts/domain/composer_draft.dart';
import 'package:dzeroth/features/search/data/search_repository.dart';
import 'package:dzeroth/features/search/presentation/widgets/search/app_search_field.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:dzeroth/shared/widgets/primitives/inputs/app_search_box.dart';
import 'package:dzeroth/shared/widgets/speech/dictation_button.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../support/fakes/fake_speech.dart';
import '../support/fakes/fake_translation.dart';
import '../support/fixtures/media_fixtures.dart';
import '../support/rigs/composer_rig.dart';
import '../support/rigs/search_field_rig.dart';

class _Search extends Mock implements SearchRepository {}

class _Posts extends Mock implements PostsRepository {}

/// Dictation in the fields outside of messages and articles, whose own tests
/// have it (`voice_messages_test.dart`, `articles_editor_ux_test.dart`).
void main() {
  setUpAll(registerMediaFallbacks);

  final button = find.byKey(DictationButton.buttonKey);
  late FakeSpeech speech;
  setUp(() => speech = FakeSpeech(here: packsFor(['en'])));

  Future<void> say(WidgetTester tester, String words) async {
    await tester.tap(button);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    speech.engine.live!.add((finished: wordsOf(words), open: ''));
    await tester.pump();
  }

  Future<List<String>> openSearch(
    WidgetTester tester,
    Set<String> features,
  ) async {
    final submitted = <String>[];
    await pumpWithSearch(
      tester,
      RepositoryProvider<SpeechService>.value(
        value: speech.service,
        child: AppSearchField(
          onSubmitted: (_, query) => submitted.add(query),
          trailing: const Icon(Icons.tune),
        ),
      ),
      repository: _Search(),
      store: FakeRecentSearchesStore(),
      features: features,
    );
    await tester.pumpAndSettle();
    return submitted;
  }

  testWidgets('a search is spoken: it runs after a short pause', (
    tester,
  ) async {
    final submitted = await openSearch(tester, {
      'search',
      kFeatureLocalDictation,
    });
    expect(find.byIcon(Icons.tune), findsOneWidget);
    await say(tester, 'Hyderabad biryani.');
    expect(find.byType(AppSearchClear), findsOneWidget);
    expect(speech.mic.on, isTrue);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(speech.mic.on, isFalse);
    expect(submitted, ['hyderabad biryani']);
  });

  testWidgets('the search field without the flag is as it was', (tester) async {
    await openSearch(tester, {'search'});
    expect(button, findsNothing);
    expect(find.byIcon(Icons.tune), findsOneWidget);
  });

  testWidgets('a post is spoken: its draft and its button follow', (
    tester,
  ) async {
    final posts = _Posts();
    when(() => posts.subFeatureEnabled(any())).thenReturn(true);
    await pumpW6Composer(
      tester,
      posts: posts,
      features: {
        ...kW6AllFlags.difference({kFeatureDrafts}),
        kFeatureLocalDictation,
      },
      wrapApp: (app) => RepositoryProvider<SpeechService>.value(
        value: speech.service,
        child: app,
      ),
    );
    await tester.pumpAndSettle();
    final post = find.widgetWithText(AppPillButton, 'Post');
    expect(tester.widget<AppPillButton>(post).onPressed, isNull);
    await say(tester, 'Good morning');
    await tester.pump();
    expect(find.text('Good morning'), findsOneWidget);
    expect(tester.widget<AppPillButton>(post).onPressed, isNotNull);
  });

  // What is posted is read by many, without Google's badge beside it.
  testWidgets('a post is never translated, whatever a person chose for '
      'messages', (tester) async {
    speech = FakeSpeech(here: packsFor(['hi']), spoken: const [Locale('hi')]);
    final translation = FakeTranslation(
      here: ['hi', 'en'],
      mode: SpeechMode.dual,
    );
    translation.dictation.value = translation.dictation.value.copyWith(
      mode: SpeechMode.dual,
      noticeAccepted: true,
    );
    final posts = _Posts();
    when(() => posts.subFeatureEnabled(any())).thenReturn(true);
    await pumpW6Composer(
      tester,
      posts: posts,
      features: {
        ...kW6AllFlags.difference({kFeatureDrafts}),
        kFeatureLocalDictation,
        kFeatureLocalTranslation,
      },
      wrapApp: (app) => MultiRepositoryProvider(
        providers: [
          RepositoryProvider<SpeechService>.value(value: speech.service),
          RepositoryProvider<TranslationService>.value(
            value: translation.service,
          ),
        ],
        child: app,
      ),
    );
    await tester.pumpAndSettle();
    await say(tester, 'नमस्ते।');
    await tester.pump();
    expect(find.text('नमस्ते।'), findsOneWidget);
    expect(find.text('Translate with Google'), findsNothing);
    expect(translation.engine.untouched, isTrue);
  });
}
