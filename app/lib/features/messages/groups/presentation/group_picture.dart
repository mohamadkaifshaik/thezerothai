import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/common/v1/common.pb.dart' as common;
import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../../../shared/widgets/primitives/display/app_avatar.dart';

/// How many faces a group's picture shows.
const _kFaces = 2;

/// The members besides [ownUserId] a group's picture shows: the faces of a
/// list row, else the first members of an opened group.
List<common.AuthorSnapshot> groupFaces(
  pb.Group group, {
  required String ownUserId,
}) => group.faces.isNotEmpty
    ? group.faces.take(_kFaces).toList()
    : [
        for (final m in group.members)
          if (m.user.userId != ownUserId && m.user.handle.isNotEmpty) m.user,
      ].take(_kFaces).toList();

const _groupTints = [
  AppPalette.communityAvatarPurple,
  AppPalette.communityAvatarBlue,
  AppPalette.navy,
  AppPalette.tealText,
];

/// The colour behind the initials of a group called [name]: deeper than a
/// person's, so the two are told apart.
Color groupTint(BuildContext context, String name) {
  final tint =
      _groupTints[avatarTintIndex(name, tintCount: _groupTints.length)];
  final theme = Theme.of(context);
  // Navy is the page itself in the dark theme.
  return tint == AppPalette.navy && theme.brightness == Brightness.dark
      ? theme.colorScheme.surfaceContainerHighest
      : tint;
}

/// A group's picture: its photo, else two of its members, one over the other, in a square of
/// [size]. With one other member the second place is the group's initials, and
/// with nobody known the initials stand alone.
class GroupPicture extends StatelessWidget {
  const GroupPicture({
    super.key,
    required this.group,
    required this.ownUserId,
    required this.size,
  });

  final pb.Group group;
  final String ownUserId;
  final double size;

  @override
  Widget build(BuildContext context) {
    final faces = groupFaces(group, ownUserId: ownUserId);
    Widget initials(double diameter) => AppAvatar(
      url: '',
      radius: diameter / 2,
      name: group.name,
      fallbackTint: groupTint(context, group.name),
    );
    final photo = size > 60 ? group.avatarUrl : group.avatarThumbUrl;
    if (photo.isNotEmpty) {
      return ExcludeSemantics(
        child: AppAvatar(
          url: photo,
          radius: size / 2,
          name: group.name,
          fallbackTint: groupTint(context, group.name),
        ),
      );
    }
    if (faces.isEmpty) return ExcludeSemantics(child: initials(size));
    // Each face is two thirds of the square; the front one has a ring of the
    // page's colour.
    final face = (size * 0.68).roundToDouble();
    const ring = 2.0;
    // One letter each: the front face covers a part of the other.
    Widget of(common.AuthorSnapshot user) {
      final name = user.displayName.isEmpty ? user.handle : user.displayName;
      return AppAvatar(
        url: user.avatarUrl,
        radius: face / 2,
        name: name.split(' ').first,
        tintName: name,
      );
    }

    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            PositionedDirectional(start: 0, top: 0, child: of(faces.first)),
            PositionedDirectional(
              end: -ring,
              bottom: -ring,
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  shape: const CircleBorder(),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(ring),
                  child: faces.length > 1 ? of(faces[1]) : initials(face),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
