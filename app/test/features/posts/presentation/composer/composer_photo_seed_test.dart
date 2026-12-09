import 'dart:async';

import 'package:dzeroth/features/engagement/domain/engagement_feature_flag.dart';
import 'package:dzeroth/features/media/domain/media_feature_flag.dart';
import 'package:dzeroth/features/media/presentation/widgets/attachment_grid.dart';
import 'package:dzeroth/features/posts/data/posts_repository.dart';
import 'package:dzeroth/features/posts/domain/compose_photo_seed.dart';
import 'package:dzeroth/features/posts/domain/posts_feature_flag.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/rigs/composer_rig.dart';
import '../../../../support/fixtures/media_fixtures.dart';

class _MockPostsRepository extends Mock implements PostsRepository {}

/// The photo viewer's "Post Photo": `/compose` with a [ComposePhotoSeed]
/// opens a new post with that photo attached, through the real route.
void main() {
  setUpAll(registerMediaFallbacks);

  setUp(stubPhotoGallery);

  _MockPostsRepository posts() {
    final repo = _MockPostsRepository();
    when(() => repo.subFeatureEnabled(any())).thenReturn(true);
    return repo;
  }

  testWidgets('a photo seed opens a new post with the photo attached', (
    tester,
  ) async {
    final rig = await pumpW6Composer(
      tester,
      posts: posts(),
      features: const {kFeaturePosts, kFeatureMedia},
      realComposeRoute: true,
    );

    unawaited(
      rig.router.push('/compose', extra: ComposePhotoSeed(imageBytes('p'))),
    );
    await tester.pumpAndSettle();

    expect(find.byType(AttachmentTile), findsOneWidget);
    // Added, not picked: the photo editor does not open by itself.
    expect(find.text('Edit image'), findsNothing);
  });

  testWidgets('without the media flag the seed is ignored', (tester) async {
    final rig = await pumpW6Composer(
      tester,
      posts: posts(),
      features: const {kFeaturePosts},
      realComposeRoute: true,
    );

    unawaited(
      rig.router.push('/compose', extra: ComposePhotoSeed(imageBytes('p'))),
    );
    await tester.pumpAndSettle();

    expect(find.byType(AttachmentTile), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a quote never takes a photo seed', (tester) async {
    final rig = await pumpW6Composer(
      tester,
      posts: posts(),
      features: const {
        kFeaturePosts,
        kFeatureMedia,
        kFeatureEngagement,
        kPostsSubFeatureQuotes,
      },
      realComposeRoute: true,
    );

    unawaited(
      rig.router.push(
        '/compose?quote=1234567890123456789',
        extra: ComposePhotoSeed(imageBytes('p')),
      ),
    );
    await tester.pumpAndSettle();

    // The quote composer is open (not the "not available" screen) ...
    expect(find.text('Quoting a post'), findsOneWidget);
    expect(find.text('Quotes are not available.'), findsNothing);
    // ... and it has no photo.
    expect(find.byType(AttachmentTile), findsNothing);
  });
}
