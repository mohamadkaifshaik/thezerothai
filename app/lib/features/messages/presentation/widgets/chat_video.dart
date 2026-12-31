import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../../../core/feature_flags/speech_feature_flags.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../../../shared/widgets/post/media/video_picture.dart';
import '../../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../../shared/widgets/primitives/buttons/app_picture_button.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../../shared/widgets/primitives/feedback/app_spinner.dart';
import '../../domain/chat_images.dart';
import '../../domain/chat_videos.dart';
import '../../domain/e2ee/sender/message_attachment.dart' show clockOf;
import 'chat_image.dart' show blurhashPng, chatImageBox, maybeChatImages;
import 'chat_video_captions.dart';
import 'file_message.dart' show maybeFileSaver;
import 'voice_transcript_view.dart' show watchTranscripts;

abstract final class VideoCopy {
  static const play = 'Play video';
  static const pause = 'Pause';
  static const close = 'Close video';
  static const save = 'Save video';
  static const saved = 'Video saved';
  static const expired = 'Video no longer available';
  static const failed = "Couldn't play this video.";
  static const notSaved = "Couldn't save the video. Try again.";
  static const sending = 'Sending video…';
  static const retry = 'Retry';
  static const captions = 'Captions';
}

/// What puts a video before the player above [context], or null.
ChatVideoStage? maybeVideoStage(BuildContext context) {
  try {
    return RepositoryProvider.of<ChatVideoStage>(context, listen: false);
  } on ProviderNotFoundException {
    return null;
  } on FlutterError {
    // flutter_bloc reports a missing repository as a FlutterError.
    return null;
  }
}

/// The still of [video], remembered in memory under its file's id.
Future<Uint8List> _stillOf(
  ChatImages images,
  pb.MessageMedia media,
  ChatVideoReader video,
) async {
  final still = await video.poster();
  images.remember('still:${media.objectId}', still);
  return still;
}

/// Opens the video [attachment] of [scope] full screen and plays it.
void openChatVideo(
  BuildContext context,
  ChatScope scope,
  pb.MessageAttachment attachment, {
  String messageId = '',
}) {
  final images = maybeChatImages(context);
  final stage = maybeVideoStage(context);
  if (images == null || stage == null) return;
  unawaited(
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        pageBuilder: (_, _, _) => ChatVideoScreen(
          video: ChatVideoReader(
            images,
            scope,
            attachment,
            messageId: messageId,
          ),
          stage: stage,
          still: images.cachedBytes('still:${attachment.media.objectId}'),
        ),
      ),
    ),
  );
}

/// A video inside a bubble: its still, how long it is, and a play button that
/// opens it.
class ChatVideoView extends StatefulWidget {
  const ChatVideoView({
    super.key,
    required this.scope,
    required this.attachment,
    this.messageId = '',
    this.autoLoad = true,
    this.uploading = false,
    this.progress,
    this.maxWidth = 260,
    this.maxHeight = 320,
  });

  final ChatScope scope;
  final pb.MessageAttachment attachment;
  final String messageId;

  /// Loads the still (and with it the start of the video) at once.
  final bool autoLoad;
  final bool uploading;
  final double? progress;
  final double maxWidth;
  final double maxHeight;

  static const playKey = ValueKey('video-open');

  @override
  State<ChatVideoView> createState() => _ChatVideoViewState();
}

class _ChatVideoViewState extends State<ChatVideoView> {
  Uint8List? _still;
  ChatImages? _images;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_images != null) return;
    _images = maybeChatImages(context);
    _load();
  }

  @override
  void didUpdateWidget(ChatVideoView old) {
    super.didUpdateWidget(old);
    if (old.attachment.media.objectId != widget.attachment.media.objectId) {
      _load();
    }
  }

  void _load() {
    final images = _images;
    if (images == null) return;
    final media = widget.attachment.media;
    final hit = images.cachedBytes('still:${media.objectId}');
    // The file only got its name: the picture stays until then.
    if (hit != null) _still = hit;
    if (hit != null || !widget.autoLoad) return;
    unawaited(
      _stillOf(
        images,
        media,
        ChatVideoReader(
          images,
          widget.scope,
          widget.attachment,
          messageId: widget.messageId,
        ),
      ).then((still) {
        if (mounted && media.objectId == widget.attachment.media.objectId) {
          setState(() => _still = still);
        }
      }, onError: (Object _) {}), // the BlurHash stays; playing says why
    );
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.attachment;
    final m = a.media;
    final box = chatImageBox(
      m.width,
      m.height,
      widget.maxWidth,
      widget.maxHeight,
    );
    final still = _still ?? blurhashPng(m.blurhash);
    final playable = !widget.uploading && maybeVideoStage(context) != null;
    return AppPictureButton(
      key: ChatVideoView.playKey,
      radius: AppRadius.field,
      onPressed: playable
          ? () => openChatVideo(
              context,
              widget.scope,
              a,
              messageId: widget.messageId,
            )
          : null,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.field),
        child: SizedBox(
          width: box.width,
          height: box.height,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (still != null)
                Image.memory(still, fit: BoxFit.cover, gaplessPlayback: true)
              else
                ColoredBox(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                ),
              Center(
                child: _Badge(
                  round: true,
                  child: widget.uploading
                      ? AppSpinner(
                          size: 28,
                          value: (widget.progress ?? 1) >= 1
                              ? null
                              : widget.progress,
                          color: AppColors.onPhotoBackground,
                          semanticsLabel: VideoCopy.sending,
                        )
                      : const DzIcon(
                          DzIcons.play,
                          size: 32,
                          color: AppColors.onPhotoBackground,
                        ),
                ),
              ),
              PositionedDirectional(
                start: AppSpacing.sm,
                bottom: AppSpacing.sm,
                child: _Badge(
                  child: Text(
                    clockOf(Duration(milliseconds: a.durationMs)),
                    style: Theme.of(context).textTheme.labelSmall
                        ?.copyWith(color: AppColors.onPhotoBackground),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A dark patch that keeps [child] readable over any picture.
class _Badge extends StatelessWidget {
  const _Badge({required this.child, this.round = false});

  final Widget child;
  final bool round;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: AppColors.photoBackground.withValues(alpha: 0.55),
      shape: round ? BoxShape.circle : BoxShape.rectangle,
      borderRadius: round ? null : BorderRadius.circular(AppRadius.pill),
    ),
    child: Padding(
      padding: round
          ? const EdgeInsets.all(AppSpacing.sm)
          : const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: 2),
      child: child,
    ),
  );
}

/// A video message full screen: plays at once, with a bar to move in it, and can
/// be saved.
class ChatVideoScreen extends StatefulWidget {
  const ChatVideoScreen({
    super.key,
    required this.video,
    required this.stage,
    this.still,
    this.createPlayer = VideoPlayerController.networkUrl,
  });

  final ChatVideoReader video;
  final ChatVideoStage stage;

  /// Shown until it plays.
  final Uint8List? still;

  /// The player of an address; tests pass their own.
  final VideoPlayerController Function(Uri address) createPlayer;

  static const playKey = ValueKey('video-play');
  static const saveKey = ValueKey('video-save');
  static const captionsKey = ValueKey('video-captions');

  @override
  State<ChatVideoScreen> createState() => _ChatVideoScreenState();
}

class _ChatVideoScreenState extends State<ChatVideoScreen> {
  StagedChatVideo? _staged;
  VideoPlayerController? _player;
  double? _loaded;
  String? _error;
  double? _saving;

  /// The captions show (`chat_video_captions.dart`).
  bool _captions = false;

  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  @override
  void dispose() {
    unawaited(_close());
    super.dispose();
  }

  Future<void> _close() async {
    final player = _player;
    final staged = _staged;
    _player = null;
    _staged = null;
    unawaited(player?.dispose());
    await staged?.close();
  }

  Future<void> _open() async {
    StagedChatVideo? staged;
    VideoPlayerController? player;
    try {
      // The first part says whether the video is still to be had at all.
      await widget.video.poster();
      staged = await widget.stage.open(
        widget.video,
        onProgress: (done) {
          if (mounted) setState(() => _loaded = done);
        },
      );
      player = widget.createPlayer(staged.address);
      await player.initialize();
      if (!mounted) throw StateError('closed');
      setState(() {
        _staged = staged;
        _player = player;
      });
      await player.play();
    } on Object catch (e) {
      if (!identical(_player, player) || player == null) {
        // Not waited for: a player that was never made does not finish.
        unawaited(player?.dispose());
        unawaited(staged?.close());
      }
      if (!mounted) return;
      setState(
        () => _error = e is ChatImageException && e.message == kChatFileExpired
            ? VideoCopy.expired
            : VideoCopy.failed,
      );
    }
  }

  void _toggle() {
    final player = _player;
    if (player == null) return;
    final now = player.value;
    if (now.isPlaying) {
      unawaited(player.pause());
    } else {
      if (now.position >= now.duration) {
        unawaited(player.seekTo(Duration.zero));
      }
      unawaited(player.play());
    }
  }

  Future<void> _save() async {
    final saver = maybeFileSaver(context);
    if (saver == null || _saving != null) return;
    final messenger = ScaffoldMessenger.of(context);
    final video = widget.video;
    var line = VideoCopy.saved;
    try {
      final sink = await saver.create('dZeroth video.mp4', 'video/mp4');
      if (sink == null) return;
      try {
        for (var at = 0; at < video.length;) {
          if (mounted) setState(() => _saving = at / video.length);
          final end = video.partEnd(at);
          await sink.add(await video.read(at, end));
          at = end;
        }
        await sink.close();
      } on Object {
        await sink.abandon();
        rethrow;
      }
    } on Object {
      line = VideoCopy.notSaved;
    } finally {
      if (mounted) setState(() => _saving = null);
    }
    messenger.showAppSnack(line);
  }

  @override
  Widget build(BuildContext context) {
    final player = _player;
    final staged = _staged;
    final still = widget.still;
    final transcripts = watchTranscripts(context, kFeatureLocalVideoCaptions);
    unawaited(transcripts?.speech.check());
    return Scaffold(
      backgroundColor: AppColors.photoBackground,
      body: SafeArea(
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (player != null)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _toggle,
                child: Center(
                  child: AspectRatio(
                    aspectRatio: player.value.aspectRatio,
                    child: VideoPicture(player),
                  ),
                ),
              )
            else ...[
              if (still != null)
                Center(child: Image.memory(still, fit: BoxFit.contain)),
              Center(
                child: _error == null
                    ? AppSpinner(
                        size: AppIconSize.xl,
                        color: AppColors.onPhotoBackground,
                        value: _loaded,
                      )
                    : _Problem(
                        text: _error!,
                        onRetry: _error == VideoCopy.expired
                            ? null
                            : () {
                                setState(() => _error = null);
                                unawaited(_open());
                              },
                      ),
              ),
            ],
            PositionedDirectional(
              top: AppSpacing.sm,
              start: AppSpacing.sm,
              child: AppIconButton(
                icon: DzIcons.close,
                tooltip: VideoCopy.close,
                color: AppColors.onPhotoBackground,
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ),
            if (player != null && maybeFileSaver(context) != null)
              PositionedDirectional(
                top: AppSpacing.sm,
                end: AppSpacing.sm,
                child: _saving == null
                    ? AppIconButton(
                        key: ChatVideoScreen.saveKey,
                        icon: DzIcons.download,
                        tooltip: VideoCopy.save,
                        color: AppColors.onPhotoBackground,
                        onPressed: () => unawaited(_save()),
                      )
                    : Padding(
                        padding: const EdgeInsets.all(AppSpacing.smd),
                        child: AppSpinner(
                          size: AppIconSize.lg,
                          color: AppColors.onPhotoBackground,
                          value: _saving,
                        ),
                      ),
              ),
            if (player != null)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_captions && transcripts != null && staged != null)
                      ChatVideoCaptions(
                        transcripts: transcripts,
                        video: widget.video,
                        source: '${staged.address}',
                        player: player,
                        onOff: () => setState(() => _captions = false),
                      ),
                    _Controls(
                      player: player,
                      onToggle: _toggle,
                      canCaption: transcripts?.speech.available,
                      captions: _captions,
                      onCaptions: () => setState(() => _captions = !_captions),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Problem extends StatelessWidget {
  const _Problem({required this.text, required this.onRetry});

  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Semantics(
        liveRegion: true,
        child: Text(
          text,
          style: Theme.of(context).textTheme.bodyLarge
              ?.copyWith(color: AppColors.onPhotoBackground),
        ),
      ),
      if (onRetry != null) ...[
        const SizedBox(height: AppSpacing.md),
        AppPillButton(
          label: VideoCopy.retry,
          variant: AppButtonVariant.white,
          compact: true,
          onPressed: onRetry,
        ),
      ],
    ],
  );
}

class _Controls extends StatelessWidget {
  const _Controls({
    required this.player,
    required this.onToggle,
    required this.canCaption,
    required this.captions,
    required this.onCaptions,
  });

  final VideoPlayerController player;
  final VoidCallback onToggle;

  /// Whether this device can write captions; null: not for this caller.
  final ValueListenable<bool?>? canCaption;
  final bool captions;
  final VoidCallback onCaptions;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: AppColors.onPhotoBackground,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return ValueListenableBuilder(
      valueListenable: player,
      builder: (context, now, _) {
        final total = now.duration.inMilliseconds;
        final at = now.position.inMilliseconds.clamp(0, total);
        return ColoredBox(
          color: AppColors.photoBackground.withValues(alpha: 0.5),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
            child: Row(
              children: [
                AppIconButton(
                  key: ChatVideoScreen.playKey,
                  icon: now.isPlaying ? DzIcons.pause : DzIcons.play,
                  tooltip: now.isPlaying ? VideoCopy.pause : VideoCopy.play,
                  color: AppColors.onPhotoBackground,
                  onPressed: onToggle,
                ),
                Text(clockOf(now.position), style: style),
                Expanded(
                  child: Slider(
                    value: total == 0 ? 0 : at / total,
                    activeColor: AppColors.onPhotoBackground,
                    inactiveColor: AppColors.onPhotoBackground.withValues(
                      alpha: 0.35,
                    ),
                    semanticFormatterCallback: (v) => clockOf(now.duration * v),
                    onChanged: (v) =>
                        unawaited(player.seekTo(now.duration * v)),
                  ),
                ),
                Text(clockOf(now.duration), style: style),
                if (canCaption case final canCaption?) ...[
                  const SizedBox(width: AppSpacing.sm),
                  ValueListenableBuilder(
                    valueListenable: canCaption,
                    builder: (context, can, _) => can ?? false
                        ? Semantics(
                            toggled: captions,
                            child: AppIconButton(
                              key: ChatVideoScreen.captionsKey,
                              icon: DzIcons.alt,
                              tooltip: VideoCopy.captions,
                              color: captions
                                  ? AppColors.photoBackground
                                  : AppColors.onPhotoBackground,
                              background: captions
                                  ? AppColors.onPhotoBackground
                                  : null,
                              onPressed: onCaptions,
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
                const SizedBox(width: AppSpacing.sm),
              ],
            ),
          ),
        );
      },
    );
  }
}
