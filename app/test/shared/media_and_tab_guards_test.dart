import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Source guards for two bugs that came back one screen at a time.
void main() {
  final sources = {
    for (final file in Directory('lib').listSync(recursive: true))
      if (file is File && file.path.endsWith('.dart'))
        file.path.replaceAll(r'\', '/'): file.readAsStringSync(),
  };

  test('tabs under a floating header keep their scroll', () {
    final bare = [
      for (final MapEntry(key: path, value: source) in sources.entries)
        if (source.contains('floatHeaderSlivers: true') &&
            source.contains('TabBarView(') &&
            !source.contains('NestedTabPage('))
          path,
    ];

    expect(
      bare,
      isEmpty,
      reason:
          'wrap each TabBarView page in NestedTabPage, or switching tab '
          'with the header showing jumps the list to the top',
    );
  });

  test('network video players are made only where an expired link is '
      'handled', () {
    // Each of these either renews the link (ClipLink) or hands a player that
    // failed to one that does.
    const handled = {
      'lib/shared/widgets/post/media/post_video.dart',
      'lib/shared/widgets/post/media/video_dock.dart',
      'lib/shared/widgets/post/media/feed_autoplay.dart',
      'lib/features/posts/presentation/media_viewer/post_video_viewer.dart',
      'lib/features/search/presentation/explore_feed_viewer_screen.dart',
      // The composer's own picked file, never a signed link.
      'lib/features/media/data/video/video_source.dart',
    };
    final network = RegExp(r'VideoPlayerController\.network(Url)?\(');
    final others = [
      for (final MapEntry(key: path, value: source) in sources.entries)
        if (network.hasMatch(source) && !handled.contains(path)) path,
    ];

    expect(
      others,
      isEmpty,
      reason:
          'a signed media link runs out while its post is cached: load it '
          'through ClipLink (shared/media/media_link.dart)',
    );
  });
}
