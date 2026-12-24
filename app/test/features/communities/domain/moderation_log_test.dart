import 'package:dzeroth/features/communities/domain/community_role.dart';
import 'package:dzeroth/features/communities/domain/moderation_log.dart';
import 'package:dzeroth/features/communities/presentation/widgets/community_member_actions.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import 'package:flutter_test/flutter_test.dart';

final _meera = common.AuthorSnapshot(
  userId: 'm',
  handle: 'meeraj',
  displayName: 'Meera',
);
final _dev = common.AuthorSnapshot(userId: 'd', handle: 'dev');

String _sentence(pb.ModerationLogEntry entry, {String? viewer}) =>
    moderationLogSegments(entry, viewerUserId: viewer).map((p) => p.$1).join();

void main() {
  test('every action the server writes has its own sentence', () {
    final sentences = {
      for (final action in pb.ModerationLogAction.values)
        if (action != pb.ModerationLogAction.MODERATION_LOG_ACTION_UNSPECIFIED)
          _sentence(
            pb.ModerationLogEntry(action: action, actor: _meera, target: _dev),
          ),
    };
    expect(sentences, hasLength(pb.ModerationLogAction.values.length - 1));
    expect(sentences, isNot(contains('Moderation action')));
    expect(sentences, contains('Meera hid a post'));
    expect(sentences, contains('Meera banned @dev'));
    expect(sentences, contains('Meera made @dev a moderator'));
  });

  test('the viewer is you; a deleted account and the platform say so', () {
    const ban = pb.ModerationLogAction.MODERATION_LOG_ACTION_BAN;
    final entry = pb.ModerationLogEntry(
      action: ban,
      actor: _meera,
      target: _dev,
    );
    expect(_sentence(entry, viewer: 'm'), 'You banned @dev');
    expect(_sentence(entry, viewer: 'd'), 'Meera banned you');
    expect(
      _sentence(
        pb.ModerationLogEntry(
          action: ban,
          actorDeleted: true,
          targetDeleted: true,
        ),
      ),
      'Deleted account banned a deleted account',
    );
    expect(
      _sentence(
        pb.ModerationLogEntry(
          action: pb.ModerationLogAction.MODERATION_LOG_ACTION_RESTORE,
        ),
      ),
      'The platform restored a post',
    );
  });

  group('what a moderator may do', () {
    List<CommunityMemberAction> of(
      CommunityRole viewer,
      CommunityRole target, {
      bool isSelf = false,
    }) =>
        communityMemberActions(viewer: viewer, target: target, isSelf: isSelf);

    test('the owner', () {
      expect(of(CommunityRole.owner, CommunityRole.member), [
        CommunityMemberAction.remove,
        CommunityMemberAction.ban,
        CommunityMemberAction.makeModerator,
      ]);
      expect(of(CommunityRole.owner, CommunityRole.moderator), [
        CommunityMemberAction.removeModerator,
        CommunityMemberAction.makeOwner,
      ]);
      expect(of(CommunityRole.owner, CommunityRole.banned), [
        CommunityMemberAction.unban,
      ]);
    });

    test('a moderator never acts on the owner or another moderator', () {
      expect(of(CommunityRole.moderator, CommunityRole.member), [
        CommunityMemberAction.remove,
        CommunityMemberAction.ban,
      ]);
      expect(of(CommunityRole.moderator, CommunityRole.moderator), isEmpty);
      expect(of(CommunityRole.moderator, CommunityRole.owner), isEmpty);
    });

    test('nobody else, and nobody on themselves', () {
      for (final viewer in [
        CommunityRole.member,
        CommunityRole.banned,
        CommunityRole.none,
      ]) {
        expect(of(viewer, CommunityRole.member), isEmpty);
      }
      expect(
        of(CommunityRole.owner, CommunityRole.owner, isSelf: true),
        isEmpty,
      );
    });
  });
}
