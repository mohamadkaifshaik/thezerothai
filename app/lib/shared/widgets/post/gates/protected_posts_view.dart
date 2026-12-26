import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../primitives/feedback/app_empty_view.dart';

/// What a stranger sees in place of a protected account's posts (X's own wording):
/// a lock, "These posts are protected" and how to get access.
/// The same view stands in for every tab, so the tab bar is not shown with it.
/// Also used by the Followers / Following lists, whose members are protected too
/// ([title] / [message] differ there).
class ProtectedPostsView extends StatelessWidget {
  const ProtectedPostsView({
    super.key,
    this.handle,
    this.title = 'These posts are protected',
    this.message,
    this.action,
  });

  final String? handle;
  final String title;

  /// Replaces the default "Only approved followers can see @handle's posts.
  /// To request access, tap Follow."
  final String? message;

  /// The way in (Follow), under the message.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      child: AppEmptyView(
        icon: DzIcons.lock,
        title: title,
        subtitle:
            message ??
            "Only approved followers can see ${handle == null ? "this account's" : "@$handle's"} "
                'posts. To request access, tap Follow.',
        action: action,
      ),
    );
  }
}
