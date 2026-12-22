import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/chat_images.dart';
import '../../domain/chat_media_sends.dart';
import '../../domain/e2ee/pipeline/encrypted_messaging.dart' show SendProgress;
import '../widgets/chat_image.dart';
import '../widgets/message_bubble.dart';

/// The photos on their way above [context], or null where there are none (no
/// encrypted chats on this platform).
ChatMediaSends? maybeMediaSends(BuildContext context) {
  try {
    return RepositoryProvider.of<ChatMediaSends>(context, listen: false);
  } on ProviderNotFoundException {
    return null;
  } on FlutterError {
    // flutter_bloc reports a missing repository as a FlutterError.
    return null;
  }
}

/// Builds with the photos of [scope] that are on their way, newest first, and
/// again when they change. A null [scope]: always none.
class MediaSendsBuilder extends StatelessWidget {
  const MediaSendsBuilder({
    super.key,
    required this.scope,
    required this.builder,
  });

  final ChatScope? scope;
  final Widget Function(BuildContext context, List<MediaSend> sends) builder;

  @override
  Widget build(BuildContext context) {
    final scope = this.scope;
    final sends = scope == null ? null : maybeMediaSends(context);
    if (sends == null) return builder(context, const []);
    final ValueListenable<List<MediaSend>> rows = sends.rows;
    return ValueListenableBuilder(
      valueListenable: rows,
      builder: (context, _, _) => builder(context, sends.of(scope!)),
    );
  }
}

/// An own photo on its way: the bubble it will have, with how far it is and
/// what can be done about it.
class MediaSendBubble extends StatelessWidget {
  const MediaSendBubble({
    super.key,
    required this.send,
    required this.now,
    required this.onOpenLink,
    this.quote,
  });

  final MediaSend send;
  final DateTime now;
  final void Function(Uri uri) onOpenLink;
  final BubbleQuote? quote;

  @override
  Widget build(BuildContext context) {
    final sends = context.read<ChatMediaSends>();
    return MessageBubble.group(
      id: send.localId,
      own: true,
      text: send.content.text,
      at: send.at,
      peerName: 'You',
      now: now,
      firstOfGroup: true,
      lastOfGroup: true,
      onOpenLink: onOpenLink,
      quote: quote,
      photo: ChatImageView(
        key: ValueKey('photo-${send.localId}'),
        scope: send.scope,
        media: send.shown,
        uploading: send.state == MediaSendState.sending,
        progress: send.progress,
      ),
      progress: switch (send.state) {
        MediaSendState.waiting => SendProgress.waiting,
        MediaSendState.sending => SendProgress.sending,
        MediaSendState.failed => SendProgress.notSent,
      },
      problem: send.problem,
      sendError: send.error,
      onRetry: sends.retry,
      onDiscard: (id) => unawaited(sends.discard(id)),
    );
  }
}
