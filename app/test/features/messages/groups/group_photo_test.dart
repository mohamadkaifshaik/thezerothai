import 'dart:async';
import 'dart:typed_data';

import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/messages/groups/domain/group_chats.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_copy.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_cubits.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_info_screen.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_photo_upload.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_picture.dart';
import 'package:dzeroth/features/messages/groups/presentation/new_group_screen.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/primitives/display/app_avatar.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../../support/fakes/fake_people_source.dart';
import 'fake_group_chats.dart';
import 'group_menu.dart';

class _MockPhoto extends Mock implements GroupPhotoUpload {}

/// A 1x1 picture.
final _png = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 13, 0x49, 0x48, //
  0x44, 0x52, 0, 0, 0, 1, 0, 0, 0, 1, 8, 6, 0, 0, 0, 0x1F, 0x15, 0xC4, 0x89,
  0, 0, 0, 13, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x62, 0, 1, 0, 0, 5, 0, 1,
  0x0D, 0x0A, 0x2D, 0xB4, 0, 0, 0, 0, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42,
  0x60, 0x82,
]);

final ada = graph.UserListItem(
  user: common.AuthorSnapshot(
    userId: 'u-ada',
    handle: 'ada',
    displayName: 'Ada',
  ),
);

void main() {
  late FakeGroupChats chats;
  late _MockPhoto photo;
  Uint8List? picked;

  setUp(() {
    chats = FakeGroupChats();
    photo = _MockPhoto();
    picked = null;
    when(() => photo.preview).thenAnswer((_) => picked);
    when(photo.pick).thenAnswer((_) async {
      picked = _png;
      return true;
    });
    when(photo.discard).thenAnswer((_) => picked = null);
    when(photo.upload).thenAnswer((_) async => 'm1');
  });

  group('a new group', () {
    Future<List<pb.Group>> pump(WidgetTester tester) async {
      final created = <pb.Group>[];
      await tester.pumpWidget(
        MaterialApp(
          home: NewGroupScreen(
            chats: chats,
            people: FakePeopleSource(people: [ada]),
            photo: photo,
            onCreated: created.add,
            onCancel: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      return created;
    }

    Future<void> create(WidgetTester tester) async {
      await tester.enterText(find.byType(TextField).first, 'Trip');
      await tester.tap(find.text('Ada'));
      await tester.pump();
      await tester.tap(find.text('Create'));
      await tester.pump();
      await tester.pump();
    }

    testWidgets('its photo is set once it is there', (tester) async {
      final created = await pump(tester);
      await tester.tap(find.byTooltip(kGroupAddPhoto));
      await tester.pumpAndSettle();
      expect(find.byTooltip(kGroupChangePhoto), findsOneWidget);
      verifyNever(photo.upload);

      await create(tester);
      expect(chats.calls, ['create Trip u-ada', 'settings photo=m1']);
      expect(created.single.avatarUrl, 'https://x.test/m1');
    });

    testWidgets('a picked photo can be taken off again', (tester) async {
      await pump(tester);
      await tester.tap(find.byTooltip(kGroupAddPhoto));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(kGroupChangePhoto));
      await tester.pumpAndSettle();
      await tester.tap(find.text(kGroupRemovePhoto));
      await tester.pumpAndSettle();
      expect(find.byTooltip(kGroupAddPhoto), findsOneWidget);
      await create(tester);
      expect(chats.calls, ['create Trip u-ada']);
    });

    testWidgets('a photo that does not go up leaves the group, and says so', (
      tester,
    ) async {
      when(photo.upload).thenThrow(const UnknownApiException('x'));
      final created = await pump(tester);
      await tester.tap(find.byTooltip(kGroupAddPhoto));
      await tester.pumpAndSettle();
      await create(tester);
      expect(created.single.name, 'Trip');
      expect(find.text(kGroupPhotoNotAdded), findsOneWidget);
    });
  });

  group('info', () {
    Future<void> pump(WidgetTester tester, pb.Group group) async {
      chats.thread = GroupThread(group: group, items: const []);
      final cubit = GroupThreadCubit(chats, kGroupId);
      addTearDown(cubit.close);
      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider.value(
            value: cubit..load(),
            child: GroupInfoScreen(
              ownUserId: kOwnId,
              photo: photo,
              onBack: () {},
              onLeft: () {},
              pickPeople: (_, {exclude = const {}, max = 31}) async => null,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('a photo is added, then removed', (tester) async {
      await pump(tester, aGroup());
      await openGroupMenu(tester);
      expect(find.text(kGroupRemovePhoto), findsNothing);
      await tester.tap(find.text(kGroupAddPhoto));
      await tester.pumpAndSettle();
      expect(chats.calls, contains('settings photo=m1'));
      final picture = tester.widget<AppAvatar>(
        find.descendant(
          of: find.byType(GroupPicture),
          matching: find.byType(AppAvatar),
        ),
      );
      expect(picture.url, 'https://x.test/m1');

      await openGroupMenu(tester);
      expect(find.text(kGroupChangePhoto), findsOneWidget);
      await tester.tap(find.text(kGroupRemovePhoto));
      await tester.pumpAndSettle();
      expect(chats.calls, contains('settings photo='));
    });

    testWidgets('a photo on its way is set although the page was left', (
      tester,
    ) async {
      final sent = Completer<String?>();
      when(photo.upload).thenAnswer((_) => sent.future);
      chats.thread = GroupThread(group: aGroup(), items: const []);
      await tester.pumpWidget(
        MaterialApp(
          // As the route does it: leaving closes the cubit.
          home: BlocProvider(
            create: (_) => GroupThreadCubit(chats, kGroupId)..load(),
            child: GroupInfoScreen(
              ownUserId: kOwnId,
              photo: photo,
              onBack: () {},
              onLeft: () {},
              pickPeople: (_, {exclude = const {}, max = 31}) async => null,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await openGroupMenu(tester);
      await tester.tap(find.text(kGroupAddPhoto));
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
      sent.complete('m1');
      await tester.pumpAndSettle();
      expect(chats.calls, contains('settings photo=m1'));
    });

    testWidgets('a file that is no photo says so and sends nothing', (
      tester,
    ) async {
      when(photo.pick).thenThrow(StateError('not an image'));
      await pump(tester, aGroup());
      await openGroupMenu(tester);
      await tester.tap(find.text(kGroupAddPhoto));
      await tester.pumpAndSettle();
      expect(find.text(kGroupPhotoUnusable), findsOneWidget);
      verifyNever(photo.upload);
    });

    testWidgets('who may not edit the group is not offered it', (tester) async {
      await pump(tester, aGroup(admin: false)..infoAdminsOnly = true);
      await openGroupMenu(tester);
      expect(find.text(kGroupAddPhoto), findsNothing);
    });
  });
}
