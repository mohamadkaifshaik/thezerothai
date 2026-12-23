import 'package:flutter/semantics.dart' show CustomSemanticsAction;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../shared/widgets/post/media/gif_badge.dart';
import '../../../../shared/widgets/post/media/post_video.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/overlays/app_dialog.dart';
import '../../data/image/photo_gallery.dart';
import '../../data/upload/media_repository.dart';
import '../../data/video/video_source.dart';
import '../../domain/unusual_aspect.dart';
import '../../domain/video_edit.dart';
import '../bloc/attachments_cubit.dart';
import '../media_error_messages.dart';
import 'alt_text_editor.dart';
import 'photo_editor.dart';
import 'unusual_photo_notice.dart';
import 'video_editor.dart';

/// The composer's picked images: a single row of removable preview tiles
/// (at most [kMaxPostImages]) with per-image state (processing, upload
/// progress, failed, rejected) and an "Add description" (alt text) action.
///
/// Display + intents only: every action dispatches to the
/// [AttachmentsCubit] above it. Hidden when nothing is attached.
class AttachmentGrid extends StatelessWidget {
  const AttachmentGrid({
    super.key,
    this.enabled = true,
    this.mobilePost = false,
    this.replyPhone = false,
  });

  /// False while the post is being sent (no remove / describe).
  final bool enabled;
  final bool mobilePost;

  /// The phone reply page (screen 42): a lone photo fills the width, 180 dp
  /// high, with the dark remove and "+ ALT" chips.
  final bool replyPhone;

  /// Tile edge: 2 x 48dp targets plus a gutter, so the remove and alt text
  /// buttons keep full-size targets inside the tile.
  static const double tileSize = AppSpacing.xxl * 2 + AppSpacing.md;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AttachmentsCubit, AttachmentsState>(
      buildWhen: (a, b) => !identical(a.items, b.items),
      builder: (context, state) {
        if (state.isEmpty) return const SizedBox.shrink();
        Widget rowOf(double? tileWidth) => SizedBox(
          height: replyPhone
              ? AppReplyPage.photoHeight
              : mobilePost
              ? 150
              : tileSize,
          // Long-press and drag a tile to reorder; Move left / Move right are
          // also semantics actions on every tile. The order is the post's
          // media order.
          child: ReorderableListView.builder(
            scrollDirection: Axis.horizontal,
            buildDefaultDragHandles: false,
            padding: mobilePost || replyPhone
                ? EdgeInsets.zero
                : const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            itemCount: state.items.length,
            // The indexes are already adjusted for the removed tile.
            onReorderItem: (oldIndex, newIndex) =>
                context.read<AttachmentsCubit>().reorder(oldIndex, newIndex),
            // The dragged tile lives in the Overlay, outside this provider.
            proxyDecorator: (child, _, _) => BlocProvider.value(
              value: context.read<AttachmentsCubit>(),
              child: Material(type: MaterialType.transparency, child: child),
            ),
            itemBuilder: (context, index) {
              final item = state.items[index];
              return ReorderableDelayedDragStartListener(
                key: ValueKey(item.id),
                index: index,
                enabled:
                    enabled &&
                    state.items.length > 1 &&
                    item.status != AttachmentStatus.uploading,
                child: Padding(
                  padding: EdgeInsetsDirectional.only(
                    end: replyPhone && index == state.items.length - 1
                        ? 0
                        : AppSpacing.sm,
                  ),
                  child: AttachmentTile(
                    attachment: item,
                    position: index + 1,
                    total: state.items.length,
                    enabled: enabled,
                    mobilePost: mobilePost,
                    replyPhone: replyPhone,
                    width: tileWidth,
                  ),
                ),
              );
            },
          ),
        );
        Widget column(double? tileWidth) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            rowOf(tileWidth),
            UnusualPhotoNotice(items: state.items, enabled: enabled),
          ],
        );
        if (!replyPhone) return column(null);
        // A lone photo fills the column; several scroll, each a little
        // narrower than it so the next one shows.
        return LayoutBuilder(
          builder: (context, constraints) => column(
            state.items.length == 1
                ? constraints.maxWidth
                : constraints.maxWidth * 0.6,
          ),
        );
      },
    );
  }
}

/// One preview tile; see [AttachmentGrid].
class AttachmentTile extends StatefulWidget {
  const AttachmentTile({
    super.key,
    required this.attachment,
    required this.position,
    required this.total,
    required this.enabled,
    this.mobilePost = false,
    this.replyPhone = false,
    this.width,
  });

  final Attachment attachment;
  final int position;
  final int total;
  final bool enabled;
  final bool mobilePost;

  /// The phone reply page's look (see [AttachmentGrid.replyPhone]).
  final bool replyPhone;

  /// The tile's width when the grid sets it (the reply page).
  final double? width;

  @override
  State<AttachmentTile> createState() => _AttachmentTileState();
}

class _AttachmentTileState extends State<AttachmentTile> {
  /// On the "+ ALT" / "ALT" button, so focus returns to it when the editor
  /// closes (a touch tap does not focus a button, and the route would
  /// otherwise restore nothing).
  final FocusNode _altFocus = FocusNode(debugLabel: 'attachment alt text');

  Attachment get attachment => widget.attachment;
  // Only a lone thin photo is flagged: in a row the feed shows strips whole.
  UnusualShape? get _shape => total == 1 ? attachment.unusualShape : null;
  int get position => widget.position;
  int get total => widget.total;
  bool get enabled => widget.enabled;

  @override
  void initState() {
    super.initState();
    // The grid can mount this tile after the signal went out (the photo was
    // ready before the grid's first frame), so the listener never sees it.
    _scheduleAutoEdit();
  }

  /// One photo picked into an empty composer opens the editor by itself (as
  /// on X). Checked after the frame: the signal comes right after the photo
  /// turned ready, before the grid rebuilt this tile with the ready photo.
  void _scheduleAutoEdit() {
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => _autoEdit())
      ..ensureVisualUpdate();
  }

  void _autoEdit() {
    if (!mounted) return;
    final cubit = context.read<AttachmentsCubit>();
    if (cubit.state.autoEditId != attachment.id) return;
    // Consumed before anything awaits: whichever check runs first opens the
    // editor, and a tile mounted later (a rotation) does not open it again.
    cubit.autoEditShown();
    if (_editable) _edit(context);
  }

  @override
  void dispose() {
    _altFocus.dispose();
    super.dispose();
  }

  String get _label {
    final base = attachment.kind == AttachmentKind.video
        ? 'Video'
        : attachment.isGif
        ? 'GIF'
        : 'Photo $position of $total';
    if (attachment.status == AttachmentStatus.rejected &&
        attachment.rejectionReason.isNotEmpty) {
      final reason = attachment.rejectionReason.replaceAll(RegExp(r'\.$'), '');
      return '$base, was not accepted. $reason. Remove it.';
    }
    return switch (attachment.status) {
      AttachmentStatus.processing => '$base, preparing',
      AttachmentStatus.uploading => '$base, uploading',
      AttachmentStatus.uploaded => '$base, uploaded',
      AttachmentStatus.failed =>
        "$base, upload failed. It retries when you "
            'tap Post.',
      AttachmentStatus.unchecked =>
        "$base, couldn't be checked. Use Retry on this tile.",
      AttachmentStatus.rejected => '$base, was not accepted. Remove it.',
      AttachmentStatus.unsupported => "$base, can't be used. Remove it.",
      AttachmentStatus.ready => base,
    };
  }

  Future<void> _describe(BuildContext context) async {
    final cubit = context.read<AttachmentsCubit>();
    final id = attachment.id;
    final text = await showAltTextEditor(
      context,
      initial: attachment.altText,
      preview: attachment.previewBytes,
    );
    if (text != null && !cubit.isClosed) cubit.setAltText(id, text);
    if (mounted) _altFocus.requestFocus();
  }

  /// Whether the photo can be opened in the editor now.
  bool get _editable =>
      enabled &&
      attachment.kind != AttachmentKind.video &&
      attachment.image != null &&
      (attachment.status == AttachmentStatus.ready ||
          attachment.status == AttachmentStatus.uploaded ||
          attachment.status == AttachmentStatus.failed);

  /// Set while the editor is being opened or is open, so a second tap (or a
  /// tap during the auto-open) before it shows does not open another.
  bool _opening = false;

  Future<void> _edit(BuildContext context) async {
    if (_opening) return;
    _opening = true;
    try {
      final cubit = context.read<AttachmentsCubit>();
      final id = attachment.id;
      final source = cubit.previewOf(id);
      // Save to gallery only where it works (Android). Asked here, so an
      // editor opened right after the pick never misses it.
      final canSave =
          source != null &&
          await canSavePhotoToGallery().catchError((Object _) => false);
      if (!context.mounted) return;
      final result = await showPhotoEditor(
        context,
        source: source,
        preview: attachment.previewBytes,
        initialEdit: cubit.editOf(id),
        initialAlt: attachment.altText,
        isGif: attachment.isGif,
        warning: _shape == null ? null : thinPhotoLine(_shape!),
        onSaveToGallery: canSave
            ? (edit) async =>
                  savePhotoToGallery(await cubit.renderPhotoEdit(id, edit))
            : null,
      );
      if (result != null && !cubit.isClosed) {
        cubit.applyEdit(id, result.edit, result.altText);
      }
      if (mounted) _altFocus.requestFocus();
    } finally {
      _opening = false;
    }
  }

  /// Reopens the editor with every edit restored: on the picked file when
  /// there is one (each Next re-encodes it), else on the posted clip.
  Future<void> _editVideo(BuildContext context) async {
    final cubit = context.read<AttachmentsCubit>();
    final repository = context.read<MediaRepository?>();
    final id = attachment.id;
    final original = await cubit.videoOriginalOf(id);
    if (!context.mounted) return;
    final initial = cubit.videoEditOf(id);
    Future<VideoProject?> open(String path) => showVideoEditor(
      context,
      path,
      initial,
      savedLabels: attachment.image?.videoLabels ?? 0,
      transcribe: repository?.transcribeVideoAudio,
      onSaveCopy: (project) async {
        final clip = await cubit.renderVideoEdit(id, project);
        await withVideoPreview(clip.fullBytes, saveVideoToGallery);
      },
    );
    VideoProject? edit;
    if (original != null) {
      edit = await open(original.path);
    } else {
      final source = cubit.videoSourceOf(attachment);
      if (source == null) return;
      await withVideoPreview(source.fullBytes, (path) async {
        if (context.mounted) edit = await open(path);
      });
    }
    if (edit case final edit? when !cubit.isClosed) {
      await cubit.applyVideoEdit(id, edit);
    }
  }

  Map<CustomSemanticsAction, VoidCallback> _moveActions(BuildContext context) {
    if (!enabled || total < 2 || _uploading) return const {};
    final rtl = Directionality.of(context) == TextDirection.rtl;
    // "Left" and "right" are what the user sees; the list runs with the text.
    final towardStart = rtl ? 'Move right' : 'Move left';
    final towardEnd = rtl ? 'Move left' : 'Move right';
    return {
      if (position > 1)
        CustomSemanticsAction(label: towardStart): () =>
            context.read<AttachmentsCubit>().move(attachment.id, -1),
      if (position < total)
        CustomSemanticsAction(label: towardEnd): () =>
            context.read<AttachmentsCubit>().move(attachment.id, 1),
    };
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<AttachmentsCubit, AttachmentsState>(
      listenWhen: (p, c) =>
          c.autoEditId == attachment.id && p.autoEditId != c.autoEditId,
      listener: (_, _) => _scheduleAutoEdit(),
      child: _tile(context),
    );
  }

  Widget _tile(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final preview = attachment.previewBytes;
    final videoImage = attachment.kind == AttachmentKind.video
        ? attachment.image
        : null;
    final problem =
        attachment.status == AttachmentStatus.failed ||
        attachment.status == AttachmentStatus.unchecked ||
        attachment.status == AttachmentStatus.rejected ||
        attachment.status == AttachmentStatus.unsupported;
    final busy =
        attachment.status == AttachmentStatus.processing ||
        attachment.status == AttachmentStatus.uploading;
    final replyPhone = widget.replyPhone;
    final mobilePhoto =
        (widget.mobilePost || replyPhone) &&
        attachment.kind != AttachmentKind.video;
    final tileWidth =
        widget.width ?? (widget.mobilePost ? 120.0 : AttachmentGrid.tileSize);
    final tileHeight = replyPhone
        ? AppReplyPage.photoHeight
        : widget.mobilePost
        ? 150.0
        : AttachmentGrid.tileSize;
    final radius = BorderRadius.circular(
      replyPhone
          ? AppReplyPage.photoRadius
          : widget.mobilePost
          ? 12
          : AppRadius.md,
    );

    return Semantics(
      container: true,
      label: _label,
      onTap: _editable ? () => _edit(context) : null,
      onTapHint: attachment.isGif ? 'Edit description' : 'Edit photo',
      customSemanticsActions: _moveActions(context),
      child: SizedBox(
        width: tileWidth,
        height: tileHeight,
        child: ClipRRect(
          borderRadius: radius,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: colors.surfaceContainerHigh,
              border: !mobilePhoto || problem
                  ? Border.all(
                      color: problem ? colors.error : colors.outlineVariant,
                    )
                  : null,
              borderRadius: radius,
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (preview != null)
                  ExcludeSemantics(
                    child: Image.memory(
                      preview,
                      // An unusually shaped photo shows whole, so the user
                      // sees it is squeezed (the tile colour is the matte).
                      fit: _shape == null ? BoxFit.cover : BoxFit.contain,
                      cacheWidth:
                          (tileWidth * MediaQuery.devicePixelRatioOf(context))
                              .ceil(),
                      gaplessPlayback: true,
                      errorBuilder: (_, _, _) => Icon(
                        Icons.broken_image_outlined,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                if (_editable)
                  // Tap the picture to crop, rotate and describe it. Behind
                  // the buttons, so they keep their own targets.
                  Positioned.fill(
                    child: ExcludeSemantics(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _edit(context),
                      ),
                    ),
                  ),
                if (busy || problem)
                  ColoredBox(
                    color: colors.surface.withValues(alpha: 0.7),
                    // The tile's own label already states the status.
                    child: ExcludeSemantics(
                      child: Center(
                        child: _Status(attachment: attachment, colors: colors),
                      ),
                    ),
                  ),
                PositionedDirectional(
                  top: replyPhone
                      ? AppSpacing.xs
                      : mobilePhoto
                      ? 2
                      : 0,
                  end: replyPhone
                      ? AppSpacing.xs
                      : mobilePhoto
                      ? 2
                      : 0,
                  child: IconButton(
                    tooltip: attachment.kind == AttachmentKind.video
                        ? 'Remove video'
                        : attachment.isGif
                        ? 'Remove GIF'
                        : 'Remove photo $position',
                    icon: mobilePhoto
                        ? DecoratedBox(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: replyPhone
                                  ? AppReplyPage.altFill
                                  : AppPalette.attachmentCountScrim,
                            ),
                            child: Padding(
                              padding: EdgeInsets.all(replyPhone ? 8 : 7),
                              child: const DzIcon(
                                DzIcons.close,
                                size: 12,
                                color: AppPalette.white,
                                strokeWidth: 3,
                              ),
                            ),
                          )
                        : const Icon(Icons.close, size: AppIconSize.md),
                    style: IconButton.styleFrom(
                      backgroundColor: mobilePhoto
                          ? Colors.transparent
                          : colors.surface.withValues(alpha: 0.7),
                      minimumSize: Size.square(
                        mobilePhoto
                            ? AppReplyPage.removeTarget
                            : AppSpacing.minTapTarget,
                      ),
                      padding: mobilePhoto ? EdgeInsets.zero : null,
                      tapTargetSize: mobilePhoto
                          ? MaterialTapTargetSize.shrinkWrap
                          : null,
                    ),
                    onPressed: enabled && !_uploading
                        ? () => context.read<AttachmentsCubit>().remove(
                            attachment.id,
                          )
                        : null,
                  ),
                ),
                if (_shape != null)
                  PositionedDirectional(
                    top: AppSpacing.xs,
                    start: AppSpacing.xs,
                    child: Semantics(
                      container: true,
                      label: thinPhotoBadgeLabel(
                        narrow: _shape == UnusualShape.narrow,
                      ),
                      child: ExcludeSemantics(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: colors.surface.withValues(alpha: 0.85),
                            shape: BoxShape.circle,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(AppSpacing.xs),
                            child: Icon(
                              Icons.info_outline_rounded,
                              size: AppIconSize.md,
                              color: context.appColors.warning,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                if (videoImage != null &&
                    enabled &&
                    !busy &&
                    (attachment.status == AttachmentStatus.ready ||
                        attachment.status == AttachmentStatus.uploaded ||
                        attachment.status == AttachmentStatus.failed))
                  PositionedDirectional(
                    top: 0,
                    start: 0,
                    child: IconButton(
                      tooltip: 'Edit video',
                      icon: const Icon(
                        Icons.edit_outlined,
                        size: AppIconSize.md,
                      ),
                      style: IconButton.styleFrom(
                        backgroundColor: colors.surface.withValues(alpha: 0.7),
                        minimumSize: const Size.square(AppSpacing.minTapTarget),
                      ),
                      onPressed: () => _editVideo(context),
                    ),
                  ),
                if (videoImage != null && preview != null && !busy && !problem)
                  Center(
                    child: IconButton.filled(
                      tooltip: 'Preview video',
                      icon: const Icon(Icons.play_arrow),
                      onPressed: () => withVideoPreview(videoImage.fullBytes, (
                        videoPath,
                      ) async {
                        if (!context.mounted) return;
                        await showAppDialog<void>(
                          context: context,
                          maxWidth: AppSize.alertDialogMax,
                          builder: (context) {
                            return AppDialog(
                              title: 'Preview',
                              body: AspectRatio(
                                aspectRatio:
                                    videoImage.width / videoImage.height,
                                child: PostVideo(
                                  url: videoPath,
                                  poster: Image.memory(preview),
                                  previewController: () =>
                                      pickedVideoController(videoPath),
                                ),
                              ),
                              actions: [
                                AppPillButton(
                                  label: 'Close',
                                  variant: AppButtonVariant.outline,
                                  onPressed: () => Navigator.pop(context),
                                ),
                              ],
                            );
                          },
                        );
                      }),
                    ),
                  ),
                if (_editable && !attachment.isGif)
                  PositionedDirectional(
                    bottom: 0,
                    end: 0,
                    child: IconButton.filledTonal(
                      tooltip: 'Edit photo',
                      onPressed: () => _edit(context),
                      icon: const Icon(
                        Icons.edit_outlined,
                        size: AppIconSize.md,
                      ),
                    ),
                  ),
                if (attachment.isGif)
                  const PositionedDirectional(
                    bottom: AppSpacing.xs,
                    end: AppSpacing.xs,
                    child: GifBadge(),
                  ),
                if (attachment.status == AttachmentStatus.unchecked)
                  // The upload is kept; Retry
                  // checks the same media id again, with no re-upload.
                  PositionedDirectional(
                    bottom: 0,
                    start: 0,
                    child: TextButton(
                      onPressed: enabled
                          ? () => context.read<AttachmentsCubit>().retryCheck(
                              attachment.id,
                            )
                          : null,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(
                          AppSpacing.minTapTarget,
                          AppSpacing.minTapTarget,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm,
                        ),
                        backgroundColor: colors.surface.withValues(alpha: 0.7),
                      ),
                      child: const Text('Retry'),
                    ),
                  )
                else if (attachment.image != null && !busy)
                  PositionedDirectional(
                    bottom: 0,
                    start: replyPhone ? AppSpacing.sm : 0,
                    child: TextButton(
                      focusNode: _altFocus,
                      onPressed: enabled && !_uploading
                          ? () => _describe(context)
                          : null,
                      style: replyPhone
                          // Screen 42: a 28 dp dark pill (its tap box is
                          // still the full 48 dp).
                          ? TextButton.styleFrom(
                              minimumSize: const Size(
                                0,
                                AppReplyPage.altHeight,
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              backgroundColor: AppReplyPage.altFill,
                              foregroundColor: AppPalette.white,
                              disabledForegroundColor: AppPalette.white
                                  .withValues(alpha: 0.6),
                              shape: const StadiumBorder(),
                              textStyle: const TextStyle(
                                fontSize: AppReplyPage.altSize,
                                fontWeight: FontWeight.w800,
                              ),
                            )
                          : TextButton.styleFrom(
                              minimumSize: const Size(
                                AppSpacing.minTapTarget,
                                AppSpacing.minTapTarget,
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.sm,
                              ),
                              backgroundColor: colors.surface.withValues(
                                alpha: 0.7,
                              ),
                            ),
                      child: Text(
                        attachment.altText.isEmpty ? '+ ALT' : 'ALT',
                        semanticsLabel:
                            '${attachment.altText.isEmpty ? 'Add' : 'Edit'} description for ${switch (attachment.kind) {
                              AttachmentKind.gif => 'GIF',
                              AttachmentKind.video => 'video',
                              AttachmentKind.photo => 'photo $position',
                            }}',
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  bool get _uploading => attachment.status == AttachmentStatus.uploading;
}

class _Status extends StatelessWidget {
  const _Status({required this.attachment, required this.colors});

  final Attachment attachment;
  final ColorScheme colors;

  @override
  Widget build(BuildContext context) {
    switch (attachment.status) {
      case AttachmentStatus.processing:
        return const SizedBox.square(
          dimension: AppIconSize.lg,
          child: CircularProgressIndicator(strokeWidth: 2),
        );
      case AttachmentStatus.uploading:
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          child: LinearProgressIndicator(
            value: attachment.progress <= 0 ? null : attachment.progress,
            semanticsLabel: 'Uploading',
          ),
        );
      case AttachmentStatus.failed:
        return _problem(context, Icons.refresh, 'Not sent');
      case AttachmentStatus.unchecked:
        // The tile's Retry button sits at the bottom, where ALT usually is.
        return _problem(
          context,
          Icons.cloud_off_outlined,
          "Couldn't check this image",
        );
      case AttachmentStatus.rejected:
        // The server's reason is written for users (invalid, policy,
        // capacity, "This GIF is too large or too long.").
        return _problem(
          context,
          Icons.block_outlined,
          attachment.rejectionReason.isEmpty
              ? 'Not accepted'
              : attachment.rejectionReason,
        );
      case AttachmentStatus.unsupported:
        return _problem(context, Icons.broken_image_outlined, "Can't use this");
      case AttachmentStatus.ready || AttachmentStatus.uploaded:
        return const SizedBox.shrink();
    }
  }

  Widget _problem(BuildContext context, IconData icon, String text) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: AppIconSize.lg, color: colors.error),
        const SizedBox(height: AppSpacing.xs),
        Flexible(
          child: Text(
            text,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall,
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }
}
