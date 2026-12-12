import 'dart:convert';
import 'dart:io';

import 'package:dzeroth/features/rankings/domain/featured_cities.dart';
import 'package:dzeroth/features/rankings/domain/ranking_models.dart';
import 'package:flutter_test/flutter_test.dart';

/// The opt-in quick picks are sent as `area_id` to `SetRankingRegion`, which
/// rejects anything the server catalogue does not hold as a live entry.
void main() {
  test(
    'every featured ranking city is a live CITY in the server catalogue',
    () {
      final file = File('../backend/internal/location/areas/areas.json');
      expect(
        file.existsSync(),
        isTrue,
        reason: 'catalogue not found at ${file.path}',
      );
      final catalogue =
          jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      final byId = <String, Map<String, dynamic>>{
        for (final a
            in (catalogue['areas'] as List).cast<Map<String, dynamic>>())
          a['id'] as String: a,
      };

      for (final city in kFeaturedRankingCities) {
        final entry = byId[city.id];
        expect(
          entry,
          isNotNull,
          reason: '${city.name}: ${city.id} is not in the catalogue',
        );
        expect(entry!['kind'], 'CITY', reason: '${city.id} is not a CITY');
        expect(entry['retired'], isFalse, reason: '${city.id} is retired');
        expect(
          entry['state'],
          city.stateCode,
          reason: '${city.id}: state is not ${city.stateCode}',
        );
      }
    },
  );

  test('every featured state name matches the server state list', () {
    final src = File('../backend/internal/location/states.go')
        .readAsStringSync();
    for (final city in kFeaturedRankingCities) {
      expect(
        src.contains('"${city.stateCode}": "${city.stateName}"'),
        isTrue,
        reason: '${city.stateCode} is not "${city.stateName}" in states.go',
      );
    }
  });

  test('browsable regions: featured cities, their states once, no country', () {
    expect(
      browsableRegions(RankingScope.district).map((r) => r.code),
      kFeaturedRankingCities.map((c) => c.id),
    );
    final states = browsableRegions(RankingScope.state).map((r) => r.code);
    expect(states.toSet().length, states.length);
    expect(states, contains('IN-MH'));
    expect(browsableRegions(RankingScope.country), isEmpty);
  });

  test('featured ranking cities are unique', () {
    final ids = kFeaturedRankingCities.map((c) => c.id).toList();
    expect(ids.toSet().length, ids.length);
  });
}
