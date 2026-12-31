import '../../../core/network/app_exception.dart';
import '../../../shared/format/error_message_mapper.dart';

const kArticleActionFailedMessage =
    'Could not load or save this article. Please try again.';

/// The parts of an article the server checks. Its reason for one of them says
/// what the author has to change; for any other field it is about the request.
const _authorFields = {'title', 'body', 'caption', 'cover_media_id'};

/// Friendly text for a failed load, save, publish or delete in the library and
/// the editor: never the raw server text. The screen answers the refusals that
/// need more than a sentence (draft limit, Plus, another device's edit) itself.
String articleErrorMessage(AppException error) => switch (error) {
  ValidationException(:final field, :final message)
      when _authorFields.contains(field) && message.isNotEmpty =>
    _sentence(message),
  // A limit names itself: which one, and when it ends.
  LimitReachedException(:final message) when message.isNotEmpty => message,
  NotFoundException() => 'This article is no longer available.',
  MediaNotReadyException() =>
    'An image in this article is not ready. Remove it or upload it again.',
  ScreeningUnavailableException() =>
    "Images can't be checked right now. Please try again in a few minutes.",
  SubscriptionCheckUnavailableException() =>
    "Couldn't check your subscription. Please try again.",
  FeatureDisabledException() => "Articles aren't available right now.",
  _ => commonActionErrorMessage(
    error,
    quotaNoun: 'articles',
    emailNotVerifiedMessage: 'Please verify your email address to publish.',
    unauthenticatedMessage: 'Your session expired. Please sign in again.',
    fallback: kArticleActionFailedMessage,
  ),
};

/// "body is too long" as "Body is too long."
String _sentence(String text) {
  final first = text[0].toUpperCase() + text.substring(1);
  return first.endsWith('.') ? first : '$first.';
}
