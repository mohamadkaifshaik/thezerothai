import 'package:dzeroth/features/messages/domain/people_source.dart';
import 'package:dzeroth/features/messages/groups/domain/group_chats.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_cubits.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_info_screen.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_member_picker.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:dzeroth/shared/widgets/primitives/display/app_avatar.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/fakes/failing_image_cache.dart';
import 'fake_group_chats.dart';

// Group avatars go through AppAvatar (media audit M-13, F3): a stable cache key,
// a decode at display size, and an expired or missing link falls back to
// initials without an error report.

const _ttlLink = 'https://storage.googleapis.com/b/m/1.webp?X-Goog-Signature=a';

class _OnePage implements PeopleSource {
  @override
  Future<PeoplePage> page({
    required int pageSize,
    required String pageToken,
  }) async => PeoplePage(
    items: [
      graph.UserListItem(
        user: common.AuthorSnapshot(
          userId: 'u-kim',
          handle: 'kim',
          displayName: 'Kim Lee',
          avatarUrl: _ttlLink,
        ),
      ),
    ],
    nextPageToken: '',
  );

  @override
  bool get searchesRemotely => false;

  @override
  Future<List<graph.UserListItem>> search(String query) async => const [];
}

/// The decode size of every avatar image on screen, before any load ends.
List<int?> _decodeWidths(WidgetTester tester) => [
  for (final a in tester.widgetList<CircleAvatar>(find.byType(CircleAvatar)))
    if (a.backgroundImage case final ResizeImage r) r.width,
];

void main() {
  testWidgets('group info: avatars decode at display size and an expired '
      'link shows initials, with no error', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final cache = useFailingImageCache(
      manager: FailingImageCacheManager(statusCode: 403),
    );
    final chats = FakeGroupChats();
    final g = aGroup();
    for (final m in g.members) {
      m.user.avatarUrl = _ttlLink;
    }
    chats.thread = GroupThread(group: g, items: const []);
    final cubit = GroupThreadCubit(chats, kGroupId);
    addTearDown(cubit.close);
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: cubit..load(),
          child: GroupInfoScreen(
            ownUserId: kOwnId,
            onBack: () {},
            onLeft: () {},
            pickPeople: (context, {exclude = const {}, max = 31}) async => null,
          ),
        ),
      ),
    );
    await tester.pump();

    // The two faces of the group (49 dp), then three people (40 dp): at 2x
    // they decode at 98 and 80 px, not the 400 px original.
    expect(find.byType(AppAvatar), findsNWidgets(5));
    expect(_decodeWidths(tester), everyElement(anyOf(98, 80)));

    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(cache.requested, isNotEmpty);
    // In the group's picture and in the list.
    expect(find.text('A'), findsNWidgets(2)); // Ada
    expect(find.text('S'), findsNWidgets(2)); // Sam
  });

  testWidgets('member picker: an expired link shows initials, with no error', (
    tester,
  ) async {
    useFailingImageCache(manager: FailingImageCacheManager(statusCode: 403));
    await tester.pumpWidget(
      MaterialApp(home: GroupMemberPicker(source: _OnePage(), max: 5)),
    );
    await tester.pump();
    expect(find.byType(AppAvatar), findsOneWidget);

    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('KL'), findsOneWidget);
  });
}
