import 'package:material_ui/material_ui.dart';

import '../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import '../primitives/display/app_avatar.dart';
import '../primitives/display/app_facepile.dart';

/// An [AppFacepile] of user rows (a List's or a Community's recent members).
/// Decorative, like the pile: the count beside it speaks.
class UserFacepile extends StatelessWidget {
  const UserFacepile({
    super.key,
    required this.people,
    this.size = kAppFacepileSize,
    this.ringColor,
  });

  final List<graph.UserListItem> people;
  final double size;

  /// The surface behind the pile (navy on a hero); null is the page colour.
  final Color? ringColor;

  @override
  Widget build(BuildContext context) => AppFacepile(
    size: size,
    ringColor: ringColor,
    items: [
      for (final p in people)
        AppAvatarStackItem(
          url: p.user.avatarUrl,
          name: p.user.displayName.isEmpty ? p.user.handle : p.user.displayName,
        ),
    ],
  );
}
