import 'package:dzeroth/features/profile/domain/profile_scene.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_scene.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('an account always gets the same drawing', () {
    // Fixed on purpose: a change here would swap everyone's cover.
    expect(profileScene('u-alice'), profileScene('u-alice'));
    expect(
      [
        for (final id in ['u-alice', 'u-kaif', '']) profileScene(id),
      ],
      [AppSceneKind.lake, AppSceneKind.books, AppSceneKind.lake],
    );
  });

  test('accounts are spread over all the drawings', () {
    final counts = <AppSceneKind, int>{};
    for (var i = 0; i < 800; i++) {
      counts.update(profileScene('user$i'), (n) => n + 1, ifAbsent: () => 1);
    }
    expect(counts.keys.toSet(), AppSceneKind.values.toSet());
    expect(counts.values.every((n) => n > 50), isTrue, reason: '$counts');
  });

  test('a drawing with a dark sky is known, for the status bar', () {
    expect(sceneIsDark(AppSceneKind.books), isTrue);
    expect(sceneIsDark(AppSceneKind.street), isTrue);
    expect(sceneIsDark(AppSceneKind.lake), isFalse);
    expect(sceneIsDark(AppSceneKind.hills), isFalse);
  });
}
