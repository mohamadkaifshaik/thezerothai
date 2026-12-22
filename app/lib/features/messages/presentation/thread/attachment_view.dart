import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../domain/chat_images.dart';
import '../../domain/chat_media_sends.dart';
import '../../domain/e2ee/sender/message_attachment.dart';
import '../widgets/chat_image.dart';
import '../widgets/message_bubble.dart';
import '../widgets/voice_message.dart';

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
