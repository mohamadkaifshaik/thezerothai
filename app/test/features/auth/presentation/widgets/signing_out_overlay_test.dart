import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_event.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_state.dart';
import 'package:dzeroth/features/auth/presentation/widgets/signing_out_overlay.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _MockAuthBloc extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

void main() {
  Widget wrap(AuthBloc bloc, {VoidCallback? onTap}) {
    return BlocProvider<AuthBloc>.value(
      value: bloc,
      child: MaterialApp(
        home: SigningOutOverlay(
          child: Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: onTap ?? () {},
                child: const Text('Underlying button'),
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('hides overlay when isSigningOut is false', (tester) async {
    final bloc = _MockAuthBloc();
    whenListen(
      bloc,
      const Stream<AuthState>.empty(),
      initialState: const AuthState(status: AuthStatus.authenticated),
    );

    await tester.pumpWidget(wrap(bloc));

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Signing out…'), findsNothing);
    expect(find.text('Underlying button'), findsOneWidget);
  });

  testWidgets('shows loader and blocks taps while isSigningOut is true', (
    tester,
  ) async {
    final bloc = _MockAuthBloc();
    whenListen(
      bloc,
      const Stream<AuthState>.empty(),
      initialState: const AuthState(
        status: AuthStatus.authenticated,
        isSigningOut: true,
      ),
    );
    var tapped = 0;

    await tester.pumpWidget(wrap(bloc, onTap: () => tapped++));

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Signing out…'), findsOneWidget);

    await tester.tap(find.text('Underlying button'), warnIfMissed: false);
    expect(tapped, 0);
  });
}
