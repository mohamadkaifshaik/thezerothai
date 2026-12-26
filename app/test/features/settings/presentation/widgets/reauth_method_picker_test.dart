import 'package:dzeroth/features/auth/data/auth_repository.dart';
import 'package:dzeroth/features/settings/presentation/widgets/confirm_its_you.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockAuthRepository extends Mock implements AuthRepository {}

class _MockFirebaseAuth extends Mock implements fb.FirebaseAuth {}

class _MockFirebaseUser extends Mock implements fb.User {}

class _MockUserInfo extends Mock implements fb.UserInfo {}

class _MockUserCredential extends Mock implements fb.UserCredential {}

void main() {
  setUpAll(() {
    registerFallbackValue(
      fb.EmailAuthProvider.credential(email: 'a@b.com', password: 'pw'),
    );
  });

  group('confirmItsYou re-auth method picker', () {
    late _MockAuthRepository authRepo;

    setUp(() {
      authRepo = _MockAuthRepository();
      when(() => authRepo.reauthUsesPassword).thenReturn(false);
    });

    testWidgets(
      'shows picker when multiple providers are linked and re-authenticates '
      'with the user-selected provider (password over thief-linked Google)',
      (tester) async {
        when(() => authRepo.linkedSignInProviders).thenReturn(
          const ['google.com', 'password'],
        );
        when(
          () => authRepo.reauthenticateWithProvider(
            'password',
            promptPassword: any(named: 'promptPassword'),
          ),
        ).thenAnswer((invocation) async {
          final prompt =
              invocation.namedArguments[#promptPassword]
                  as Future<String?> Function()?;
          final pw = await prompt?.call();
          expect(pw, 'my-secret');
          return const ReauthResult();
        });

        bool? result;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () async {
                    result = await confirmItsYou(context, authRepo);
                  },
                  child: const Text('Trigger'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Trigger'));
        await tester.pumpAndSettle();

        // Picker offers both Google and Email and password.
        expect(find.text('Google'), findsOneWidget);
        expect(find.text('Email and password'), findsOneWidget);

        // User chooses Email and password instead of Google.
        await tester.tap(find.text('Email and password'));
        await tester.pumpAndSettle();

        // Password prompt dialog opens.
        await tester.enterText(find.byType(TextField), 'my-secret');
        await tester.pump();
        await tester.tap(find.text('Continue'));
        await tester.pumpAndSettle();

        expect(result, isTrue);
        verify(
          () => authRepo.reauthenticateWithProvider(
            'password',
            promptPassword: any(named: 'promptPassword'),
          ),
        ).called(1);
        verifyNever(
          () => authRepo.reauthenticateWithProvider(
            'google.com',
            promptPassword: any(named: 'promptPassword'),
          ),
        );
      },
    );

    testWidgets('cancelling the picker returns false without calling reauth', (
      tester,
    ) async {
      when(() => authRepo.linkedSignInProviders).thenReturn(
        const ['google.com', 'apple.com'],
      );

      bool? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  result = await confirmItsYou(context, authRepo);
                },
                child: const Text('Trigger'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Trigger'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(result, isFalse);
      verifyNever(
        () => authRepo.reauthenticateWithProvider(
          any(),
          promptPassword: any(named: 'promptPassword'),
        ),
      );
    });
  });

  group('AuthRepository.linkedSignInProviders & reauthenticateWithProvider', () {
    late _MockFirebaseAuth firebaseAuth;
    late _MockFirebaseUser user;

    setUp(() {
      firebaseAuth = _MockFirebaseAuth();
      user = _MockFirebaseUser();
      when(() => firebaseAuth.currentUser).thenReturn(user);
      when(() => user.uid).thenReturn('uid-1');
      when(() => user.email).thenReturn('owner@example.com');
      when(() => user.getIdToken(true)).thenAnswer((_) async => 'fresh-token');
      when(
        () => user.reauthenticateWithCredential(any()),
      ).thenAnswer((_) async => _MockUserCredential());
    });

    test('linkedSignInProviders returns supported providers in order', () {
      final pw = _MockUserInfo();
      final google = _MockUserInfo();
      final phone = _MockUserInfo();
      when(() => pw.providerId).thenReturn('password');
      when(() => google.providerId).thenReturn('google.com');
      when(() => phone.providerId).thenReturn('phone');
      when(() => user.providerData).thenReturn([pw, phone, google]);

      final repo = AuthRepository(firebaseAuth: firebaseAuth, isWeb: false);
      expect(repo.linkedSignInProviders, ['google.com', 'password']);
    });

    test('reauthenticateWithProvider("password") works even when Google is linked', () async {
      final pw = _MockUserInfo();
      final google = _MockUserInfo();
      when(() => pw.providerId).thenReturn('password');
      when(() => google.providerId).thenReturn('google.com');
      when(() => user.providerData).thenReturn([google, pw]);

      final repo = AuthRepository(firebaseAuth: firebaseAuth, isWeb: false);
      await repo.reauthenticateWithProvider('password', password: 'secret-pw');

      verify(() => user.reauthenticateWithCredential(any())).called(1);
      verify(() => user.getIdToken(true)).called(1);
    });
  });
}
