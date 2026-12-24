import 'package:dzeroth/features/lists/data/lists_repository.dart';
import 'package:mocktail/mocktail.dart';

/// A mock [ListsRepository] whose Lists change nowhere else unless the test
/// says so.
class MockLists extends Mock implements ListsRepository {
  MockLists() {
    when(() => headerChanges).thenAnswer((_) => const Stream.empty());
  }
}
