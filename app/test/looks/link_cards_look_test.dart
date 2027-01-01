import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/share/share_links.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/communities/data/communities_repository.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/lists/data/lists_repository.dart';
import 'package:dzeroth/features/onboarding/data/identity_repository.dart';
import 'package:dzeroth/features/posts/data/posts_repository.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/communities/v1/communities.pb.dart'
    as communities;
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/gen/dzeroth/lists/v1/lists.pb.dart' as lists;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/post/card/post_card_link_preview.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

import '../support/fakes/drawn_pictures.dart';
import '../support/helpers/screen_golden.dart';
import '../support/helpers/screen_looks.dart';

// The card of each kind of link to this app, and one that can't be read.

class _Posts extends Mock implements PostsRepository {}

class _Identity extends Mock implements IdentityRepository {}

class _Communities extends Mock implements CommunitiesRepository {}

class _Lists extends Mock implements ListsRepository {}

class _Graph extends Mock implements GraphRepository {}

const _photo = '1000000000000000001';
const _gone = '1000000000000000002';

void main() {
  setUpAll(loadScreenFonts);
  setUpAll(useDrawnPictures);

  pictureScreen('link_cards', (tester, look) async {
    tester.view.physicalSize = look.size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = look.textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    forgetInternalLinkPreviews();
    final posts = _Posts();
    when(() => posts.getPost(_photo)).thenAnswer(
      (_) async => pb.PostView(
        post: pb.Post(
          postId: _photo,
          text: 'Sunset from the new bridge',
          author: common.AuthorSnapshot(
            userId: 'u1',
            handle: 'asha',
            displayName: 'Asha',
          ),
          // Years old, so its age is always printed as the same date.
          createdAt: Timestamp.fromDateTime(DateTime(2020, 3, 14, 9)),
          media: [
            common.MediaRef(
              mediaId: 'm1',
              url: 'https://media.example.com/1.jpg',
              thumbUrl: 'https://media.example.com/1.jpg',
              width: 1600,
              height: 900,
              contentType: 'image/jpeg',
            ),
          ],
        ),
      ),
    );
    when(() => posts.getPost(_gone))
        .thenAnswer((_) async => throw const NotFoundException('gone'));
    final people = _Identity();
    when(() => people.getProfile(handle: 'alice')).thenAnswer(
      (_) async => identity.Profile(
        handle: 'alice',
        displayName: 'Alice Rao',
        subscriptionVerified: true,
        followersCount: Int64(1200),
      ),
    );
    final groups = _Communities();
    when(() => groups.getCommunity(_photo, publishIf: any(named: 'publishIf')))
        .thenAnswer(
          (_) async => communities.GetCommunityResponse(
            community: communities.Community(
              communityId: _photo,
              name: 'City Walkers',
              memberCount: Int64(128),
            ),
          ),
        );
    final userLists = _Lists();
    when(() => userLists.getList(_photo, publishIf: any(named: 'publishIf')))
        .thenAnswer(
          (_) async => lists.ListInfo(
            listId: _photo,
            name: 'Bridge news',
            memberCount: 7,
            owner: common.AuthorSnapshot(handle: 'asha'),
          ),
        );
    Widget card(String path, {bool compact = false}) => PostLinkPreview(
      uri: Uri.parse('https://dzeroth.com$path'),
      compact: compact,
      onTap: () {},
    );
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<PostsRepository>.value(value: posts),
          RepositoryProvider<IdentityRepository>.value(value: people),
          RepositoryProvider<CommunitiesRepository>.value(value: groups),
          RepositoryProvider<ListsRepository>.value(value: userLists),
          RepositoryProvider<GraphRepository>.value(value: _Graph()),
        ],
        child: ShareLinksScope(
          links: const ShareLinks(origin: 'https://dzeroth.com'),
          child: MaterialApp(
            theme: look.brightness == Brightness.dark
                ? appDarkTheme
                : appLightTheme,
            home: Scaffold(
              body: SafeArea(
                child: Align(
                  alignment: Alignment.topCenter,
                  child: SizedBox(
                    width: look.width > 600 ? 600 : look.width,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: Column(
                        spacing: AppSpacing.smd,
                        children: [
                          card('/post/$_photo'),
                          card('/post/$_photo', compact: true),
                          card('/profile/alice'),
                          card('/communities/$_photo'),
                          card('/lists/$_photo'),
                          card('/post/$_gone'),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    // The same picture twice, and the first to be drawn in the file.
    await loadDrawnPictures(tester, rounds: 10);
  }, looks: const [kPhoneLight, kPhoneDark, kPhoneLargeText]);
}
