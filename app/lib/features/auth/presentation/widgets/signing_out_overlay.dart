import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../bloc/auth_bloc.dart';

/// Covers the app with a non-dismissible loader the instant a sign-out starts
/// (`AuthState.isSigningOut`), so the user gets immediate feedback while
/// pre-sign-out hooks and Firebase sign-out finish. The app underneath stays
/// mounted in case sign-out fails.
class SigningOutOverlay extends StatelessWidget {
  const SigningOutOverlay({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final signingOut = context.select(
      (AuthBloc bloc) => bloc.state.isSigningOut,
    );
    if (!signingOut) return child;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        child,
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
              borderRadius: BorderRadius.circular(AppRadius.lg),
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
    );
  }
}
