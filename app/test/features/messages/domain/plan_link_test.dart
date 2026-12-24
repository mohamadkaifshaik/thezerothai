import 'package:dzeroth/features/messages/domain/plan_link.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const id = '1234567890123456789';
  const link = 'https://dzeroth.com/plans/$id';

  test('a link alone is the plan; words before or after it stay', () {
    expect(planLinkIn(link), (beaconId: id, words: ''));
    expect(planLinkIn(' $link '), (beaconId: id, words: ''));
    expect(planLinkIn('Join us? $link'), (beaconId: id, words: 'Join us?'));
    expect(planLinkIn('$link\nBring water'), (
      beaconId: id,
      words: 'Bring water',
    ));
  });

  test('inside a sentence the text stays whole', () {
    const text = 'See $link at seven';
    expect(planLinkIn(text), (beaconId: id, words: text));
  });

  test('a query, a fragment and an ending are part of the link', () {
    expect(planLinkIn('$link?ref=chat#top'), (beaconId: id, words: ''));
    expect(planLinkIn('Here: $link.'), (beaconId: id, words: 'Here:'));
  });

  test('only this app: its own origin and the public site', () {
    const staging = 'https://staging.example.net/plans/$id';
    expect(planLinkIn(staging), isNull);
    expect(planLinkIn(staging, origin: 'https://staging.example.net'), (
      beaconId: id,
      words: '',
    ));
    for (final other in [
      'https://dzeroth.com.evil.net/plans/$id',
      'https://evil.net/dzeroth.com/plans/$id',
      'https://user@evil.net/plans/$id',
    ]) {
      expect(planLinkIn(other), isNull, reason: other);
    }
  });

  test('no plan: other pages, a short id, the edit page, plain words', () {
    for (final text in [
      'https://dzeroth.com/plans/new',
      'https://dzeroth.com/plans/123',
      'https://dzeroth.com/plans/$id/edit',
      'https://dzeroth.com/post/$id',
      'plans/$id',
      '',
    ]) {
      expect(planLinkIn(text), isNull, reason: text);
    }
  });
}
