import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:mocktail/mocktail.dart';

/// A mock [GraphRepository] for tests that open someone's profile: it shares
/// nothing with them unless the test says so.
class MockGraph extends Mock implements GraphRepository {
  MockGraph() {
    when(() => commonGround(any(), hosting: any(named: 'hosting')))
        .thenAnswer((_) async => const []);
  }
}
