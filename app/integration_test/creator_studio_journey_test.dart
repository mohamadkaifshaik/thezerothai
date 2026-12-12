// Nightly (.github/workflows/nightly.yml): the Creator Studio journey in
// Chrome. Locally, from app/:
//   flutter drive --driver=test_driver/integration_test.dart \
//     --target=integration_test/creator_studio_journey_test.dart \
//     -d web-server --browser-name=chrome
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'support/creator_studio_journey.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Creator Studio: open, switch windows, refresh, offline, top post, back',
    runCreatorStudioJourney,
  );
}
