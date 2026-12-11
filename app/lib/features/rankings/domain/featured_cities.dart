/// Quick-pick cities on the rankings opt-in sheet.
///
/// Every id must be a live CITY id in the server's area catalogue
/// (`backend/internal/location/areas/areas.json`); an unknown id fails
/// `SetRankingRegion` with "unknown or retired area".
/// `test/features/rankings/featured_cities_test.dart` checks this against the
/// catalogue file, so a catalogue change that retires or renames one of these
/// ids fails CI instead of the opt-in button.
const List<({String id, String name})> kFeaturedRankingCities = [
  (id: 'in.hyd', name: 'Hyderabad'),
  (id: 'in.blr', name: 'Bengaluru'),
  (id: 'in.mum', name: 'Mumbai'),
  (id: 'in.ncr', name: 'Delhi'),
  (id: 'in.chn', name: 'Chennai'),
  (id: 'in.pune', name: 'Pune'),
  (id: 'in.kol', name: 'Kolkata'),
  (id: 'in.amd', name: 'Ahmedabad'),
];
