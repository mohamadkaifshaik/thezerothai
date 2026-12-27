import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/beacons/presentation/widgets/detail/join_note_sheet.dart';
import 'package:dzeroth/features/media/presentation/widgets/alt_text_editor.dart';
import 'package:dzeroth/features/posts/domain/composer_draft.dart';
import 'package:dzeroth/features/posts/presentation/composer/composer_poll_builder.dart';
import 'package:dzeroth/features/settings/presentation/widgets/new_password_dialog.dart';
import 'package:dzeroth/shared/widgets/primitives/overlays/app_prompt_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

// The label above its box makes a field taller than the label on its border
// did: the dialogs and sheets with fields must still fit beside the keyboard.

final Map<String, void Function(BuildContext)> _forms = {
  'change password': showNewPasswordDialog,
  'a prompt for a paragraph': (context) => showAppPrompt(
    context,
    title: 'Group description',
    label: 'Description',
    confirmLabel: 'Save',
    helperText: 'Everyone in the group sees it.',
    maxLength: 200,
    multiline: true,
  ),
  'a note to join': (context) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const JoinNoteSheet(title: 'Sketch the flower market'),
  ),
  'the description of a photo': (context) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => Padding(
      padding: MediaQuery.viewInsetsOf(context),
      child: const AltTextEditorView(initial: 'A boat'),
    ),
  ),
};

void main() {
  for (final MapEntry(key: name, value: open) in _forms.entries) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('$name fits beside the keyboard at 320 dp, text x$scale', (
        tester,
      ) async {
        tester.view
          ..devicePixelRatio = 1
          ..physicalSize = const Size(320, 568);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpWidget(
          MaterialApp(
            theme: appLightTheme,
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () => open(context),
                child: const Text('open'),
              ),
            ),
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        tester.view.viewInsets = const FakeViewPadding(bottom: 253);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.enterText(find.byType(TextField).last, 'A longer answer');
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(
          tester.getRect(find.text('A longer answer')).bottom,
          lessThanOrEqualTo(568 - 253),
          reason: 'what is typed stays above the keyboard',
        );
      });
    }
  }

  testWidgets('the remove button of a poll choice is beside its box', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: appLightTheme,
        home: Scaffold(
          body: SingleChildScrollView(
            child: ComposerPollBuilder(
              poll: const DraftPoll(
                choices: ['Tea', 'Coffee', 'Cocoa'],
                durationMinutes: 1440,
              ),
              durationClamped: false,
              enabled: true,
              onChoiceChanged: (_, _) {},
              onChoiceAdded: () {},
              onChoiceRemoved: (_) {},
              onLengthChanged: (_) {},
              onRemove: () {},
            ),
          ),
        ),
      ),
    );
    final box = tester.getRect(
      find.byKey(const ValueKey('field-Choice 3 (optional)')),
    );
    final remove = tester.getRect(find.byTooltip('Remove choice 3'));
    expect(remove.center.dy, moreOrLessEquals(box.center.dy, epsilon: 1));
  });
}
