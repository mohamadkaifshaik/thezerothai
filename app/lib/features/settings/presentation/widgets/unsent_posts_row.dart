import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/session_wiring.dart' show UnexpectedErrorReporter;
import '../../../../shared/widgets/primitives/layout/settings_group.dart';
import '../../../auth/presentation/bloc/auth_bloc.dart';
import '../../../posts/data/drafts_repository.dart';
import '../../../posts/data/unsent_posts_store.dart';
import '../../../posts/presentation/composer/post_sender.dart';
import '../../../posts/presentation/drafts/unsent_posts_cubit.dart';
import '../../../posts/presentation/drafts/draft_dialogs.dart';

/// The title of the Settings row that deletes the account's unsent posts.
const kUnsentPostsRowTitle = 'Delete unsent posts on this device';

/// The snackbars after the row's action.
const kUnsentPostsDeleted = 'Unsent posts deleted from this device.';
const kUnsentPostsDeleteFailed =
    "Couldn't delete your unsent posts. Try again.";

class UnsentPostsScope extends StatelessWidget {
  const UnsentPostsScope({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final drafts = context.read<DraftsRepository?>();
    final uid = context.select((AuthBloc bloc) => bloc.state.user?.uid);
    if (drafts == null || uid == null || uid.isEmpty) return child;
    return BlocProvider<UnsentPostsCubit>(
      key: ValueKey(uid),
      lazy: false,
      create: (context) => UnsentPostsCubit(
        repository: drafts,
        uid: uid,
        photos: context.read<UnsentPostsStore?>(),
        deleteStored: context.read<PostSender?>()?.deleteUnsentPosts,
        onUnexpectedError: context.read<UnexpectedErrorReporter?>(),
      ),
      child: child,
    );
  }
}

/// "Delete unsent posts on this device" (security L-5): the way to
/// remove the account's drafts when the `drafts` flag is off and `/drafts`
/// redirects Home, and a plain privacy control on a shared device when it is
/// on. The Settings list builds it only while this account has rows here
/// ([count] above 0); needs an [UnsentPostsCubit] above it. A tap asks first
/// (`showDiscardDraftsDialog`), then deletes this uid's rows; it never opens
/// `/drafts`. 0 RPCs.
class UnsentPostsRow extends StatelessWidget {
  const UnsentPostsRow({super.key, required this.count});

  final int count;

  @override
  Widget build(BuildContext context) => SettingsRow(
    icon: Icons.delete_sweep_outlined,
    title: kUnsentPostsRowTitle,
    subtitle: count == 1 ? '1 unsent post' : '$count unsent posts',
    showChevron: false,
    onTap: () => confirmDeleteUnsentPosts(context),
  );
}

Future<void> confirmDeleteUnsentPosts(BuildContext context) async {
  final cubit = context.read<UnsentPostsCubit?>();
  final messenger = ScaffoldMessenger.of(context);
  final count = cubit?.state ?? 0;
  if (cubit == null || count == 0) {
    messenger
      ..clearSnackBars()
      ..showSnackBar(const SnackBar(content: Text('No unsent posts')));
    return;
  }
  final confirmed = await showDiscardDraftsDialog(context, count: count);
  if (!confirmed || !context.mounted || cubit.isClosed) return;
  final deleted = await cubit.deleteAll();
  if (!context.mounted) return;
  messenger
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        content: Text(deleted ? kUnsentPostsDeleted : kUnsentPostsDeleteFailed),
      ),
    );
}
