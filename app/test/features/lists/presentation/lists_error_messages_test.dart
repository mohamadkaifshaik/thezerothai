import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/lists/presentation/lists_error_messages.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the daily follow quota has its own text', () {
    expect(
      listsErrorMessage(
        const QuotaExceededException('x', quota: 'listFollows'),
      ),
      'You can follow up to 30 new Lists a day. Try again tomorrow.',
    );
  });

  test('another daily quota keeps the generic text', () {
    expect(
      listsErrorMessage(const QuotaExceededException('x', quota: 'reports')),
      "You've hit today's limit for this action. It resets tomorrow.",
    );
  });
}
