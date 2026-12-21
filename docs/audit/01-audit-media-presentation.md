# Media presentation

Phase 1 · Module 11 · [ebd4f8e](https://github.com/mohamadkaifshaik/thezerothai/tree/ebd4f8eab80b392472ef529697f597e8b95a10c2) · Source review

## Path reviewed

Feed backgrounding releases active tiles and cancels rechecks at `app/lib/shared/widgets/post/media/feed_autoplay.dart:138-167`. Viewer docking transfers the player after detaching its listener at `app/lib/features/posts/presentation/media_viewer/post_video_viewer.dart:608-623`. Android PiP state is reconciled across mode changes and resume or stop at `app/android/app/src/main/kotlin/com/dzeroth/dzeroth/MainActivity.kt:122-149`.

## 11.1 · P1 · A late fullscreen entry can override orientation cleanup

`app/lib/features/posts/presentation/media_viewer/post_video_viewer.dart:579-588` marks the bars hidden and awaits immersive mode before requesting landscape. Closing meanwhile runs `app/lib/features/posts/presentation/media_viewer/post_video_viewer.dart:265-287` and resets orientations. The original continuation can still request landscape after disposal. Exit also awaits a platform change at `app/lib/features/posts/presentation/media_viewer/post_video_viewer.dart:592-605`.

**Recommended change** — Serialize orientation and bar changes behind a viewer ownership token. Invalidate it on exit, docking and disposal. After each await reconcile only the latest desired mode and handle rejected platform requests.

## 11.2 · P2 · A delayed seek can resume the wrong playback state

`app/lib/features/posts/presentation/media_viewer/post_video_viewer.dart:1442-1459` resumes after seeking if mounted. A newer pause or replacement of the player while seeking is not checked there. A paused clip can restart unexpectedly.

**Recommended change** — Capture the player and a playback intent counter. Resume only if both still match and the route owns playback.

## Platform and experience checks

On Android press Back during entry, then dock and reopen. On iOS swipe away before rotation completes. On Web test keyboard seek, mouse scrubbing and rejected fullscreen requests. Verify controls stay reachable and only one player is audible.

## Ownership and decomposition

Create `app/lib/features/posts/presentation/media_viewer/viewer_display_mode.dart` for platform sequencing. Move photo zoom at `app/lib/features/posts/presentation/media_viewer/post_photo_screen.dart:1411-1430` into `app/lib/features/posts/presentation/media_viewer/photo_zoom_controller.dart` and GIF ownership at `app/lib/shared/widgets/post/media/post_media.dart:1080-1111` into `app/lib/shared/widgets/post/media/gif_tile.dart`. Preserve autoplay registration.

## Regression coverage

`app/test/features/posts/presentation/media_viewer/post_video_viewer_test.dart:544-563` and `app/test/features/posts/presentation/media_viewer/post_video_viewer_test.dart:616-630` assert ordinary orientation changes. Hold the first platform reply, pop and resolve it last. Assert neutral orientation and visible bars. Complete two seeks backwards with a pause in between.

These are source-based assessments. Proposed fault injections and device checks have not been run. See the [verification index](01-audit-index.md) for scope and results.
