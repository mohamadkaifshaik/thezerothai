import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../features/posts/presentation/drafts/pending_posts_cubit.dart';

const kMemoryOnlyWarning =
    'This post is only in memory. Closing the app will lose it.';

/// What a row says when the photos of a waiting or failed post could not be
/// saved on this device.
const kPhotosNotSavedWarning = 'Photos are lost if you close the app.';
const kPhotosNotSavedWarningSpoken = 'Photos are lost if you close the app';

/// [kPhotosNotSavedWarning] for a post with a video.
const kVideoNotSavedWarning = 'The video is lost if you close the app.';
const kVideoNotSavedWarningSpoken = 'The video is lost if you close the app';

String _notSaved(PendingPost p) =>
    p.video ? kVideoNotSavedWarning : kPhotosNotSavedWarning;

String _notSavedSpoken(PendingPost p) =>
    p.video ? kVideoNotSavedWarningSpoken : kPhotosNotSavedWarningSpoken;

/// How many characters of the text a label or tooltip quotes.
const kLabelPreviewLength = 40;

/// The status row above Home for a post being sent in the background: a
/// small thumbnail (or an icon), what is happening ("Uploading 2 of 3
/// photos", "Posting...", "Posted", "Couldn't post"), a one-line preview of
/// the text and a progress bar. A failed post offers Retry, Edit and Dismiss
/// (and "Verify email" when the server asks for it).
///
/// Accessibility: the row is one container labelled with the post's preview,
/// so each action says which post it acts on. The status line is a live
/// region that announces only the state changes (sending, posted, failed),
/// never the upload counter.
class PendingPostStatusRow extends StatefulWidget {
  const PendingPostStatusRow({
    super.key,
    required this.post,
    this.onRetry,
    this.onRetrySaving,
    this.onEdit,
    this.onDismiss,
    this.onVerify,
    this.onUndo,
  });

  final PendingPost post;
  final VoidCallback? onRetry;
  final VoidCallback? onRetrySaving;
  final VoidCallback? onEdit;
  final VoidCallback? onDismiss;
  final VoidCallback? onVerify;

  /// Undo while the send waits out its undo window.
  final VoidCallback? onUndo;

  /// The words for the status line.
  static String statusText(PendingPost p, {int? seconds}) =>
      _withStorage(p, _status(p, seconds));

  static String _withStorage(PendingPost p, String text) {
    if (p.status == PendingPostStatus.posted) return text;
    final suffix = p.memoryOnly
        ? kMemoryOnlyWarning
        : p.storage == PendingPostStorage.full &&
              (p.status == PendingPostStatus.waiting ||
                  p.status == PendingPostStatus.failed)
        ? 'Saved on this device.'
        : null;
    if (suffix == null) return text;
    return text.endsWith('.') ? '$text $suffix' : '$text. $suffix';
  }

  static String _status(PendingPost p, int? seconds) {
    switch (p.status) {
      case PendingPostStatus.holding:
        return 'Sending in ${seconds ?? p.holdSeconds}s';
      case PendingPostStatus.waiting:
        final base = p.waitingForConnection
            ? 'Waiting for connection'
            : "Couldn't reach the server. Trying again soon";
        return p.photosNotSaved ? '$base. ${_notSaved(p)}' : base;
      case PendingPostStatus.posted:
        return p.notice == null ? 'Posted' : 'Posted. ${p.notice}';
      case PendingPostStatus.failed:
        final error = p.error ?? "Couldn't post";
        return p.photosNotSaved ? '$error ${_notSaved(p)}' : error;
      case PendingPostStatus.sending:
        if (p.uploading && p.photosTotal > 0) {
          if (p.video) return 'Uploading video...';
          final n = (p.photosDone + 1).clamp(1, p.photosTotal);
          return p.photosTotal == 1
              ? 'Uploading photo...'
              : 'Uploading $n of ${p.photosTotal} photos...';
        }
        return 'Posting...';
    }
  }

  /// What a screen reader announces when the status changes: the state only.
  static String announcement(PendingPost p) =>
      _withStorage(p, _announcement(p));

  static String _announcement(PendingPost p) {
    switch (p.status) {
      // Said once, when the row appears: the ticking numbers are not.
      case PendingPostStatus.holding:
        return 'Sending in ${p.holdSeconds} seconds, Undo available';
      // Said when the post starts waiting; it then sends by itself.
      case PendingPostStatus.waiting:
        return _waitingAnnouncement(p);
      case PendingPostStatus.posted:
        return p.notice == null ? 'Posted' : 'Posted. ${p.notice}';
      case PendingPostStatus.failed:
        final base = "Couldn't post. ${p.error ?? ''}".trim();
        return p.photosNotSaved ? '$base ${_notSavedSpoken(p)}' : base;
      case PendingPostStatus.sending:
        // A post that has waited keeps its waiting announcement while it is
        // tried again, so the live region says nothing new until it is
        // posted or has failed.
        return p.wasQueued ? _waitingAnnouncement(p) : 'Posting';
    }
  }

  static String _waitingAnnouncement(PendingPost p) {
    final base = p.waitingForConnection
        ? 'Waiting for connection. Your post will send when you are back '
              'online'
        : "Couldn't reach the server. Your post will be tried again";
    // Said again when the warning appears.
    return p.photosNotSaved ? '$base. ${_notSavedSpoken(p)}' : base;
  }

  static String _preview(PendingPost p) {
    final collapsed = p.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (collapsed.isNotEmpty) return collapsed;
    if (p.thumbnails.isEmpty && p.photosTotal == 0) return '';
    return p.video ? 'Video post' : 'Photo post';
  }

  @override
  State<PendingPostStatusRow> createState() => _PendingPostStatusRowState();
}

class _PendingPostStatusRowState extends State<PendingPostStatusRow> {
  Timer? _tick;
  late int _seconds = widget.post.holdSeconds;

  @override
  void initState() {
    super.initState();
    _syncTimer();
  }

  @override
  void didUpdateWidget(PendingPostStatusRow old) {
    super.didUpdateWidget(old);
    if (old.post.status != widget.post.status) {
      _seconds = widget.post.holdSeconds;
    }
    _syncTimer();
  }

  /// The countdown only runs while the undo window is open.
  void _syncTimer() {
    final holding = widget.post.status == PendingPostStatus.holding;
    if (holding && _tick == null) {
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (_seconds > 1) setState(() => _seconds--);
      });
    } else if (!holding) {
      _tick?.cancel();
      _tick = null;
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _copyText() async {
    String message;
    try {
      await Clipboard.setData(ClipboardData(text: widget.post.text));
      message = 'Post text copied.';
    } catch (_) {
      message = 'Couldn’t copy post text.';
    }
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final post = widget.post;
    final onRetry = widget.onRetry;
    final onRetrySaving = widget.onRetrySaving;
    final onEdit = widget.onEdit;
    final onDismiss = widget.onDismiss;
    final onVerify = widget.onVerify;
    final onUndo = widget.onUndo;
    final holding = post.status == PendingPostStatus.holding;
    // Reduced motion: no shrinking bar, only the numbers.
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final failed = post.status == PendingPostStatus.failed;
    final waiting = post.status == PendingPostStatus.waiting;
    final posted = post.status == PendingPostStatus.posted;
    final status = PendingPostStatusRow.statusText(post, seconds: _seconds);
    final thumb = post.thumbnails.isEmpty ? null : post.thumbnails.first;
    final icon = failed
        ? Icons.error_outline
        : posted
        ? Icons.check_circle_outline
        : Icons.schedule_send_outlined;
    final tone = failed ? scheme.error : scheme.onSurfaceVariant;
    final preview = PendingPostStatusRow._preview(post);
    // Labels and tooltips name the post by its first words only.
    final short = preview.runes.length > kLabelPreviewLength
        ? '${String.fromCharCodes(preview.runes.take(kLabelPreviewLength))}…'
        : preview;
    final about = preview.isEmpty ? 'your post' : '"$short"';
    final minTap = Size(AppSpacing.minTapTarget, AppSpacing.minTapTarget);
    Widget action(String label, String semantics, VoidCallback onTap) =>
        Semantics(
          button: true,
          label: semantics,
          excludeSemantics: true,
          onTap: onTap,
          child: TextButton(
            style: TextButton.styleFrom(minimumSize: minTap),
            onPressed: onTap,
            child: Text(label),
          ),
        );
    return Semantics(
      container: true,
      label: 'Post: $about',
      child: Container(
        margin: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        padding: const EdgeInsets.all(AppSpacing.smd),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(
            color: failed ? scheme.error : scheme.outlineVariant,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  child: SizedBox.square(
                    dimension: AppSpacing.xl,
                    child: thumb == null
                        ? ColoredBox(
                            color: scheme.surfaceContainer,
                            child: Icon(icon, color: tone),
                          )
                        : ExcludeSemantics(
                            child: Image.memory(
                              thumb,
                              cacheWidth:
                                  (AppSpacing.xl *
                                          MediaQuery.devicePixelRatioOf(
                                            context,
                                          ))
                                      .round(),
                              fit: BoxFit.cover,
                              gaplessPlayback: true,
                              errorBuilder: (_, _, _) =>
                                  Icon(icon, color: tone),
                            ),
                          ),
                  ),
                ),
                const SizedBox(width: AppSpacing.smd),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Announced on change; the visible text (with the photo
                      // counter) is not read out a second time.
                      Semantics(
                        liveRegion: true,
                        container: true,
                        label: PendingPostStatusRow.announcement(post),
                        excludeSemantics: true,
                        child: Text(
                          status,
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: failed ? scheme.error : scheme.onSurface,
                          ),
                        ),
                      ),
                      if (preview.isNotEmpty)
                        ExcludeSemantics(
                          child: Text(
                            preview,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (posted)
                  ExcludeSemantics(
                    child: Icon(Icons.check_circle, color: scheme.primary),
                  )
                else if (holding && onUndo != null)
                  action('Undo', 'Undo sending $about', onUndo)
                else if ((failed || waiting) && onDismiss != null)
                  IconButton(
                    tooltip: 'Dismiss $about',
                    constraints: BoxConstraints(
                      minWidth: minTap.width,
                      minHeight: minTap.height,
                    ),
                    onPressed: onDismiss,
                    icon: const Icon(Icons.close),
                  ),
              ],
            ),
            if (holding && !reduceMotion) ...[
              const SizedBox(height: AppSpacing.sm),
              ExcludeSemantics(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  child: LinearProgressIndicator(
                    value: post.holdSeconds == 0
                        ? 0
                        : _seconds / post.holdSeconds,
                  ),
                ),
              ),
            ],
            if (post.status == PendingPostStatus.sending) ...[
              const SizedBox(height: AppSpacing.sm),
              ExcludeSemantics(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  child: LinearProgressIndicator(value: post.progress),
                ),
              ),
            ],
            if (failed || waiting)
              Wrap(
                alignment: WrapAlignment.end,
                children: [
                  if (post.memoryOnly && post.text.isNotEmpty)
                    action('Copy text', 'Copy text of $about', _copyText),
                  if (post.storage == PendingPostStorage.saveFailed &&
                      onRetrySaving != null)
                    action(
                      'Retry saving',
                      'Retry saving $about on this device',
                      onRetrySaving,
                    ),
                  if (failed && post.needsVerify && onVerify != null)
                    action('Verify email', 'Verify email for $about', onVerify),
                  if (onEdit != null)
                    action(
                      post.keepsPhotos ||
                              (post.thumbnails.isEmpty && post.photosTotal == 0)
                          ? 'Edit'
                          : 'Edit text only',
                      post.keepsPhotos ||
                              (post.thumbnails.isEmpty && post.photosTotal == 0)
                          ? 'Edit $about'
                          : post.video
                          ? 'Edit text of $about, the video will be removed'
                          : 'Edit text of $about, photos will be removed',
                      onEdit,
                    ),
                  if (failed && post.canRetry && onRetry != null)
                    action('Retry', 'Retry sending $about', onRetry),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
