import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/rankings/domain/ranking_models.dart';
import 'package:dzeroth/features/rankings/presentation/rankings_error_messages.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 11, 12);

  group('rankingsRegionErrorMessage', () {
    test('cooldown names the date it ends', () {
      final msg = rankingsRegionErrorMessage(
        const StateConflictException(kGeoCooldownReason),
        cooldownUntil: DateTime(2027, 1, 10, 9),
        now: now,
      );
      expect(msg, 'You can change your city again on 10 Jan.');
    });

    test('cooldown without a known end states the rule', () {
      expect(
        rankingsRegionErrorMessage(
          const StateConflictException(kGeoCooldownReason),
          now: now,
        ),
        'You can change your city once every 30 days.',
      );
    });

    test('never shows the raw server message', () {
      const raw = 'rankings: unknown or retired area in.zzz';
      for (final e in <AppException>[
        const ValidationException(raw),
        const NetworkException(raw),
        const UnknownApiException(raw),
        const StateConflictException('something_new'),
      ]) {
        expect(rankingsRegionErrorMessage(e, now: now), isNot(contains(raw)));
      }
    });
  });

  group('ViewerRank.canChangeCity', () {
    test('free with no cooldown', () {
      expect(const ViewerRank().canChangeCity(now), isTrue);
    });
    test('blocked while the cooldown runs', () {
      final v = ViewerRank(
        optedIn: true,
        geoCooldownUntil: now.add(const Duration(days: 20)),
      );
      expect(v.canChangeCity(now), isFalse);
    });
    test('the grace window allows one correction', () {
      final v = ViewerRank(
        optedIn: true,
        geoCooldownUntil: now.add(const Duration(days: 30)),
        graceUntil: now.add(const Duration(hours: 5)),
      );
      expect(v.canChangeCity(now), isTrue);
    });
  });
}
