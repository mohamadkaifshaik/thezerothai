import 'dart:async';

import 'package:flutter/services.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_event.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_state.dart';
import 'package:dzeroth/features/auth/presentation/widgets/signing_out_overlay.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_seats.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _MockAuthBloc extends MockBloc<AuthEvent, AuthState>
    implements AuthBloc {}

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

  testWidgets(
    'failed sign-out keeps one mount and restores the draft and focus',
    (tester) async {
      final auth = _MockAuthBloc();
      const signedIn = AuthState(status: AuthStatus.authenticated);
      final changes = StreamController<AuthState>.broadcast();
      addTearDown(changes.close);
      whenListen(auth, changes.stream, initialState: signedIn);
      var mounts = 0;
      var disposals = 0;
      var submissions = 0;
      final node = FocusNode();
      addTearDown(node.dispose);
      await tester.pumpWidget(
        BlocProvider<AuthBloc>.value(
          value: auth,
          child: MaterialApp(
            home: SigningOutOverlay(
              child: _Probe(
                onMount: () => mounts++,
                onDispose: () => disposals++,
                child: Scaffold(
                  body: TextField(
                    focusNode: node,
                    onSubmitted: (_) => submissions++,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.enterText(find.byType(TextField), 'draft');
      await tester.pump();
      expect(node.hasFocus, isTrue);
      changes.add(signedIn.copyWith(isSigningOut: true));
      await tester.pump();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(node.hasFocus, isFalse);
      expect(submissions, 0);
      changes.add(signedIn.copyWith(failure: AuthBloc.signOutFailure));
      await tester.pumpAndSettle();
      expect(mounts, 1);
      expect(disposals, 0);
      expect(find.text('draft'), findsOneWidget);
      expect(node.hasFocus, isTrue);
    },
  );
  testWidgets('hides overlay when isSigningOut is false', (tester) async {
    final bloc = _MockAuthBloc();
    whenListen(
      bloc,
      const Stream<AuthState>.empty(),
      initialState: const AuthState(status: AuthStatus.authenticated),
    );

    await tester.pumpWidget(wrap(bloc));

    expect(find.byType(AppSeats), findsNothing);
    expect(find.text('Signing out'), findsNothing);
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

    expect(find.byType(AppSeats), findsOneWidget);
    expect(find.text('Signing out'), findsOneWidget);

    final button = find.text('Underlying button');
    expect(button.hitTestable(), findsNothing);
    await tester.tapAt(tester.getCenter(button));
    expect(tapped, 0);
  });
}

class _Probe extends StatefulWidget {
  const _Probe({
    required this.child,
    required this.onMount,
    required this.onDispose,
  });
  final Widget child;
  final VoidCallback onMount, onDispose;
  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> {
  @override
  void initState() {
    super.initState();
    widget.onMount();
  }

  @override
  void dispose() {
    widget.onDispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
