import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../bloc/auth_bloc.dart';
import '../bloc/auth_state.dart';

/// Covers the app with a non-dismissible loader the instant a sign-out starts
/// (`AuthState.isSigningOut`), so the user gets immediate feedback while
/// pre-sign-out hooks and Firebase sign-out finish. The app underneath stays
/// mounted in case sign-out fails.
class SigningOutOverlay extends StatefulWidget {
  const SigningOutOverlay({super.key, required this.child});

  final Widget child;

  @override
  State<SigningOutOverlay> createState() => _SigningOutOverlayState();
}

class _SigningOutOverlayState extends State<SigningOutOverlay> {
  FocusNode? _previous;
  String? _uid;

  void _focusChanged(BuildContext context, AuthState state) {
    if (state.isSigningOut) {
      _uid = state.user?.uid;
      _previous = FocusManager.instance.primaryFocus;
      return;
    }
    final node = _previous;
    _previous = null;
    if (node == null || !state.isAuthenticated || _uid != state.user?.uid) {
      return;
    }
    // ExcludeFocus must release the route before a field can regain focus.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final auth = this.context.read<AuthBloc>().state;
      final target = node.context;
      if (auth.isSigningOut ||
          !auth.isAuthenticated ||
          auth.user?.uid != _uid ||
          target == null ||
          !target.mounted ||
          !node.canRequestFocus ||
          ModalRoute.of(target)?.isCurrent == false) {
        return;
      }
      node.requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) => BlocConsumer<AuthBloc, AuthState>(
    listenWhen: (a, b) => a.isSigningOut != b.isSigningOut,
    buildWhen: (a, b) => a.isSigningOut != b.isSigningOut,
    listener: _focusChanged,
    builder: (context, state) {
      final signingOut = state.isSigningOut;
      final theme = Theme.of(context);
      final colors = theme.colorScheme;
      final reduceMotion = MediaQuery.disableAnimationsOf(context);
      return Stack(
        fit: StackFit.expand,
        children: [
          ExcludeFocus(
            excluding: signingOut,
            child: IgnorePointer(
              ignoring: signingOut,
              child: ExcludeSemantics(
                excluding: signingOut,
                child: widget.child,
              ),
            ),
          ),
          if (signingOut) ...[
            ModalBarrier(
              dismissible: false,
              color: colors.scrim.withValues(alpha: 0.45),
            ),
            Center(
              child: Semantics(
                liveRegion: true,
                label: 'Signing out',
                excludeSemantics: true,
                child: Material(
                  color: colors.surfaceContainerHigh,
                  elevation: 4,
                  borderRadius: BorderRadius.circular(AppRadius.field),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.xl,
                      vertical: AppSpacing.lg,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: AppIconSize.lg,
                          height: AppIconSize.lg,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: context.appColors.accentText,
                            value: reduceMotion ? 0.75 : null,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        Text(
                          'Signing out…',
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: colors.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      );
    },
  );
}
