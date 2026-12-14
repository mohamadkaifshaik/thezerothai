import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/shared/format/error_message_mapper.dart';
import 'package:dzeroth/shared/format/restriction_message.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('says what is restricted, until when, and where to appeal', () {
    final until = DateTime.utc(2026, 12, 20, 10);
    expect(
      restrictionMessage(AccountRestriction.posting, until),
      allOf(startsWith("You can't post until "), endsWith(kAccountStatusHint)),
    );
    expect(
      restrictionMessage(AccountRestriction.messaging, null),
      "You can't send messages. $kAccountStatusHint",
    );
    expect(
      restrictionMessage(AccountRestriction.account, null),
      startsWith('Your account is suspended.'),
    );
  });

  test('a moderation restriction wins over the screen wording', () {
    const restricted = AccountRestrictedException(
      'raw server text',
      restriction: AccountRestriction.posting,
    );
    final text = commonActionErrorMessage(
      restricted,
      fallback: 'fallback',
      accountRestrictedMessage: 'screen wording',
    );
    expect(text, contains("You can't post"));
    expect(text, isNot(contains('raw server text')));
    expect(
      commonActionErrorMessage(
        const AccountRestrictedException('raw'),
        fallback: 'fallback',
        accountRestrictedMessage: 'screen wording',
      ),
      'screen wording',
    );
  });
}
