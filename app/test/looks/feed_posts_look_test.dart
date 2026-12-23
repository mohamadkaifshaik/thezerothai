import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/gen/dzeroth/beacons/v1/beacons.pbenum.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/post/card/post_action_bar.dart';
import 'package:dzeroth/shared/widgets/post/card/post_card.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as ts;

import '../support/helpers/screen_golden.dart';
import '../support/helpers/screen_looks.dart';
import '../support/rigs/context_pane_rig.dart';

// Posts in a list: with a plan, with one photo, with several, reposted. The
// same arrangement at every width.

class _MockGraph extends Mock implements GraphRepository {}

common.AuthorSnapshot _author(String handle, String name) =>
    common.AuthorSnapshot(
      userId: 'u-$handle',
      handle: handle,
      displayName: name,
    );

// Years old, so its age is always printed as the same date.
final _posted = ts.Timestamp.fromDateTime(DateTime(2020, 3, 14, 9));

common.MediaRef _photo(int n) =>
    common.MediaRef(mediaId: 'm$n', width: 1600, height: 900);

final _posts = [
  pb.Post(
    postId: 'p1',
    text: 'Anyone up for a sunrise walk this Sunday? Easy pace, coffee after.',
    author: _author('ananya', 'Ananya Rao'),
    createdAt: _posted,
    replyCount: Int64(8),
    repostCount: Int64(3),
    likeCount: Int64(42),
    beacon: pb.BeaconPreview(
      beaconId: 'b1',
      title: 'Sunrise walk',
      activity: BeaconActivity.BEACON_ACTIVITY_WALK,
      startAt: ts.Timestamp.fromDateTime(DateTime(2020, 3, 15, 6, 15)),
    ),
  ),
  pb.Post(
    postId: 'p2',
    kind: pb.PostKind.POST_KIND_REPOST,
    author: _author('devshah', 'Dev Shah'),
    createdAt: _posted,
    embedded: pb.EmbeddedPost(
      postId: 'p2-original',
      text: 'Pens that survive the monsoon.',
      author: _author('meeraj', 'Meera Joshi'),
      createdAt: _posted,
    ),
  ),
  pb.Post(
    postId: 'p3',
    text: 'New route for the Thursday group.',
    author: _author('vik', 'Vikram Shetty'),
    createdAt: _posted,
    likeCount: Int64(1500),
    media: [_photo(1)],
  ),
  pb.Post(
    postId: 'p4',
    text: 'Three stops, one flat tyre.',
    author: _author('rahuln', 'Rahul Nair'),
    createdAt: _posted,
    media: [for (var i = 2; i < 6; i++) _photo(i)],
  ),
];

void main() {
  setUpAll(loadScreenFonts);

  pictureScreen('feed_posts', (tester, look) async {
    void nothing() {}
    await ContextPaneRig().pump(
      tester,
      width: look.width,
      height: look.width < 600 ? 1250 : 1350,
      brightness: look.brightness,
      flags: const {
        'posts',
        'search',
        'beacons',
        'post_beacon_embed',
        'beacon_quick_join',
        'engagement',
        'bookmarks',
      },
      page: (_) => Scaffold(
        body: ListView(
          children: [
            for (final post in _posts) ...[
              PostCard(
                view: pb.PostView(post: post),
                actions: PostActions(
                  onReply: nothing,
                  onRepost: nothing,
                  onLike: nothing,
                  onBookmark: nothing,
                  onShare: nothing,
                ),
              ),
              const Divider(height: 1),
            ],
          ],
        ),
      ),
      wrap: (app) => RepositoryProvider<GraphRepository>.value(
        value: _MockGraph(),
        child: app,
      ),
    );
    await tester.pumpAndSettle();
  });
}
