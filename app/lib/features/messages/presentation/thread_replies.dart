import '../domain/e2ee/pipeline/encrypted_messaging.dart';
import '../domain/message_replies.dart';
import 'widgets/conversation_row.dart' show kConversationSharedPostSnippet;
import 'widgets/message_bubble.dart' show BubbleQuote;

/// The two lines a one-to-one chat shows of [quote]; [peerName] is the other
/// person's.
BubbleQuote replyLines(ReplyQuote quote, {required String peerName}) =>
    quote.kind == ReplyQuoteKind.gone
    ? const BubbleQuote(
        author: kReplyOriginal,
        text: kReplyOriginalGone,
        gone: true,
      )
    : BubbleQuote(
        author: quote.mine ? 'You' : peerName,
        text: quote.kind == ReplyQuoteKind.sharedPost
            ? kConversationSharedPostSnippet
            : quote.text,
      );
