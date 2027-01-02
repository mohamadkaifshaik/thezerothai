import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/feature_flags/speech_feature_flags.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/speech/speech_flow.dart';
import '../../../../core/speech/speech_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../../shared/widgets/primitives/feedback/app_spinner.dart';
import '../../domain/chat_images.dart';
import '../../domain/e2ee/sender/message_attachment.dart' show clockOf;
import '../../domain/voice_messages.dart';
import 'chat_image.dart' show maybeChatImages;
import 'message_bubble.dart' show messageBubbleForeground;
import 'voice_transcript_view.dart';

abstract final class VoiceCopy {
  static const play = 'Play';
  static const pause = 'Pause';
  static const playOrPause = 'Play or pause';
  static const expired = 'No longer available';
  static const failed = "Couldn't play it. Tap to try again.";
  static const sending = 'Sending voice message…';
  static const position = 'Position';
}

/// The player above [context], or null when there is none (a chat without a
/// vault, a test).
VoicePlayer? maybeVoicePlayer(BuildContext context) {
  try {
    return RepositoryProvider.of<VoicePlayer>(context, listen: false);
  } on ProviderNotFoundException {
    return null;
  } on FlutterError {
    // flutter_bloc reports a missing repository as a FlutterError.
    return null;
  }
}

/// Plays the voice message [attachment] of [scope], or pauses it when it is
/// the one that plays. [from]: starts there. Throws when it cannot be loaded or
/// played.
Future<void> toggleVoice(
  BuildContext context,
  ChatScope scope,
  pb.MessageAttachment attachment, {
  String messageId = '',
  Duration? from,
}) async {
  final player = maybeVoicePlayer(context);
  final images = maybeChatImages(context);
  if (player == null || images == null) throw StateError('no player');
  final media = attachment.media;
  final now = player.state.value;
  if (now.id == media.objectId && now.playing && from == null) {
    return player.pause();
  }
  final bytes = await images.open(scope, media, messageId: messageId);
  await player.play(media.objectId, bytes, media.mimeType, from: from);
}

/// A voice message inside a bubble: play and pause, its waveform (a tap goes
/// there), how long it is or where it is now, and what is said in it, once
/// somebody asks (`voice_transcript_view.dart`).
class VoiceMessageView extends StatefulWidget {
  const VoiceMessageView({
    super.key,
    required this.scope,
    required this.attachment,
    required this.own,
    this.messageId = '',
    this.autoLoad = true,
    this.uploading = false,
    this.progress,
  });

  final ChatScope scope;
  final pb.MessageAttachment attachment;
  final bool own;
  final String messageId;

  /// Loads it before it is played, so that it stays on this device as long as
  /// its message.
  final bool autoLoad;
  final bool uploading;
  final double? progress;

  static const playKey = ValueKey('voice-play');
  static const waveKey = ValueKey('voice-wave');

  @override
  State<VoiceMessageView> createState() => _VoiceMessageViewState();
}

class _VoiceMessageViewState extends State<VoiceMessageView> {
  bool _asked = false;
  bool _busy = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_asked || !widget.autoLoad) return;
    _asked = true;
    final loading = maybeChatImages(
      context,
    )?.open(widget.scope, widget.attachment.media, messageId: widget.messageId);
    // A tap says what is wrong; nothing does before.
    if (loading != null) {
      unawaited(loading.then((_) {}, onError: (Object _) {}));
    }
  }

  /// How far a screen reader's step goes.
  static const _step = Duration(seconds: 2);

  Future<void> _toggle({Duration? from}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    try {
      await toggleVoice(
        context,
        widget.scope,
        widget.attachment,
        messageId: widget.messageId,
        from: from,
      );
    } on ChatImageException catch (e) {
      error = e.message == kChatFileExpired
          ? VoiceCopy.expired
          : VoiceCopy.failed;
    } on Object {
      error = VoiceCopy.failed;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) => VoiceTranscriptHost(
    scope: widget.scope,
    attachment: widget.attachment,
    // A message request's sound is not loaded before somebody asks for it.
    messageId: widget.uploading || !widget.autoLoad ? '' : widget.messageId,
    builder: _build,
  );

  Widget _build(BuildContext context, SpeechService? speech, SpeechFlow? flow) {
    final a = widget.attachment;
    final total = Duration(milliseconds: a.durationMs);
    final color = messageBubbleForeground(context, own: widget.own);
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: color.withValues(alpha: 0.85),
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final player = maybeVoicePlayer(context);
    final seek = player == null || widget.uploading
        ? null
        : (Duration to) => unawaited(_toggle(from: to));
    Widget row(VoicePlayback playback) {
      final mine = playback.id.isNotEmpty && playback.id == a.media.objectId;
      final playing = mine && playback.playing;
      final at = mine ? playback.position : Duration.zero;
      final later = at + _step < total ? at + _step : total;
      final earlier = at > _step ? at - _step : Duration.zero;
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox.square(
            dimension: AppSpacing.minTapTarget,
            child: widget.uploading || _busy
                ? Center(
                    child: AppSpinner(
                      size: AppIconSize.lg,
                      color: color,
                      value: (widget.progress ?? 1) >= 1
                          ? null
                          : widget.progress,
                      semanticsLabel: widget.uploading
                          ? VoiceCopy.sending
                          : null,
                    ),
                  )
                : AppIconButton(
                    key: VoiceMessageView.playKey,
                    icon: playing ? DzIcons.pause : DzIcons.play,
                    tooltip: playing ? VoiceCopy.pause : VoiceCopy.play,
                    color: color,
                    onPressed: player == null ? null : _toggle,
                  ),
          ),
          Flexible(
            child: Semantics(
              container: true,
              slider: true,
              label: VoiceCopy.position,
              value: clockOf(at),
              increasedValue: seek == null ? null : clockOf(later),
              decreasedValue: seek == null ? null : clockOf(earlier),
              onIncrease: seek == null ? null : () => seek(later),
              onDecrease: seek == null ? null : () => seek(earlier),
              excludeSemantics: true,
              child: VoiceWave(
                key: VoiceMessageView.waveKey,
                bars: Uint8List.fromList(a.waveform),
                played: total == Duration.zero
                    ? 0
                    : at.inMilliseconds / total.inMilliseconds,
                color: color,
                onSeek: seek == null ? null : (part) => seek(total * part),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Text(clockOf(mine && at > Duration.zero ? at : total), style: style),
          if (speech != null && flow != null)
            VoiceTranscribeButton(speech: speech, flow: flow, color: color),
        ],
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (player == null)
          row(const VoicePlayback())
        else
          ValueListenableBuilder(
            valueListenable: player.state,
            builder: (context, playback, _) => row(playback),
          ),
        if (_error case final error?)
          Semantics(liveRegion: true, child: Text(error, style: style)),
        if (speech != null && flow != null)
          VoiceTranscriptView(
            speech: speech,
            flow: flow,
            color: color,
            translations: () => readTranscripts(
              context,
              kFeatureLocalVoiceTranscribe,
            )!.translationsOf(widget.scope, widget.messageId),
            playbackId: a.media.objectId,
            playback: player?.state,
            onPlayFrom: player == null
                ? null
                : (at) => unawaited(_toggle(from: at)),
          ),
      ],
    );
  }
}

/// The bars of a recording, the [played] part of them full.
class VoiceWave extends StatelessWidget {
  const VoiceWave({
    super.key,
    required this.bars,
    required this.color,
    this.played = 1,
    this.onSeek,
    this.width = 140,
    this.alignEnd = false,
  });

  final Uint8List bars;
  final Color color;

  /// 0 to 1.
  final double played;

  /// A tap at this part of it, 0 to 1.
  final ValueChanged<double>? onSeek;
  final double width;

  /// The newest bar at the end: a recording that still grows.
  final bool alignEnd;

  static const height = 32.0;

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = math.min(width, constraints.maxWidth);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: onSeek == null
              ? null
              : (d) {
                  final x = (d.localPosition.dx / w).clamp(0.0, 1.0);
                  onSeek!(rtl ? 1 - x : x);
                },
          child: CustomPaint(
            size: Size(w, height),
            painter: _WavePainter(
              bars: bars,
              color: color,
              played: played.clamp(0.0, 1.0),
              alignEnd: alignEnd,
              rtl: rtl,
            ),
          ),
        );
      },
    );
  }
}

class _WavePainter extends CustomPainter {
  _WavePainter({
    required this.bars,
    required this.color,
    required this.played,
    required this.alignEnd,
    required this.rtl,
  });

  final Uint8List bars;
  final Color color;
  final double played;
  final bool alignEnd;
  final bool rtl;

  static const _thick = 2.0;
  static const _step = 3.0;

  @override
  void paint(Canvas canvas, Size size) {
    final slots = math.max(1, size.width ~/ _step);
    final paint = Paint()
      ..strokeWidth = _thick
      ..strokeCap = StrokeCap.round;
    for (var slot = 0; slot < slots; slot++) {
      final int bar;
      if (alignEnd) {
        final i = bars.length - slots + slot;
        if (i < 0) continue;
        bar = bars[i];
      } else {
        bar = bars.isEmpty ? 0 : bars[slot * bars.length ~/ slots];
      }
      final half = math.max(1.0, bar / 255 * (size.height / 2 - _thick));
      final along = slot * _step + _thick / 2;
      final x = rtl ? size.width - along : along;
      paint.color = color.withValues(
        alpha: played > 0 && (slot + 0.5) / slots <= played ? 1 : 0.45,
      );
      canvas.drawLine(
        Offset(x, size.height / 2 - half),
        Offset(x, size.height / 2 + half),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_WavePainter old) =>
      old.played != played ||
      old.color != color ||
      old.rtl != rtl ||
      !identical(old.bars, bars);
}
