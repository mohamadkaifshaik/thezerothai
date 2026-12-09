import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/shared/widgets/user/verified_badge.dart';
import 'package:flutter_test/flutter_test.dart';

/// The server's two bits and the tick they show: `verified` (brand) wins
/// over `subscriptionVerified` (person); neither shows none.
const kTickCases = <(bool brand, bool subscriber, VerifiedKind? kind)>[
  (false, true, VerifiedKind.person),
  (true, false, VerifiedKind.brand),
  (true, true, VerifiedKind.brand),
  (false, false, null),
];

/// The test name of one [kTickCases] entry.
String tickCaseName(bool brand, bool subscriber, VerifiedKind? kind) =>
    'verified=$brand subscriptionVerified=$subscriber shows '
    '${kind?.name ?? 'no tick'}';

/// Sets the two tick bits on [author] and returns it.
common.AuthorSnapshot withTick(
  common.AuthorSnapshot author, {
  bool brand = false,
  bool subscriber = false,
}) => author
  ..verified = brand
  ..subscriptionVerified = subscriber;

/// The kind of the one [VerifiedBadge] on screen (inside [within] when
/// given), or null when there is none. Fails on more than one.
VerifiedKind? shownTick(WidgetTester tester, {Finder? within}) {
  final badges = within == null
      ? find.byType(VerifiedBadge)
      : find.descendant(of: within, matching: find.byType(VerifiedBadge));
  final count = badges.evaluate().length;
  expect(count, lessThanOrEqualTo(1), reason: 'one tick at most');
  return count == 0 ? null : tester.widget<VerifiedBadge>(badges).kind;
}

/// The tick sits after [name] on its line and inside the screen's
/// [width]: a long name gave way, the tick did not.
void expectTickAfterName(WidgetTester tester, Finder name, double width) {
  final tick = tester.getRect(find.byType(VerifiedBadge));
  final text = tester.getRect(name);
  expect(tick.left, greaterThanOrEqualTo(text.right - 0.01));
  expect(tick.right, lessThanOrEqualTo(width));
  expect(
    tick.center.dy,
    inExclusiveRange(text.top, text.bottom),
    reason: 'on the name line',
  );
}
