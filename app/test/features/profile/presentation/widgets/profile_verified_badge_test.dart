import 'package:dzeroth/app/session_wiring.dart' show UnexpectedErrorReporter;
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/moderation/data/moderation_repository.dart';
import 'package:dzeroth/features/onboarding/data/identity_repository.dart';
import 'package:dzeroth/features/profile/presentation/widgets/profile_header.dart';
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/shared/widgets/user/verified_badge.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockGraph extends Mock implements GraphRepository {}

class _MockModeration extends Mock implements ModerationRepository {}

class _MockIdentity extends Mock implements IdentityRepository {}

/// The tick after the name, in all three header looks: brand for
/// `verified`, person for `subscriptionVerified`, brand when both arrive,
/// none otherwise.
void main() {
  late _MockGraph graphRepository;

  setUp(() {
    graphRepository = _MockGraph();
    when(() => graphRepository.cached(any())).thenReturn(null);
  });

  const looks = <String, Size>{
    'phone': Size(390, 1200),
    'wide': Size(1000, 1200),
  };

  Future<void> pump(
    WidgetTester tester, {
    required Size size,
    bool brand = false,
    bool subscriber = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<GraphRepository>.value(value: graphRepository),
          RepositoryProvider<ModerationRepository>.value(
            value: _MockModeration(),
          ),
          RepositoryProvider<IdentityRepository>.value(value: _MockIdentity()),
          RepositoryProvider<UnexpectedErrorReporter>.value(value: (e, s) {}),
        ],
        child: MaterialApp(
          theme: appLightTheme,
          home: Scaffold(
            body: SingleChildScrollView(
              child: ProfileHeader(
                profile: identity.Profile(
                  userId: 'u-acme',
                  handle: 'acme',
                  displayName: 'Acme',
                  verified: brand,
                  subscriptionVerified: subscriber,
                ),
                isOwnProfile: false,
                graphEnabled: true,
                relationship: graph.Relationship(userId: 'u-acme'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  VerifiedKind? shownKind(WidgetTester tester) {
    final badges = find.byType(VerifiedBadge);
    final count = badges.evaluate().length;
    expect(count, lessThanOrEqualTo(1));
    return count == 0 ? null : tester.widget<VerifiedBadge>(badges).kind;
  }

  for (final MapEntry(key: name, value: size) in looks.entries) {
    group(name, () {
      testWidgets('brand for verified', (tester) async {
        await pump(tester, size: size, brand: true);
        expect(shownKind(tester), VerifiedKind.brand);
      });

      testWidgets('person for subscriptionVerified', (tester) async {
        await pump(tester, size: size, subscriber: true);
        expect(shownKind(tester), VerifiedKind.person);
      });

      testWidgets('brand when both arrive', (tester) async {
        await pump(tester, size: size, brand: true, subscriber: true);
        expect(shownKind(tester), VerifiedKind.brand);
      });

      testWidgets('none otherwise', (tester) async {
        await pump(tester, size: size);
        expect(shownKind(tester), isNull);
        expect(find.byIcon(Icons.verified), findsNothing);
      });
    });
  }

  testWidgets('the brand tick is the bright brand teal at every size', (
    tester,
  ) async {
    for (final MapEntry(key: look, value: size) in looks.entries) {
      await pump(tester, size: size, brand: true);
      expect(
        tester.widget<Icon>(find.byIcon(Icons.verified)).color,
        AppPalette.tealElectric,
        reason: look,
      );
    }
  });
}
