import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../auth/presentation/bloc/auth_bloc.dart';
import '../../data/moderation_admin_repository.dart';
import 'console_cubits.dart';

/// Gives [child] a [StaffRoleCubit] for the signed-in account and loads it
/// (one memoised GetStaffRole per account per session). Without a
/// [ModerationAdminRepository] in the tree (a test harness) or nobody signed
/// in, [child] gets no cubit and the console entry stays hidden.
class StaffRoleScope extends StatelessWidget {
  const StaffRoleScope({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final repository = context.read<ModerationAdminRepository?>();
    final uid = context.select((AuthBloc bloc) => bloc.state.user?.uid);
    if (repository == null || uid == null || uid.isEmpty) return child;
    return BlocProvider<StaffRoleCubit>(
      key: ValueKey(uid),
      create: (_) => StaffRoleCubit(repository: repository, uid: uid)..load(),
      child: child,
    );
  }
}
