import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/display/app_seats.dart';
import '../../../shared/widgets/primitives/layout/app_notice_page.dart';
import '../../auth/presentation/bloc/auth_bloc.dart';
import '../../auth/presentation/bloc/auth_event.dart';

/// Final page after DeleteAccount was accepted, reachable signed out: what
/// happens next, and the way back to the start.
class AccountDeletedScreen extends StatelessWidget {
  const AccountDeletedScreen({super.key, this.deletedUid});

  /// The account the deletion flow deleted (the route's `extra`); null after
  /// a reload. The sign-out below is bound to it.
  final String? deletedUid;

  @override
  Widget build(BuildContext context) {
    return AppNoticePage(
      art: const ExcludeSemantics(
        child: AppSeats(total: 3, taken: 0, size: 48),
      ),
      title: 'Your account is being deleted',
      message:
          "You've been signed out. It can take a little while to finish, and "
          "you don't need to do anything. Backups expire within 14 days.",
      actions: [
        AppPillButton(
          label: 'Back to the start',
          size: AppButtonSize.large,
          onPressed: () {
            // Idempotent: makes sure the session is gone even if the first
            // sign-out has not landed yet. Bound to the deleted account. With
            // none known (a reload or a typed URL: the page is reachable while
            // signed in) the sign-out arms nothing, so whoever is signed in
            // keeps their encrypted history; a real deletion's wipe was
            // already journalled when the server accepted it.
            final auth = context.read<AuthBloc>();
            if (auth.state.isAuthenticated) {
              final deleted = deletedUid;
              auth.add(
                deleted != null
                    ? AuthSignOutRequested(
                        reason: SessionEnd.accountDeleted,
                        uid: deleted,
                      )
                    : const AuthSignOutRequested(arm: false),
              );
            }
            context.go(AppRouter.welcomePath);
          },
        ),
      ],
    );
  }
}
