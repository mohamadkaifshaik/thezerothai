import 'ranking_models.dart';

/// Quick-pick cities on the rankings opt-in sheet.
///
/// Every id must be a live CITY id in the server's area catalogue
/// (`backend/internal/location/areas/areas.json`); an unknown id fails
/// `SetRankingRegion` with "unknown or retired area".
/// `test/features/rankings/featured_cities_test.dart` checks this against the
/// catalogue file, so a catalogue change that retires or renames one of these
/// ids fails CI instead of the opt-in button. The same test checks each
/// `stateCode` against the city's catalogue `state`.
const List<({String id, String name, String stateCode, String stateName})>
kFeaturedRankingCities = [
  (id: 'in.hyd', name: 'Hyderabad', stateCode: 'IN-TG', stateName: 'Telangana'),
  (id: 'in.blr', name: 'Bengaluru', stateCode: 'IN-KA', stateName: 'Karnataka'),
  (id: 'in.mum', name: 'Mumbai', stateCode: 'IN-MH', stateName: 'Maharashtra'),
  (id: 'in.ncr', name: 'Delhi', stateCode: 'IN-DL', stateName: 'Delhi'),
  (id: 'in.chn', name: 'Chennai', stateCode: 'IN-TN', stateName: 'Tamil Nadu'),
  (id: 'in.pune', name: 'Pune', stateCode: 'IN-MH', stateName: 'Maharashtra'),
  (id: 'in.kol', name: 'Kolkata', stateCode: 'IN-WB', stateName: 'West Bengal'),
  (id: 'in.amd', name: 'Ahmedabad', stateCode: 'IN-GJ', stateName: 'Gujarat'),
];

/// Boards a viewer can browse besides their own, per tier: the featured
/// cities for City, their states for State (each once). Country has one
/// board. Each code is a geo_code `GetLeaderboard` accepts for the tier.
List<({String code, String name})> browsableRegions(RankingScope scope) {
  switch (scope) {
    case RankingScope.district:
      return [
        for (final c in kFeaturedRankingCities) (code: c.id, name: c.name),
      ];
    case RankingScope.state:
      final seen = <String>{};
      return [
        for (final c in kFeaturedRankingCities)
          if (seen.add(c.stateCode)) (code: c.stateCode, name: c.stateName),
      ];
    case RankingScope.global:
    case RankingScope.country:
      return const [];
  }
}
