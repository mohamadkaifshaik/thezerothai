import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/shared/widgets/primitives/inputs/app_text_field.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/helpers/dz_finders.dart';
import '../../../../support/helpers/app_fonts.dart';
import '../../../../support/helpers/contrast.dart';
import '../../../../support/rigs/theme_harness.dart';

const _longError =
    'That handle is already taken, and handles cannot be changed back once '
    'a different one has been saved on this account.';

Widget _field({
  String? helper,
  String? error,
  Color? helperColor,
  AppFieldKind kind = AppFieldKind.plain,
  int maxLines = 1,
  int? limit,
  int? remaining,
  bool enabled = true,
  List<String>? autofillHints,
  TextEditingController? controller,
  FocusNode? focusNode,
}) => Padding(
  padding: const EdgeInsets.all(16),
  child: AppTextField(
    label: 'Email address',
    kind: kind,
    helper: helper,
    error: error,
    helperColor: helperColor,
    maxLines: maxLines,
    limit: limit,
    remaining: remaining,
    enabled: enabled,
    autofillHints: autofillHints,
    controller: controller,
    focusNode: focusNode,
  ),
);

/// The live-region Semantics inside the message row with [key].
Finder _live(String key) => find.descendant(
  of: find.byKey(ValueKey(key)),
  matching: find.byWidgetPredicate(
    (w) => w is Semantics && w.properties.liveRegion == true,
  ),
);

SemanticsNode _fieldNode(WidgetTester tester) =>
    tester.getSemantics(find.byType(TextField));

void main() {
  setUpAll(() async {
    if (goldensEnabled) await loadAppFonts();
  });

  group('semantics', () {
    testWidgets('field node carries label, hint and the text-field flag', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpThemed(tester, _field(helper: 'We never share it.'));
      final data = _fieldNode(tester).getSemanticsData();
      expect(data.label, contains('Email address'));
      expect(data.hint, contains('We never share it.'));
      expect(data.flagsCollection.isTextField, isTrue);
      handle.dispose();
    });

    testWidgets('the error replaces the hint and marks the field invalid', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpThemed(
        tester,
        _field(helper: 'We never share it.', error: 'Enter a valid email.'),
      );
      final data = _fieldNode(tester).getSemanticsData();
      expect(data.label, contains('Email address'));
      expect(data.hint, contains('Enter a valid email.'));
      expect(data.hint, isNot(contains('We never share it.')));
      expect(data.validationResult, SemanticsValidationResult.invalid);
      // Visually too: the error takes the hint's place.
      expect(find.text('We never share it.'), findsNothing);
      expect(find.text('Enter a valid email.'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('semanticsLabel replaces the visible label in speech', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpThemed(
        tester,
        const AppTextField(
          label: 'Code',
          semanticsLabel: 'Six digit sign-in code',
          kind: AppFieldKind.oneTimeCode,
        ),
      );
      expect(
        _fieldNode(tester).getSemanticsData().label,
        contains('Six digit sign-in code'),
      );
      handle.dispose();
    });

    testWidgets('the error is one live region and the decoration adds none', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpThemed(tester, _field(error: 'Enter a valid email.'));
      final nodes = <SemanticsNode>[];
      void walk(SemanticsNode n) {
        final d = n.getSemanticsData();
        if (d.label.contains('Enter a valid email.') ||
            d.hint.contains('Enter a valid email.')) {
          nodes.add(n);
        }
        n.visitChildren((c) {
          walk(c);
          return true;
        });
      }

      walk(tester.getSemantics(find.byType(Scaffold)));
      final live = nodes.where(
        (n) => n.getSemanticsData().flagsCollection.isLiveRegion,
      );
      expect(live, hasLength(1));
      // The only other carrier is the field's hint, never a second label.
      expect(
        nodes.where((n) => n.getSemanticsData().label.contains('valid email')),
        hasLength(1),
      );
      handle.dispose();
    });

    testWidgets('the live region does not re-announce on rebuild', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpThemed(tester, _field(error: 'Enter a valid email.'));
      final finder = _live('app-text-field-error');
      final before = tester.getSemantics(finder);
      final beforeId = before.id;
      final beforeLabel = before.label;
      // Same text, rebuilt: same node, same label (no new semantics event).
      await pumpThemed(tester, _field(error: 'Enter a valid email.'));
      final after = tester.getSemantics(finder);
      expect(after.id, beforeId);
      expect(after.label, beforeLabel);
      expect(after.getSemanticsData().flagsCollection.isLiveRegion, isTrue);
      // A changed message updates the same live node's label.
      await pumpThemed(tester, _field(error: 'Email is required.'));
      expect(tester.getSemantics(finder).label, 'Email is required.');
      // No error: no live region at all.
      await pumpThemed(tester, _field());
      expect(finder, findsNothing);
      handle.dispose();
    });

    testWidgets('a helper with a colour of its own is announced', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpThemed(
        tester,
        _field(helper: 'Handle is available.', helperColor: Colors.teal),
      );
      final node = tester.getSemantics(_live('app-text-field-helper'));
      expect(node.label, 'Handle is available.');
      expect(
        tester.widget<Text>(find.text('Handle is available.')).style!.color,
        Colors.teal,
      );
      handle.dispose();
    });

    testWidgets('a plain helper is the hint of the field and not read twice', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpThemed(tester, _field(helper: 'We never share it.'));
      expect(_live('app-text-field-helper'), findsNothing);
      expect(find.bySemanticsLabel('We never share it.'), findsNothing);
      handle.dispose();
    });

    testWidgets('the error shows an icon as well as colour', (tester) async {
      await pumpThemed(tester, _field(error: 'Enter a valid email.'));
      expect(findDz(DzIcons.warning), findsOneWidget);
    });
  });

  group('autofill hints', () {
    const expected = <AppFieldKind, List<String>>{
      AppFieldKind.email: [AutofillHints.email],
      AppFieldKind.username: [AutofillHints.username],
      AppFieldKind.currentPassword: [AutofillHints.password],
      AppFieldKind.newPassword: [AutofillHints.newPassword],
      AppFieldKind.oneTimeCode: [AutofillHints.oneTimeCode],
      AppFieldKind.verbatim: <String>[],
      AppFieldKind.plain: <String>[],
    };

    for (final kind in AppFieldKind.values) {
      testWidgets('${kind.name} sets ${expected[kind]}', (tester) async {
        await pumpThemed(tester, _field(kind: kind));
        final text = tester.widget<TextField>(find.byType(TextField));
        final hints = expected[kind]!;
        expect(text.autofillHints ?? const <String>[], hints);
        expect(
          const AppTextField(
            label: 'x',
            kind: AppFieldKind.plain,
          ).effectiveAutofillHints,
          isEmpty,
        );
      });
    }

    test('every credential kind has at least one hint', () {
      for (final kind in AppFieldKind.values.where(
        (k) => k.isCredential && k != AppFieldKind.verbatim,
      )) {
        expect(kind.autofillHints, isNotEmpty, reason: kind.name);
      }
    });

    testWidgets('plain accepts its own hints; other kinds reject overrides', (
      tester,
    ) async {
      await pumpThemed(
        tester,
        _field(autofillHints: const [AutofillHints.name]),
      );
      expect(tester.widget<TextField>(find.byType(TextField)).autofillHints, [
        AutofillHints.name,
      ]);
      expect(
        () => AppTextField(
          label: 'x',
          kind: AppFieldKind.email,
          autofillHints: const [AutofillHints.name],
        ),
        throwsAssertionError,
      );
    });

    testWidgets('credentials turn autocorrect and suggestions off', (
      tester,
    ) async {
      await pumpThemed(tester, _field(kind: AppFieldKind.username));
      final text = tester.widget<TextField>(find.byType(TextField));
      expect(text.autocorrect, isFalse);
      expect(text.enableSuggestions, isFalse);
    });
  });

  group('verbatim text', () {
    testWidgets('is not corrected, and may have autofill hints', (
      tester,
    ) async {
      await pumpThemed(
        tester,
        _field(
          kind: AppFieldKind.verbatim,
          autofillHints: const [AutofillHints.newUsername],
        ),
      );
      final text = tester.widget<TextField>(find.byType(TextField));
      expect(text.autocorrect, isFalse);
      expect(text.enableSuggestions, isFalse);
      expect(text.obscureText, isFalse);
      expect(text.autofillHints, [AutofillHints.newUsername]);
    });
  });

  testWidgets('an email and a web address keep the keyboard made for them', (
    tester,
  ) async {
    // Android draws a password keyboard, without the @ or the /, when
    // suggestions are off.
    for (final (kind, keyboard) in [
      (AppFieldKind.email, null),
      (AppFieldKind.verbatim, TextInputType.url),
      (AppFieldKind.verbatim, TextInputType.emailAddress),
    ]) {
      await pumpThemed(
        tester,
        AppTextField(label: 'Address', kind: kind, keyboardType: keyboard),
      );
      final text = tester.widget<TextField>(find.byType(TextField));
      expect(text.enableSuggestions, isTrue, reason: '$kind $keyboard');
      expect(text.autocorrect, isFalse, reason: '$kind $keyboard');
    }
  });

  testWidgets('the keyboard learns nothing from a secret or verbatim text', (
    tester,
  ) async {
    for (final kind in AppFieldKind.values) {
      await pumpThemed(tester, _field(kind: kind));
      expect(
        tester
            .widget<TextField>(find.byType(TextField))
            .enableIMEPersonalizedLearning,
        !kind.isCredential,
        reason: kind.name,
      );
    }
  });

  group('password toggle', () {
    testWidgets('is off with the field', (tester) async {
      await pumpThemed(
        tester,
        _field(kind: AppFieldKind.currentPassword, enabled: false),
      );
      expect(
        tester.widget<IconButton>(find.byType(IconButton)).onPressed,
        isNull,
      );
    });

    testWidgets('starts obscured; the 48 dp toggle reveals it', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpThemed(tester, _field(kind: AppFieldKind.currentPassword));
      expect(
        tester.widget<TextField>(find.byType(TextField)).obscureText,
        isTrue,
      );
      final toggle = find.byTooltip('Show password');
      expect(toggle, findsOneWidget);
      final size = tester.getSize(toggle);
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
      await tester.tap(toggle);
      await tester.pump();
      expect(
        tester.widget<TextField>(find.byType(TextField)).obscureText,
        isFalse,
      );
      expect(find.byTooltip('Hide password'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('non-secret kinds have no toggle', (tester) async {
      await pumpThemed(tester, _field(kind: AppFieldKind.email));
      expect(find.byType(IconButton), findsNothing);
    });
  });

  group('lines, count and controller', () {
    testWidgets('several lines start with room for them', (tester) async {
      await pumpThemed(
        tester,
        const AppTextField(label: 'Bio', minLines: 3, maxLines: 6),
      );
      expect(
        tester.getSize(find.byType(TextField)).height,
        greaterThanOrEqualTo(90),
      );
    });

    testWidgets('without a limit of lines it grows with the text', (
      tester,
    ) async {
      final c = TextEditingController(text: List.filled(12, 'line').join('\n'));
      addTearDown(c.dispose);
      await pumpThemed(
        tester,
        AppTextField(label: 'Code', controller: c, maxLines: null),
      );
      expect(
        tester.getSize(find.byType(TextField)).height,
        greaterThan(12 * 20),
      );
      c.clear();
      await tester.pump();
      expect(tester.getSize(find.byType(TextField)).height, 52);
    });

    testWidgets('a message comes and goes without moving the page', (
      tester,
    ) async {
      Future<double> height(String? error) async {
        await pumpThemed(
          tester,
          AppTextField(label: 'Email', error: error, keepsMessageLine: true),
        );
        return tester.getSize(find.byType(AppTextField)).height;
      }

      expect(await height('Enter a valid email'), await height(null));
    });

    testWidgets('it says when it is tapped', (tester) async {
      var taps = 0;
      await pumpThemed(
        tester,
        AppTextField(label: 'Caption', onTap: () => taps++),
      );
      await tester.tap(find.byType(TextField));
      expect(taps, 1);
    });

    testWidgets('one line is 52 dp tall', (tester) async {
      await pumpThemed(tester, _field());
      expect(tester.getSize(find.byType(TextField)).height, 52);
    });

    testWidgets('the count is on the line of the error, at its end', (
      tester,
    ) async {
      await pumpThemed(
        tester,
        _field(error: 'Too long.', limit: 10, remaining: -2),
      );
      final count = find.text('12 / 10');
      expect(
        tester.getCenter(count).dy,
        moreOrLessEquals(
          tester.getCenter(find.text('Too long.')).dy,
          epsilon: 2,
        ),
      );
      expect(
        tester.getRect(count).right,
        tester.getRect(find.byType(TextField)).right,
      );
      expect(
        tester.widget<Text>(count).style!.color,
        Theme.of(tester.element(count)).colorScheme.error,
      );
    });

    testWidgets('the count is spoken with the label', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpThemed(tester, _field(limit: 10, remaining: 7));
      expect(
        _fieldNode(tester).getSemanticsData().label,
        contains('Email address. Characters remaining: 7'),
      );
      expect(find.bySemanticsLabel('3 / 10'), findsNothing);
      await pumpThemed(tester, _field(limit: 10, remaining: -2));
      expect(
        _fieldNode(tester).getSemanticsData().label,
        contains('Characters over the limit: 2'),
      );
      handle.dispose();
    });

    testWidgets('the prefix shows while the field is empty', (tester) async {
      await pumpThemed(
        tester,
        const AppTextField(label: 'Handle', prefixText: '@'),
      );
      expect(find.text('@').hitTestable(), findsOneWidget);
    });

    testWidgets('it is found by its name', (tester) async {
      await pumpThemed(tester, _field());
      expect(find.byKey(const ValueKey('field-Email address')), findsOneWidget);
      await pumpThemed(
        tester,
        const AppTextField(label: 'What’s the plan?', fieldName: 'Title'),
      );
      expect(find.byKey(const ValueKey('field-Title')), findsOneWidget);
    });

    testWidgets('typing reaches the controller', (tester) async {
      final c = TextEditingController();
      addTearDown(c.dispose);
      await pumpThemed(tester, _field(controller: c));
      await tester.enterText(find.byType(TextField), 'a@b.co');
      expect(c.text, 'a@b.co');
    });
  });

  group('colours', () {
    for (final dark in [false, true]) {
      final name = dark ? 'dark' : 'light';
      testWidgets('$name border >= 3:1; focus border is the indicator', (
        tester,
      ) async {
        final focus = FocusNode();
        addTearDown(focus.dispose);
        await pumpThemed(
          tester,
          _field(focusNode: focus),
          brightness: dark ? Brightness.dark : Brightness.light,
        );
        final context = tester.element(find.byType(TextField));
        final theme = Theme.of(context);
        final scheme = theme.colorScheme;
        final fill = theme.inputDecorationTheme.fillColor!;
        final page = Color.alphaBlend(fill, scheme.surface);
        expect(contrast(scheme.outline, page), greaterThanOrEqualTo(3));
        expect(
          contrast(scheme.outline, scheme.surface),
          greaterThanOrEqualTo(3),
        );

        final own = tester
            .widget<InputDecorator>(find.byType(InputDecorator))
            .decoration;
        // No look of its own: the borders are the theme's.
        expect(own.enabledBorder, theme.inputDecorationTheme.enabledBorder);
        expect(own.focusedBorder, theme.inputDecorationTheme.focusedBorder);
        expect(own.enabledBorder!.borderSide.color, scheme.outline);

        focus.requestFocus();
        await tester.pumpAndSettle();
        expect(
          tester.widget<InputDecorator>(find.byType(InputDecorator)).isFocused,
          isTrue,
        );
        final focused = theme.inputDecorationTheme.focusedBorder!;
        expect(focused.borderSide.color, context.appColors.selectedIndicator);
        expect(focused.borderSide.width, 2);
        expect(
          contrast(context.appColors.selectedIndicator, scheme.surface),
          greaterThanOrEqualTo(4.5),
        );
      });

      testWidgets('$name error and ok text >= 4.5:1 on the page', (
        tester,
      ) async {
        await pumpThemed(
          tester,
          _field(error: 'Enter a valid email.'),
          brightness: dark ? Brightness.dark : Brightness.light,
        );
        final context = tester.element(find.byType(TextField));
        final scheme = Theme.of(context).colorScheme;
        final errorText = tester.widget<Text>(
          find.text('Enter a valid email.'),
        );
        expect(errorText.style!.color, scheme.error);
        expect(
          contrast(scheme.error, scheme.surface),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          contrast(context.appColors.selectedIndicator, scheme.surface),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          contrast(scheme.onSurfaceVariant, scheme.surface),
          greaterThanOrEqualTo(4.5),
        );
      });

      testWidgets('$name an error turns the border to the error colour', (
        tester,
      ) async {
        await pumpThemed(
          tester,
          _field(error: 'Enter a valid email.'),
          brightness: dark ? Brightness.dark : Brightness.light,
        );
        final decorator = tester.widget<InputDecorator>(
          find.byType(InputDecorator),
        );
        final theme = Theme.of(tester.element(find.byType(TextField)));
        expect(
          decorator.decoration.enabledBorder,
          theme.inputDecorationTheme.errorBorder,
        );
        expect(
          decorator.decoration.focusedBorder,
          theme.inputDecorationTheme.focusedErrorBorder,
        );
        expect(
          theme.inputDecorationTheme.errorBorder!.borderSide.color,
          theme.colorScheme.error,
        );
        expect(decorator.isFocused, isFalse);
      });
    }
  });

  group('layout matrix', () {
    forEachThemeAndWidth(
      'long error and hint reflow without overflow and keep 48 dp',
      (tester, env) async {
        final handle = tester.ensureSemantics();
        await pumpThemed(
          tester,
          SingleChildScrollView(
            child: _field(
              kind: AppFieldKind.newPassword,
              helper: 'Use at least 12 characters with a mix of words.',
              error: _longError,
            ),
          ),
          brightness: env.brightness,
          size: env.size,
          textScale: env.textScale,
        );
        expect(tester.takeException(), isNull);
        expect(find.text(_longError), findsOneWidget);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        expect(
          tester.getSize(find.byType(TextField)).height,
          greaterThanOrEqualTo(48),
        );
        await expectGolden(
          tester,
          find.byType(AppTextField),
          'text_field',
          env,
        );
        handle.dispose();
      },
      widths: kRedesignWidths,
      textScales: kRedesignTextScales,
      heights: kRedesignHeights,
    );

    forEachThemeAndWidth(
      'label stays above the field and the column grows at 2.0',
      (tester, env) async {
        await pumpThemed(
          tester,
          SingleChildScrollView(child: _field(helper: 'Hint')),
          brightness: env.brightness,
          size: env.size,
          textScale: env.textScale,
        );
        final label = tester.getRect(find.text('Email address'));
        final hint = tester.getRect(find.text('Hint'));
        final field = tester.getRect(find.byType(TextField));
        expect(label.bottom, lessThanOrEqualTo(field.top));
        expect(field.bottom, lessThanOrEqualTo(hint.top));
        expect(tester.takeException(), isNull);
      },
      widths: kRedesignWidths,
      textScales: kRedesignTextScales,
      heights: kRedesignHeights,
    );
  });
}
