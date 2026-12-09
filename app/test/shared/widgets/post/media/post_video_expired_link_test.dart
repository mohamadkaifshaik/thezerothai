import 'dart:async';

import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/posts/data/posts_repository.dart';
import 'package:dzeroth/features/settings/presentation/bloc/data_usage_cubit.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/post/media/feed_autoplay.dart';
import 'package:dzeroth/shared/widgets/post/media/post_media.dart';
import 'package:dzeroth/shared/widgets/post/media/post_video.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:video_player/video_player.dart';

import '../../../../support/fakes/fake_network_type_service.dart';
import '../../../../support/fakes/fake_video_controller.dart';

/// A cached feed row keeps the signed link it was fetched with. A clip whose
/// link has run out fetches its post again for a new one instead of staying a
/// still picture.

class _MockPosts extends Mock implements PostsRepository {}

class _Store implements DataUsageStore {
  @override
  Future<String?> read(String key) async => null;

  @override
  Future<void> write(String key, String value) async {}
}

const _object = 'https://storage.googleapis.com/demo-media/m/clip.mp4';

String _stamp(DateTime t) {
  final u = t.toUtc();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${u.year}${two(u.month)}${two(u.day)}T'
      '${two(u.hour)}${two(u.minute)}${two(u.second)}Z';
}

/// A signed link issued at [issued], good for 30 minutes.
String _signed(String signature, DateTime issued) =>
    '$_object?X-Goog-Date=${_stamp(issued)}&X-Goog-Expires=1800'
    '&X-Goog-Signature=$signature';

final _expired = _signed(
  'old',
  DateTime.now().subtract(const Duration(days: 30)),
);
String _live(String signature) => _signed(signature, DateTime.now());

common.MediaRef _video(String url) => common.MediaRef(
  url: url,
  width: 1280,
  height: 720,
  contentType: 'video/mp4',
);

pb.PostView _post(String url) => pb.PostView(
  post: pb.Post(postId: 'p', media: [_video(url)]),
);

void main() {
  late _MockPosts posts;
  late List<FakeVideoController> players;

  /// Links the device cannot load.
  late Set<String> broken;

  setUp(() {
    posts = _MockPosts();
    players = [];
    broken = {};
  });

  VideoPlayerController create(Uri url) {
    final player = FakeVideoController(url, fails: broken.contains('$url'));
    players.add(player);
    return player;
  }

  List<String> asked() => [for (final p in players) p.dataSource];

  /// Bumped to rebuild the feed, as its minute tick does.
  late ValueNotifier<int> tick;

  Future<void> pumpClip(
    WidgetTester tester,
    String url, {
    String thumbUrl = '',
  }) async {
    tick = ValueNotifier(0);
    addTearDown(tick.dispose);
    tester.view
      ..physicalSize = const Size(400, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final network = FakeNetworkTypeService();
    final usage = DataUsageCubit(_Store(), network);
    addTearDown(() async {
      await usage.close();
      network.dispose();
    });
    await usage.load();
    await tester.pumpWidget(
      RepositoryProvider<PostsRepository>.value(
        value: posts,
        child: BlocProvider<DataUsageCubit>.value(
          value: usage,
          child: MaterialApp(
            builder: (context, app) =>
                FeedAutoplayScope(createController: create, child: app!),
            home: Scaffold(
              body: ValueListenableBuilder<int>(
                valueListenable: tick,
                builder: (context, _, _) => ListView(
                  children: [
                    PostMedia(
                      postId: 'p',
                      media: [_video(url)..thumbUrl = thumbUrl],
                    ),
                    const SizedBox(height: 2000),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a link that still works is played as it is', (tester) async {
    final url = _live('a');

    await pumpClip(tester, url);

    expect(asked(), [url]);
    expect(players.single.value.isPlaying, isTrue);
    verifyNever(() => posts.getPost(any()));
  });

  testWidgets('an expired link is replaced before a player is made', (
    tester,
  ) async {
    final fresh = _live('new');
    when(() => posts.getPost('p')).thenAnswer((_) async => _post(fresh));

    await pumpClip(tester, _expired);

    expect(asked(), [fresh]);
    expect(players.single.value.isPlaying, isTrue);
    verify(() => posts.getPost('p')).called(1);
  });

  testWidgets('a link about to run out is replaced too', (tester) async {
    final closing = _signed(
      'closing',
      DateTime.now().subtract(const Duration(minutes: 29, seconds: 30)),
    );
    final fresh = _live('new');
    when(() => posts.getPost('p')).thenAnswer((_) async => _post(fresh));

    await pumpClip(tester, closing);

    expect(asked(), [fresh]);
  });

  testWidgets('a link that fails to load is fetched again, once', (
    tester,
  ) async {
    final first = _live('refused');
    final fresh = _live('new');
    broken.add(first);
    when(() => posts.getPost('p')).thenAnswer((_) async => _post(fresh));

    await pumpClip(tester, first);

    expect(asked(), [first, fresh]);
    expect(players.last.value.isPlaying, isTrue);
    verify(() => posts.getPost('p')).called(1);
  });

  testWidgets('when the new link fails too, the poster stays and nothing '
      'keeps asking', (tester) async {
    final first = _live('refused');
    final second = _live('refused-too');
    broken.addAll([first, second]);
    when(() => posts.getPost('p')).thenAnswer((_) async => _post(second));

    await pumpClip(tester, first);
    await tester.pump(const Duration(seconds: 5));

    expect(asked(), [first, second]);
    expect(find.byType(VideoPlayer), findsNothing);
    expect(tester.takeException(), isNull);
    verify(() => posts.getPost('p')).called(1);
  });

  testWidgets('a post that cannot be fetched leaves the clip as a still', (
    tester,
  ) async {
    broken.add(_expired);
    when(() => posts.getPost('p')).thenThrow(const NetworkException('offline'));

    await pumpClip(tester, _expired);
    await tester.pump(const Duration(seconds: 5));

    expect(asked(), [_expired]);
    expect(find.byType(VideoPlayer), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a link that runs out during playback resumes on a new one', (
    tester,
  ) async {
    final first = _live('first');
    final fresh = _live('new');
    when(() => posts.getPost('p')).thenAnswer((_) async => _post(fresh));
    await pumpClip(tester, first);
    final playing = players.single;

    playing.value = playing.value.copyWith(
      position: const Duration(seconds: 5),
      errorDescription: 'Response code: 400',
    );
    await tester.pumpAndSettle();

    expect(asked(), [first, fresh]);
    expect(playing.disposed, isTrue);
    expect(players.last.value.isPlaying, isTrue);
    expect(players.last.value.position, const Duration(seconds: 5));
  });

  testWidgets('a clip is not restarted when its link runs out while it plays', (
    tester,
  ) async {
    // Good when the card is built, past its time a moment later.
    final short = _signed(
      'short',
      DateTime.now().subtract(const Duration(minutes: 29, seconds: 58)),
    );
    final fresh = _live('new');
    when(() => posts.getPost('p')).thenAnswer((_) async => _post(fresh));
    await pumpClip(tester, short);
    final playing = players.single;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(seconds: 3)),
    );

    tick.value++;
    await tester.pumpAndSettle();

    expect(players, [playing]);
    expect(playing.disposed, isFalse);
    expect(playing.value.isPlaying, isTrue);
  });

  testWidgets('offline, scrolling back to a clip does not ask for its post '
      'again at once', (tester) async {
    broken.add(_expired);
    when(() => posts.getPost('p')).thenThrow(const NetworkException('offline'));
    await pumpClip(tester, _expired);

    for (var i = 0; i < 3; i++) {
      await tester.drag(find.byType(ListView), const Offset(0, -1200));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, 1200));
      await tester.pumpAndSettle();
    }

    verify(() => posts.getPost('p')).called(1);
  });

  testWidgets('a device clock far ahead does not ask for the post on every '
      'look', (tester) async {
    // Every link the server signs already looks past its time.
    final signedByServer = _signed(
      'server',
      DateTime.now().subtract(const Duration(days: 10)),
    );
    when(() => posts.getPost('p'))
        .thenAnswer((_) async => _post(signedByServer));
    await pumpClip(tester, _expired);

    for (var i = 0; i < 3; i++) {
      await tester.drag(find.byType(ListView), const Offset(0, -1200));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, 1200));
      await tester.pumpAndSettle();
    }

    expect(players.last.dataSource, signedByServer);
    expect(players.last.value.isPlaying, isTrue);
    verify(() => posts.getPost('p')).called(1);
  });

  testWidgets('a tapped clip shows it is loading while its link is fetched', (
    tester,
  ) async {
    final answer = Completer<String?>();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PostVideo(
            url: _expired,
            freshLink: (_) => answer.future,
            createController: (url) =>
                players.isEmpty ? (create(Uri.parse(url))) : players.single,
            startOnOpen: true,
            poster: const SizedBox.expand(),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    answer.complete(_live('new'));
    await tester.pumpAndSettle();
    expect(players.single.value.isPlaying, isTrue);
  });

  testWidgets('a clip that leaves while its link is fetched makes no player', (
    tester,
  ) async {
    final answer = Completer<pb.PostView>();
    when(() => posts.getPost('p')).thenAnswer((_) => answer.future);
    await pumpClip(tester, _expired);
    expect(players, isEmpty);

    await tester.drag(find.byType(ListView), const Offset(0, -1200));
    await tester.pumpAndSettle();
    answer.complete(_post(_live('late')));
    await tester.pumpAndSettle();

    expect(players, isEmpty);
  });
}
