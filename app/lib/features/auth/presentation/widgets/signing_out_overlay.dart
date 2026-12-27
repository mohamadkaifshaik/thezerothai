import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/display/app_seats.dart';
import '../bloc/auth_bloc.dart';
import '../bloc/auth_state.dart';

/// Covers the app with a small card that cannot be closed, the instant a sign-out starts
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
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(AppRadius.card),
                  child: SizedBox(
                    width:
                        MediaQuery.sizeOf(context).width < AppBreakpoints.mobile
                        ? 260
                        : 300,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                        vertical: 28,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const _EmptyingSeats(),
                          const SizedBox(height: 18),
                          Text(
                            'Signing out',
                            style: AppTextStyles.dzHeading(theme)
                                .copyWith(fontWeight: AppTypeTokens.weightUi),
                          ),
                          const SizedBox(height: AppSpacing.smd),
                          Text(
                            'Removing your account from this device',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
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

/// Three seats left one after the other, over and over; still, with one left,
/// under reduced motion.
class _EmptyingSeats extends StatefulWidget {
  const _EmptyingSeats();

  @override
  State<_EmptyingSeats> createState() => _EmptyingSeatsState();
}

class _EmptyingSeatsState extends State<_EmptyingSeats>
    with SingleTickerProviderStateMixin {
  static const _seats = 3;

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, _) => AppSeats(
      total: _seats,
      taken: MediaQuery.disableAnimationsOf(context)
          ? 1
          : _seats - (_controller.value * (_seats + 1)).floor(),
      size: 32,
    ),
  );
}
