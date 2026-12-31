import 'dart:async';

import 'package:dzeroth/app/groups_wiring.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:fake_async/fake_async.dart';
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

  group('the blocked', () {
    setUp(() {
      cache['b'] = graph.Relationship(userId: 'b', blocking: true);
    });

    test('with no call, only those the session knows', () async {
      expect(await knownBlocked(repo, {'a', 'b', 'c'}, ask: false), {'b'});
      verifyNever(() => repo.relationshipsFor(any()));
    });

    test('asked, those the server names too', () async {
      when(() => repo.relationshipsFor(any())).thenAnswer((_) async {
        cache['c'] = graph.Relationship(userId: 'c', blocking: true);
        return const {};
      });
      expect(await knownBlocked(repo, {'a', 'b', 'c'}, ask: true), {'b', 'c'});
    });

    test('without a network, what the session knows', () async {
      when(() => repo.relationshipsFor(any()))
          .thenAnswer((_) async => throw const NetworkException('offline'));
      expect(await knownBlocked(repo, {'a', 'b'}, ask: true), {'b'});
    });

    test('a call that hangs holds nothing up for long', () {
      fakeAsync((async) {
        when(() => repo.relationshipsFor(any())).thenAnswer(
          (_) => Completer<Map<String, graph.Relationship>>().future,
        );
        Set<String>? answer;
        unawaited(
          knownBlocked(repo, {'a', 'b'}, ask: true).then((a) => answer = a),
        );
        async.elapse(kKnownBlockedWait);
        expect(answer, {'b'});
      });
    });
  });
}
