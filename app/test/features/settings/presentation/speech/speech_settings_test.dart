import 'package:dzeroth/core/feature_flags/speech_feature_flags.dart';
import 'package:dzeroth/core/speech/speech_languages.dart';
import 'package:dzeroth/core/speech/speech_service.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/translation/translation_service.dart';
import 'package:dzeroth/core/translation/translation_settings.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/settings/data/device_storage_usage.dart';
import 'package:dzeroth/features/settings/presentation/bloc/data_usage_cubit.dart';
import 'package:dzeroth/features/settings/presentation/data_usage_screen.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_chip.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/fakes/fake_network_type_service.dart';
import '../../../../support/fakes/fake_speech.dart';
import '../../../../support/fakes/fake_translation.dart';
import '../../../../support/fakes/scheduled_flags.dart';

class _Store implements DataUsageStore {
  @override
  Future<String?> read(String key) async => null;
  @override
  Future<void> write(String key, String value) async {}
}

/// The real one asks the device for its image files.
class _Storage implements DeviceStorageUsage {
  _Storage(this.speech);

  final FakeSpeech speech;

  @override
  Future<DeviceStorageBytes> read() async => (
    images: 1000000,
    messages: 1000000,
    speech: (await speech.service.stored()).bytes,
  );

  @override
  Future<void> clearImages() async {}
}

/// Settings > Data usage > Speech to text.
void main() {
  Future<void> open(
    WidgetTester tester,
    FakeSpeech speech, {
    Set<String> flags = const {kFeatureLocalVoiceTranscribe},
    FakeTranslation? translation,
  }) async {
    tester.view
      ..physicalSize = const Size(390, 1200)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final usage = DataUsageCubit(
      _Store(),
      FakeNetworkTypeService(),
      deviceStorage: _Storage(speech),
    );
    addTearDown(usage.close);
    await usage.load();
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<DataUsageCubit>.value(value: usage),
          BlocProvider<OnboardingBloc>.value(value: onboardingWithFlags(flags)),
        ],
        child: MultiRepositoryProvider(
          providers: [
            RepositoryProvider<SpeechService>.value(value: speech.service),
            RepositoryProvider<TranslationService>.value(
              value: (translation ?? FakeTranslation(noticed: false)).service,
            ),
          ],
          child: MaterialApp(
            theme: buildAppTheme(brightness: Brightness.light),
            home: const DataUsageScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  final row = find.text('Speech to text');

  testWidgets('no row while the features are off and nothing is kept', (
    tester,
  ) async {
    await open(tester, FakeSpeech(), flags: const {});
    expect(row, findsNothing);
    expect(find.textContaining('Speech'), findsNothing);
  });

  testWidgets('with the features off, what was downloaded can still be '
      'deleted', (tester) async {
    await open(tester, FakeSpeech(here: packsFor(['hi'])), flags: const {});
    expect(row, findsOneWidget);
    expect(
      find.textContaining('Speech 38 MB', findRichText: true),
      findsOneWidget,
    );
  });

  testWidgets('the languages that are heard are chosen here, one at least', (
    tester,
  ) async {
    final speech = FakeSpeech();
    await open(tester, speech);
    await tester.tap(row);
    await tester.pumpAndSettle();
    bool on(String name) => tester
        .widget<AppFilterPill>(find.widgetWithText(AppFilterPill, name))
        .selected;
    expect(on('English') && on('Hindi') && !on('Tamil'), isTrue);
    await tester.tap(find.text('Tamil'));
    await tester.pumpAndSettle();
    expect(speech.settings['spoken_languages'], 'en,hi,ta');
    await tester.tap(find.text('English'));
    await tester.tap(find.text('Hindi'));
    await tester.tap(find.text('Tamil'));
    await tester.pumpAndSettle();
    expect(speech.settings['spoken_languages'], 'ta');
    expect(on('Tamil'), isTrue);
  });

  testWidgets('a language from the full list joins the pills', (tester) async {
    final speech = FakeSpeech();
    await open(tester, speech);
    await tester.tap(row);
    await tester.pumpAndSettle();
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), 'french');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Français'));
    await tester.pumpAndSettle();
    expect(
      await speech.service.spoken.read(),
      contains(speechLanguageOf('fr')),
    );
    expect(find.widgetWithText(AppFilterPill, 'French'), findsOneWidget);
  });

  testWidgets('a download is deleted after a question, and the storage card '
      'follows', (tester) async {
    final speech = FakeSpeech(here: packsFor(['hi']));
    await open(tester, speech);
    final segment = find.textContaining(
      RegExp(r'Speech \d'),
      findRichText: true,
    );
    expect(segment, findsOneWidget);
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.text('Hindi, Marathi, Urdu'), findsOneWidget);
    await tester.tap(find.byTooltip('Delete Hindi, Marathi, Urdu'));
    await tester.pumpAndSettle();
    expect(speech.packs.kept, isNotEmpty);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(speech.packs.kept, isEmpty);
    expect(find.text('Nothing downloaded.'), findsOneWidget);
    await tester.tapAt(const Offset(200, 10));
    await tester.pumpAndSettle();
    expect(segment, findsNothing);
  });

  testWidgets('the licences of the models can be read', (tester) async {
    await open(tester, FakeSpeech());
    await tester.tap(row);
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.text('Licences'));
      await tester.pump();
    });
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(LicensePage), findsOneWidget);
    final entries = await tester.runAsync(
      () => LicenseRegistry.licenses
          .where((e) => e.packages.contains('Speech recognition models'))
          .toList(),
    );
    final text = entries!.single.paragraphs.map((p) => p.text).join('\n');
    expect(text, contains('Silero Team'));
    expect(text, contains('Apache License, Version 2.0'));
  });

  group('translation', () {
    const flags = {kFeatureLocalVoiceTranscribe, kFeatureLocalTranslation};

    testWidgets('is chosen here as well', (tester) async {
      final translation = FakeTranslation(mode: SpeechMode.dual);
      await open(tester, FakeSpeech(), flags: flags, translation: translation);
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(find.text('Both, into English'), findsOneWidget);
      await tester.tap(find.text('Translate with Google'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Transcript'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(translation.settings.value.mode, SpeechMode.sttOnly);
      expect(find.text('Off'), findsOneWidget);
    });

    testWidgets('of what is dictated is a choice of its own, where there is '
        'dictation', (tester) async {
      final translation = FakeTranslation(mode: SpeechMode.dual);
      const dictates = {...flags, kFeatureLocalDictation};
      await open(tester, FakeSpeech(), flags: flags, translation: translation);
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(find.text('Translate what you dictate'), findsNothing);
      await tester.pumpWidget(const SizedBox());

      await open(
        tester,
        FakeSpeech(),
        flags: dictates,
        translation: translation,
      );
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(find.text('Both, into English'), findsOneWidget);
      expect(find.text('Off'), findsOneWidget);
      await tester.tap(find.text('Translate what you dictate'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Translate into'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText), 'tam');
      await tester.pumpAndSettle();
      await tester.tap(find.text('தமிழ்'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Turn on'));
      await tester.pumpAndSettle();
      expect(find.text('Into Tamil'), findsOneWidget);
      expect(find.text('Both, into English'), findsOneWidget);
      expect(translation.dictation.value.targetLanguage.code, 'ta');
      expect(translation.settings.value.targetLanguage.code, 'en');
    });

    testWidgets('is not there without its flag, and ML Kit is asked nothing '
        'for somebody who never used it', (tester) async {
      final translation = FakeTranslation(here: ['hi'], noticed: false);
      await open(tester, FakeSpeech(), translation: translation);
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(find.textContaining('ranslat'), findsNothing);
      expect(translation.engine.untouched, isTrue);
    });

    testWidgets('its models can be deleted, also with every feature '
        'off', (tester) async {
      final translation = FakeTranslation(here: ['en', 'hi']);
      await open(
        tester,
        FakeSpeech(),
        flags: const {},
        translation: translation,
      );
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(find.text('Downloaded for translation'), findsOneWidget);
      expect(find.text('About 30 MB'), findsOneWidget);
      await tester.tap(find.byTooltip('Delete Hindi'));
      await tester.pumpAndSettle();
      expect(translation.engine.deleted, isEmpty);
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(translation.engine.deleted, ['hi']);
      expect(find.text('Downloaded for translation'), findsNothing);
      await tester.tapAt(const Offset(200, 10));
      await tester.pumpAndSettle();
      expect(row, findsNothing);
    });

    testWidgets("Google's disclaimer can be read with the licences", (
      tester,
    ) async {
      await open(tester, FakeSpeech());
      await tester.tap(row);
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(find.text('Licences'));
        await tester.pump();
      });
      await tester.pump(const Duration(seconds: 1));
      final entries = await tester.runAsync(
        () => LicenseRegistry.licenses
            .where((e) => e.packages.contains('Google Translate'))
            .toList(),
      );
      expect(
        entries!.single.paragraphs.single.text,
        startsWith('THIS SERVICE MAY CONTAIN TRANSLATIONS POWERED BY GOOGLE.'),
      );
    });
  });
}
