import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../../core/feature_flags/speech_feature_flags.dart';
import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../domain/chat_file_format.dart';
import '../../domain/chat_images.dart';
import '../../domain/chat_media_sends.dart';
import '../../domain/e2ee/sender/message_attachment.dart';
import '../widgets/chat_image.dart';
import '../widgets/chat_video.dart';
import '../widgets/file_message.dart';
import '../widgets/message_bubble.dart';
import '../widgets/voice_message.dart';
import '../widgets/voice_transcript_view.dart' show readTranscripts;

/// What a bubble of [scope] shows of [attachment], or null without one.
///
/// [messageId]: the message it belongs to, for which a download is kept.
/// [autoLoad] false: it loads when it is tapped (a message request's). [send]:
/// it is an own one on its way.
BubbleAttachment? bubbleAttachment(
  BuildContext context, {
  required ChatScope scope,
  required pb.MessageAttachment? attachment,
  required bool own,
  String messageId = '',
  bool autoLoad = true,
  MediaSend? send,
}) {
  if (attachment == null) return null;
  final media = attachment.media;
  final uploading = send?.state == MediaSendState.sending;
  switch (attachment.kind) {
    case kVoiceAttachment:
      final duration = Duration(milliseconds: attachment.durationMs);
      return BubbleAttachment(
        said: 'a voice message, ${_spoken(duration)}',
        framed: false,
        openParts:
            readTranscripts(context, kFeatureLocalVoiceTranscribe) != null,
        actionLabel: VoiceCopy.playOrPause,
        onAction: () => unawaited(
          toggleVoice(
            context,
            scope,
            attachment,
            messageId: messageId,
          ).then((_) {}, onError: (Object _) {}),
        ),
        child: VoiceMessageView(
          key: ValueKey('voice-${send?.localId ?? media.objectId}'),
          scope: scope,
          attachment: attachment,
          own: own,
          messageId: messageId,
          autoLoad: autoLoad,
          uploading: uploading,
          progress: send?.progress,
        ),
      );
    case kFileAttachment:
      return BubbleAttachment(
        said:
            'a file, ${safeFileName(attachment.fileName)}, '
            '${fileSizeText(chatFileSizeOf(media.sizeBytes.toInt()))}',
        framed: false,
        actionLabel: FileCopy.save,
        onAction: send != null
            ? null
            : () => unawaited(
                saveChatFile(
                  context,
                  scope,
                  attachment,
                  messageId: messageId,
                ).then((_) {}, onError: (Object _) {}),
              ),
        child: FileMessageView(
          key: ValueKey('file-${send?.localId ?? media.objectId}'),
          scope: scope,
          attachment: attachment,
          own: own,
          messageId: messageId,
          uploading: uploading,
          progress: send?.progress,
          pending: send != null,
        ),
      );
    case kVideoAttachment:
      return BubbleAttachment(
        said:
            'a video, '
            '${_spoken(Duration(milliseconds: attachment.durationMs))}',
        framed: true,
        actionLabel: VideoCopy.play,
        onAction: uploading
            ? null
            : () => openChatVideo(
                context,
                scope,
                attachment,
                messageId: messageId,
              ),
        child: ChatVideoView(
          key: ValueKey('video-${send?.localId ?? media.objectId}'),
          scope: scope,
          attachment: attachment,
          messageId: messageId,
          autoLoad: autoLoad,
          uploading: uploading,
          progress: send?.progress,
        ),
      );
    default:
      return BubbleAttachment(
        said: 'a photo',
        framed: true,
        child: ChatImageView(
          key: ValueKey('photo-${send?.localId ?? media.objectId}'),
          scope: scope,
          media: media,
          messageId: messageId,
          autoLoad: autoLoad,
          uploading: uploading,
          progress: send?.progress,
        ),
      );
  }
}

String _spoken(Duration d) {
  final minutes = d.inMinutes;
  final seconds = d.inSeconds % 60;
  String n(int n, String unit) => '$n $unit${n == 1 ? '' : 's'}';
  return [
    if (minutes > 0) n(minutes, 'minute'),
    if (seconds > 0 || minutes == 0) n(seconds, 'second'),
  ].join(' ');
}
