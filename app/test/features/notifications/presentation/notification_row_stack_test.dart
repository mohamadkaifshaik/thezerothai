import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/notifications/presentation/widgets/notification_row.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/notifications/v1/notifications.pbenum.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_avatar.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/helpers/geometry.dart';
import '../../../support/fixtures/notifications_fixtures.dart';
import '../../../support/rigs/theme_harness.dart';

/// The grouped avatar stack remains on wider layouts.
void main() {
  common.AuthorSnapshot who(String n) =>
      common.AuthorSnapshot(userId: n, handle: n, displayName: n);

  Future<void> open(
    WidgetTester tester,
    MatrixEnv env, {
    required int actorCount,
    List<common.AuthorSnapshot> actors = const [],
  }) {
    final n = notif(
      'n1',
      minutesAgo: 5,
      type: NotificationType.NOTIFICATION_TYPE_LIKE,
      displayName: 'Riya',
      actorCount: actorCount,
    )..actors.addAll(actors);
    return pumpThemed(
      tester,
      NotificationRow(
        notification: n,
        unread: false,
        now: kNotifBase,
        onTap: () {},
      ),
      brightness: env.brightness,
      size: env.size,
      textScale: env.textScale,
    );
  }

  final stack = find.byKey(const ValueKey('notification-avatar-stack'));

  forEachThemeAndWidth('a grouped row shows the grouped sentence and stacks '
      'avatars on wider layouts', (tester, env) async {
    final semantics = tester.ensureSemantics();
    await open(
      tester,
      env,
      actorCount: 3,
      actors: [who('Riya'), who('Sam'), who('Lee')],
    );
    expectNoOverflow(tester);
    final phone = env.size.width < AppBreakpoints.mobile;
    expect(stack, phone ? findsNothing : findsOneWidget);
    expect(find.byType(AppAvatar), phone ? findsNothing : findsNWidgets(3));
    expect(find.textContaining('Riya', findRichText: true), findsWidgets);
    expect(
      find.bySemanticsLabel(RegExp('Riya and 2 others liked your post.*Sam')),
      findsOneWidget,
    );
    semantics.dispose();
  });

  forEachThemeAndWidth('a grouped row with no actors uses the width’s '
      'single-actor treatment', (tester, env) async {
    await open(tester, env, actorCount: 3);
    expectNoOverflow(tester);
    expect(stack, findsNothing);
    expect(
      find.byType(AppAvatar),
      env.size.width < AppBreakpoints.mobile ? findsNothing : findsOneWidget,
    );
  });

  testWidgets('a single-actor row never stacks', (tester) async {
    await open(
      tester,
      MatrixEnv(
        brightness: Brightness.light,
        size: const Size(360, 800),
        textScale: 1,
      ),
      actorCount: 1,
      actors: [who('Riya')],
    );
    expect(stack, findsNothing);
    expect(find.byType(AppAvatar), findsNothing);
  });
}
