import '../../../gen/dzeroth/posts/v1/posts.pbenum.dart' show ReplyPolicy;
import 'composer_draft.dart';
import 'poll_rules.dart';

/// What makes two post requests the same for the server: text, media ids, alt
/// texts and the audience. Idempotency keys are remembered per such body.
String postBodyKey(
  String text,
  List<String> mediaIds,
  List<String> altTexts,
  ReplyPolicy policy, [
  DraftPoll? poll,
]) {
  var body = mediaIds.isEmpty
      ? text
      : '$text\u0001${mediaIds.join(',')}\u0001${altTexts.join('\u0002')}';
  // The poll is part of the request. Keyed on the NORMALISED labels and the
  // length, like the server's hash: an edit that changes only spacing is the
  // same request and reuses its key; any real change gets its own.
  if (poll != null) {
    body =
        '$body\u0001poll=${analyzePoll(poll).stored.join('\u001f')}'
        '\u0001dur=${poll.durationMinutes}';
  }
  // A different audience is a different request body for the server.
  return policy == ReplyPolicy.REPLY_POLICY_UNSPECIFIED
      ? body
      : 'p:${policy.value}\u0001$body';
}
