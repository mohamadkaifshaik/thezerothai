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

  // The classic header, the wide hero, and the phone header (the hero
  // style in a phone-sized window).
  const looks = <String, (ProfileHeaderStyle, Size)>{
    'header': (ProfileHeaderStyle.classic, Size(800, 1200)),
    'hero': (ProfileHeaderStyle.hero, Size(1000, 1200)),
    'phone header': (ProfileHeaderStyle.hero, Size(390, 1200)),
  };

  Future<void> pump(
    WidgetTester tester, {
    required ProfileHeaderStyle style,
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
                style: style,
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

  for (final MapEntry(key: name, value: (style, size)) in looks.entries) {
    group(name, () {
      testWidgets('brand for verified', (tester) async {
        await pump(tester, style: style, size: size, brand: true);
        expect(shownKind(tester), VerifiedKind.brand);
      });

      testWidgets('person for subscriptionVerified', (tester) async {
        await pump(tester, style: style, size: size, subscriber: true);
        expect(shownKind(tester), VerifiedKind.person);
      });

      testWidgets('brand when both arrive', (tester) async {
        await pump(
          tester,
          style: style,
          size: size,
          brand: true,
          subscriber: true,
        );
        expect(shownKind(tester), VerifiedKind.brand);
      });

      testWidgets('none otherwise', (tester) async {
        await pump(tester, style: style, size: size);
        expect(shownKind(tester), isNull);
        expect(find.byIcon(Icons.verified), findsNothing);
      });
    });
  }

  testWidgets('the wide hero draws the brand tick in the bright teal on its '
      'navy band, in the light theme too', (tester) async {
    final (style, size) = looks['hero']!;
    await pump(tester, style: style, size: size, brand: true);
    expect(
      tester.widget<VerifiedBadge>(find.byType(VerifiedBadge)).onDark,
      isTrue,
    );
    expect(
      tester.widget<Icon>(find.byIcon(Icons.verified)).color,
      AppPalette.tealElectric,
    );
  });

  testWidgets('the white headers use the bright brand teal too', (tester) async {
    for (final look in ['header', 'phone header']) {
      final (style, size) = looks[look]!;
      await pump(tester, style: style, size: size, brand: true);
      expect(
        tester.widget<Icon>(find.byIcon(Icons.verified)).color,
        AppPalette.tealElectric,
        reason: look,
      );
    }
  });
}
