import 'dart:async';

import 'package:connectrpc/connect.dart' as connect;
import 'package:dzeroth/core/feature_flags/service_feature_gate.dart';
import 'package:dzeroth/core/network/api_client.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/creator_insights/data/creator_insights_repository.dart';
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as pb;
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fixtures/creator_insights_fixtures.dart';
import '../../../support/fakes/fake_transport.dart';

void main() {
  test('sends the window; with the flag off sends nothing', () async {
    final requests = <pb.GetCreatorInsightsRequest>[];
    final transport = FakeTransport((procedure, input) async {
      requests.add(input as pb.GetCreatorInsightsRequest);
      return insightsResponse(days: 7);
    });
    var on = true;
    final repo = CreatorInsightsRepository(
      apiClient: ApiClient.withTransport(transport),
      gate: ServiceFeatureGate(isEnabled: () => on),
    );

    final r = await repo.load(windowDays: 7);
    expect(r.windowDays, 7);
    expect(requests.single.windowDays, 7);
    expect(transport.calledProcedures.single, endsWith('/GetCreatorInsights'));

    on = false;
    await expectLater(repo.load(), throwsA(isA<FeatureDisabledException>()));
    expect(transport.calledProcedures, hasLength(1));
  });

  test(
    'a manual refresh sends x-dz-refresh: 1; a plain load sends none',
    () async {
      final transport = FakeTransport(
        (procedure, input) async => insightsResponse(days: 7),
      );
      final repo = CreatorInsightsRepository(
        apiClient: ApiClient.withTransport(transport),
        gate: ServiceFeatureGate(isEnabled: () => true),
      );

      await repo.load(windowDays: 7);
      await repo.load(windowDays: 7, refresh: true);

      final plain = transport.calledOptions[0]?.headers;
      final refresh = transport.calledOptions[1]?.headers;
      expect(plain?[CreatorInsightsRepository.refreshHeader], isNull);
      expect(refresh?[CreatorInsightsRepository.refreshHeader], '1');
    },
  );

  bool abortedIn(FakeAsync async, connect.AbortSignal signal) {
    var aborted = false;
    signal.future.then<void>((_) => aborted = true);
    async.flushMicrotasks();
    return aborted;
  }

  test('a call that never answers fails as NetworkException at the deadline '
      'and is cancelled', () {
    fakeAsync((async) {
      final transport = FakeTransport(
        (procedure, input) => Completer<Object>().future,
      );
      final repo = CreatorInsightsRepository(
        apiClient: ApiClient.withTransport(transport),
        gate: ServiceFeatureGate(isEnabled: () => true),
      );
      Object? error;
      repo
          .load(windowDays: 7)
          .then<void>((_) {}, onError: (Object e) => error = e);
      async.flushMicrotasks();
      final signal = transport.calledOptions.single!.signal!;

      async.elapse(kInsightsRequestTimeout - const Duration(seconds: 1));
      expect(error, isNull);
      expect(abortedIn(async, signal), isFalse);

      async.elapse(const Duration(seconds: 2));
      expect(error, isA<NetworkException>());
      expect(abortedIn(async, signal), isTrue);
    });
  });

  test(
    'an answer inside the deadline is returned and nothing is cancelled',
    () {
      fakeAsync((async) {
        final transport = FakeTransport((procedure, input) async {
          await Future<void>.delayed(const Duration(seconds: 5));
          return insightsResponse(days: 7);
        });
        final repo = CreatorInsightsRepository(
          apiClient: ApiClient.withTransport(transport),
          gate: ServiceFeatureGate(isEnabled: () => true),
        );
        pb.GetCreatorInsightsResponse? answer;
        repo.load(windowDays: 7).then((r) => answer = r);
        async.elapse(const Duration(seconds: 6));
        expect(answer?.windowDays, 7);
        async.elapse(kInsightsRequestTimeout);
        expect(
          abortedIn(async, transport.calledOptions.single!.signal!),
          isFalse,
        );
      });
    },
  );
}
