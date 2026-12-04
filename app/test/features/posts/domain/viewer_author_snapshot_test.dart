import 'package:dzeroth/features/posts/domain/viewer_author_snapshot.dart';
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('copies both ticks, so a fresh post shows the viewer\'s own', () {
    final person = viewerAuthorSnapshot(
      identity.Profile(userId: 'u1', subscriptionVerified: true),
    );
    expect(person.subscriptionVerified, isTrue);
    expect(person.verified, isFalse);

    final brand = viewerAuthorSnapshot(
      identity.Profile(userId: 'u1', verified: true),
    );
    expect(brand.verified, isTrue);
    expect(brand.subscriptionVerified, isFalse);
  });

  test('no profile yet: no ticks', () {
    final none = viewerAuthorSnapshot(null);
    expect(none.verified, isFalse);
    expect(none.subscriptionVerified, isFalse);
  });
}
