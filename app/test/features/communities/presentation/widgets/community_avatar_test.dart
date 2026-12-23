import 'dart:convert';
import 'dart:typed_data';

import 'package:dzeroth/features/communities/presentation/bloc/create_community_cubit.dart';
import 'package:dzeroth/features/communities/presentation/widgets/community_avatar.dart';
import 'package:dzeroth/features/communities/presentation/widgets/community_avatar_editor.dart';
import 'package:dzeroth/features/communities/presentation/widgets/community_row.dart';
import 'package:dzeroth/gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/primitives/display/app_tile_icon.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';

import '../../../../support/fakes/failing_image_cache.dart';
import '../../../../support/rigs/theme_harness.dart';

// A 1x1 transparent PNG.
final Uint8List _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

void main() {
  group('CommunityAvatar', () {
    testWidgets('no picture: the default tile', (tester) async {
      await pumpThemed(tester, const CommunityAvatar(url: ''));
      expect(find.byType(AppTileIcon), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    });

    testWidgets('a local pick: the image, at the tile size', (tester) async {
      await pumpThemed(
        tester,
        Center(
          child: CommunityAvatar(url: '', bytes: _png, size: 72),
        ),
      );
      expect(find.byType(Image), findsOneWidget);
      expect(find.byType(AppTileIcon), findsNothing);
      expect(tester.getSize(find.byType(CommunityAvatar)), const Size(72, 72));
    });

    testWidgets('a URL that fails to load (HTTP 404) falls back to the tile, '
        'with no error report', (tester) async {
      final cache = useFailingImageCache();
      await pumpThemed(
        tester,
        const Center(child: CommunityAvatar(url: 'https://cdn.test/m/x.webp')),
      );
      await tester.pumpAndSettle();
      expect(cache.requested, ['https://cdn.test/m/x.webp']);
      expect(find.byType(AppTileIcon), findsOneWidget);
      expect(find.byType(Image), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('a community row shows the avatar thumbnail', (tester) async {
    useFailingImageCache();
    await pumpThemed(
      tester,
      CommunityRow(
        community: pb.Community(
          communityId: '1',
          name: 'Chess',
          avatarThumbUrl: 'https://cdn.test/m/1_t.webp',
        ),
        onTap: () {},
      ),
    );
    final avatar = tester.widget<CommunityAvatar>(find.byType(CommunityAvatar));
    expect(avatar.url, 'https://cdn.test/m/1_t.webp');
    expect(avatar.maxDecodePx, 96);
  });

  group('CommunityAvatarEditor', () {
    Future<List<String>> pump(
      WidgetTester tester, {
      String url = '',
      CreateCommunityState state = const CreateCommunityState(),
    }) async {
      final taps = <String>[];
      await pumpThemed(
        tester,
        CommunityAvatarEditor(
          url: url,
          state: state,
          onPick: () => taps.add('pick'),
          onRemove: () => taps.add('remove'),
        ),
      );
      return taps;
    }

    testWidgets('no avatar: Choose photo, no Remove', (tester) async {
      final taps = await pump(tester);
      expect(find.text('Choose photo'), findsOneWidget);
      expect(find.text('Remove'), findsNothing);
      await tester.tap(find.text('Choose photo'));
      expect(taps, ['pick']);
    });

    testWidgets('a stored avatar: Change photo and Remove (48 dp)', (
      tester,
    ) async {
      final taps = await pump(tester, url: 'https://cdn.test/m/a.webp');
      expect(find.text('Change photo'), findsOneWidget);
      final remove = find.widgetWithText(AppPillButton, 'Remove');
      expect(remove, findsOneWidget);
      expect(tester.getSize(remove).height, greaterThanOrEqualTo(48));
      await tester.tap(remove);
      expect(taps, ['remove']);
    });

    testWidgets('removed: the tile and Choose photo again', (tester) async {
      await pump(
        tester,
        url: 'https://cdn.test/m/a.webp',
        state: const CreateCommunityState(avatarRemoved: true),
      );
      final avatar = tester.widget<CommunityAvatar>(
        find.byType(CommunityAvatar),
      );
      expect(avatar.url, isEmpty);
      expect(find.text('Choose photo'), findsOneWidget);
      expect(find.text('Remove'), findsNothing);
    });

    testWidgets('while saving the buttons are disabled', (tester) async {
      final taps = await pump(
        tester,
        url: 'https://cdn.test/m/a.webp',
        state: const CreateCommunityState(busy: true),
      );
      await tester.tap(find.text('Change photo'));
      await tester.tap(find.text('Remove'));
      expect(taps, isEmpty);
    });
  });
}
