import 'package:dzeroth/core/feature_flags/speech_feature_flags.dart';
import 'package:dzeroth/core/speech/speech_languages.dart';
import 'package:dzeroth/core/speech/speech_service.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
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
        child: RepositoryProvider<SpeechService>.value(
          value: speech.service,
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
}
