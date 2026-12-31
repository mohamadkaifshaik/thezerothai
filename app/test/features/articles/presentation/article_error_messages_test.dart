import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/articles/presentation/article_error_messages.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // What the server or the HTTP client said, which no reader should see.
  const raw = 'HTTP 503: rpc internal';

  test('no failure shows the text it came with', () {
    for (final error in <AppException>[
      const NetworkException(raw),
      const NetworkException(raw, retryAfter: Duration(seconds: 5)),
      const UnknownApiException(raw),
      const RateLimitedException(raw),
      const QuotaExceededException(raw),
      const DegradedModeException(raw),
      const UnauthenticatedException(raw),
      const NotFoundException(raw),
      const EmailNotVerifiedException(raw),
      const AccountRestrictedException(raw),
      const FeatureDisabledException(raw, feature: 'articles'),
      const ScreeningUnavailableException(raw),
      const MediaNotReadyException(raw),
      const SubscriptionCheckUnavailableException(raw),
      const StateConflictException(raw),
    ]) {
      final text = articleErrorMessage(error);
      expect(text, isNot(contains(raw)), reason: '${error.runtimeType}');
      expect(text, isNot('The current state does not allow that.'));
      expect(text, isNotEmpty);
    }
  });

  test('offline, busy and gone each say so', () {
    expect(
      articleErrorMessage(const NetworkException(raw)),
      kNetworkFailureMessage,
    );
    expect(
      articleErrorMessage(
        const NetworkException(raw, retryAfter: Duration(seconds: 5)),
      ),
      kServerBusyMessage,
    );
    expect(
      articleErrorMessage(const NotFoundException(raw)),
      'This article is no longer available.',
    );
  });

  test('a refused field says which rule, as a sentence', () {
    expect(
      articleErrorMessage(
        const ValidationException(
          'an article has at most 20 images',
          field: 'body',
        ),
      ),
      'An article has at most 20 images.',
    );
    // Nothing the author can put right.
    expect(
      articleErrorMessage(
        const ValidationException('invalid publication key', field: 'x'),
      ),
      kArticleActionFailedMessage,
    );
  });
}
