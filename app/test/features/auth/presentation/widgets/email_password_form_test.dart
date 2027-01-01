import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/auth/presentation/widgets/email_password_form.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

// What a password manager, a keyboard and a person rely on in the form of the
// sign-in and the sign-up page.

void main() {
  late List<(String, String)> sent;

  /// How often the page around the form was built.
  late int pages;

  Future<void> pump(
    WidgetTester tester, {
    required bool signUp,
    bool busy = false,
  }) async {
    sent = [];
    pages = 0;
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(390, 900);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appLightTheme,
        home: Scaffold(
          body: SingleChildScrollView(
            child: EmailPasswordForm(
              submitLabel: 'Go',
              newPassword: signUp,
              isSubmitting: busy,
              showSubmitSpinner: false,
              onSubmit: (email, password) => sent.add((email, password)),
              builder: (_, fields, submit) {
                pages++;
                return Column(children: [fields, submit]);
              },
            ),
          ),
        ),
      ),
    );
  }

  Finder field(int i) => find.byType(TextField).at(i);
  TextField at(WidgetTester tester, int i) => tester.widget(field(i));
  Future<void> type(WidgetTester tester, int i, String text) async {
    await tester.enterText(field(i), text);
    await tester.pump();
  }

  testWidgets('each field names itself to a password manager', (tester) async {
    await pump(tester, signUp: false);
    expect(at(tester, 0).autofillHints, [AutofillHints.email]);
    expect(at(tester, 1).autofillHints, [AutofillHints.password]);
    // One group, so that both are filled and saved together.
    for (final i in [0, 1]) {
      expect(
        find.ancestor(of: field(i), matching: find.byType(AutofillGroup)),
        findsOneWidget,
      );
    }
    await pump(tester, signUp: true);
    expect(at(tester, 0).autofillHints, [AutofillHints.email]);
    expect(at(tester, 1).autofillHints, [AutofillHints.newPassword]);
    // Once: it can be shown to check it.
    expect(find.byType(TextField), findsNWidgets(2));
  });

  testWidgets('the email has the keyboard with the @', (tester) async {
    await pump(tester, signUp: false);
    expect(at(tester, 0).keyboardType, TextInputType.emailAddress);
    expect(at(tester, 0).autocorrect, isFalse);
    // Android draws a password keyboard, without the @, when these are off.
    expect(at(tester, 0).enableSuggestions, isTrue);
  });

  testWidgets('passwords are hidden, and not corrected or suggested', (
    tester,
  ) async {
    await pump(tester, signUp: true);
    expect(at(tester, 1).obscureText, isTrue);
    expect(at(tester, 1).autocorrect, isFalse);
    expect(at(tester, 1).enableSuggestions, isFalse);
    await tester.tap(find.byTooltip('Show password'));
    await tester.pump();
    expect(at(tester, 1).obscureText, isFalse);
  });

  for (final length in [14, 15, 64]) {
    testWidgets('sign up with $length code points', (tester) async {
      await pump(tester, signUp: true);
      final password = '${'x' * (length - 1)}🙂';
      await type(tester, 0, 'a@b.co');
      await type(tester, 1, password);
      await tester.tap(find.text('Go'));
      await tester.pump();
      if (length < 15) {
        expect(sent, isEmpty);
        expect(find.text('Use at least 15 characters'), findsWidgets);
      } else {
        expect(sent, [('a@b.co', password)]);
      }
    });
  }

  testWidgets('Enter goes on to the next field and sends from the last', (
    tester,
  ) async {
    await pump(tester, signUp: true);
    expect(at(tester, 0).textInputAction, TextInputAction.next);
    expect(at(tester, 1).textInputAction, TextInputAction.done);
    await type(tester, 0, ' a@b.co ');
    await type(tester, 1, 'password1 long enough');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    expect(sent, [('a@b.co', 'password1 long enough')]);
  });

  testWidgets('a field says what is wrong once it was left, not while it is '
      'typed in for the first time', (tester) async {
    await pump(tester, signUp: true);
    await type(tester, 0, 'a');
    expect(find.text('Enter a valid email'), findsNothing);
    await type(tester, 1, 'short');
    expect(find.text('Enter a valid email'), findsOneWidget);
    expect(find.text('Use at least 15 characters'), findsNothing);
    // From then on it follows the typing.
    await type(tester, 0, 'a@b.co');
    expect(find.text('Enter a valid email'), findsNothing);
    expect(find.text('Use at least 15 characters'), findsOneWidget);
  });

  testWidgets('a field left empty says nothing', (tester) async {
    await pump(tester, signUp: true);
    await tester.tap(field(0));
    await tester.pump();
    await tester.tap(field(1));
    await tester.pump();
    expect(find.text('Enter your email'), findsNothing);
  });

  testWidgets('sending shows what is missing everywhere, and nothing is sent', (
    tester,
  ) async {
    await pump(tester, signUp: false);
    await tester.tap(find.text('Go'));
    await tester.pump();
    expect(find.text('Enter your email'), findsOneWidget);
    expect(find.text('Enter your password'), findsOneWidget);
    expect(sent, isEmpty);
    await type(tester, 0, 'a@b.co');
    expect(find.text('Enter your email'), findsNothing);
    expect(find.text('Enter your password'), findsOneWidget);
  });

  testWidgets('an error of the email does not move the page', (tester) async {
    await pump(tester, signUp: false);
    final before = tester.getTopLeft(field(1));
    await type(tester, 0, 'a');
    await tester.tap(field(1));
    await tester.pump();
    expect(find.text('Enter a valid email'), findsOneWidget);
    expect(tester.getTopLeft(field(1)), before);
  });

  testWidgets('typing does not build the page around the form again', (
    tester,
  ) async {
    await pump(tester, signUp: true);
    await type(tester, 0, 'a');
    await type(tester, 1, 'password1 long enough');
    expect(pages, 1);
  });

  testWidgets('while it sends, the fields are off', (tester) async {
    await pump(tester, signUp: true, busy: true);
    for (final i in [0, 1]) {
      expect(at(tester, i).enabled, isFalse);
    }
  });
}
