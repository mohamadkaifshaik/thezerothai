import 'package:dzeroth/app/groups_wiring.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Graph extends Mock implements GraphRepository {}

void main() {
  late _Graph repo;
  late Map<String, graph.Relationship> cache;
  setUp(() {
    repo = _Graph();
    cache = {'a': graph.Relationship(userId: 'a')};
    when(() => repo.cached(any()))
        .thenAnswer((i) => cache[i.positionalArguments.single]);
  });

  test('with no call, only those the session knows', () async {
    expect(await knownNotBlocked(repo, {'a', 'b'}, ask: false), {'a'});
    verifyNever(() => repo.relationshipsFor(any()));
  });

  test('asked: not the blocked, and not one the server left out, whom the '
      'repository answers as a stranger', () async {
    when(() => repo.relationshipsFor(any())).thenAnswer((_) async {
      cache['b'] = graph.Relationship(userId: 'b', blocking: true);
      cache['c'] = graph.Relationship(userId: 'c');
      return {'d': graph.Relationship(userId: 'd')};
    });
    expect(await knownNotBlocked(repo, {'a', 'b', 'c', 'd'}, ask: true), {
      'a',
      'c',
    });
  });
}
