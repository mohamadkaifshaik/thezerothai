import 'package:dzeroth/features/communities/domain/community_role.dart';
import 'package:dzeroth/features/communities/presentation/widgets/community_directory_phone.dart';
import 'package:dzeroth/features/communities/presentation/widgets/community_member_actions.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:dzeroth/shared/widgets/user/protected_badge.dart';
import 'package:dzeroth/shared/widgets/user/verified_badge.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/helpers/geometry.dart';
import '../../../../support/rigs/theme_harness.dart';
import '../../../../support/helpers/verified_ticks.dart';

const _long =
    'A very long display name that would fill the whole row and more again';

/// The verified tick after a member's name in the phone member directory.
void main() {
  graph.UserListItem member({
    String name = 'Mina',
    bool isPrivate = false,
    bool brand = false,
    bool subscriber = false,
  }) => graph.UserListItem(
    user: withTick(
      common.AuthorSnapshot(
        userId: 'u1',
        handle: 'mina',
        displayName: name,
        isPrivate: isPrivate,
      ),
      brand: brand,
      subscriber: subscriber,
    ),
  );

  Future<void> pumpRow(
    WidgetTester tester,
    graph.UserListItem item, {
    MatrixEnv? env,
  }) => pumpThemed(
    tester,
    CommunityDirectoryMemberRow(
      item: item,
      role: CommunityRole.member,
      isSelf: false,
      actions: const [CommunityMemberAction.ban],
      busy: false,
      onAction: (_) {},
    ),
    brightness: env?.brightness ?? Brightness.light,
    size: env?.size ?? const Size(360, 800),
    textScale: env?.textScale ?? 1,
  );

  for (final (brand, subscriber, kind) in kTickCases) {
    testWidgets(tickCaseName(brand, subscriber, kind), (tester) async {
      await pumpRow(tester, member(brand: brand, subscriber: subscriber));
      expect(shownTick(tester), kind);
    });
  }

  forEachThemeAndWidth('a long name gives way: the tick stays on its line '
      'before the lock', (tester, env) async {
    await pumpRow(
      tester,
      member(name: _long, isPrivate: true, subscriber: true),
      env: env,
    );
    expectNoOverflow(tester);
    expectTickAfterName(tester, find.text(_long), env.size.width);
    final tick = tester.getRect(find.byType(VerifiedBadge));
    final lock = tester.getRect(find.byType(ProtectedBadge));
    expect(
      lock.left >= tick.right || lock.top >= tick.bottom,
      isTrue,
      reason: 'the lock follows the tick (or wraps under it)',
    );
  }, textScales: kMatrixTextScalesLarge);
}
