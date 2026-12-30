import 'package:dzeroth/app/groups_wiring.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late List<String> ran;
  late List<Object> reported;
  setUp(() {
    ran = [];
    reported = [];
  });

  Future<void> resume({
    bool refused = false,
    bool Function()? live,
    Object? createFails,
    Object? joinFails,
  }) => resumeGroupsOnVault(
    live: live ?? () => true,
    deviceRefused: () => refused,
    resumePendingCreate: () async {
      ran.add('create');
      if (createFails != null) throw createFails;
    },
    joinFromWelcomes: () async {
      ran.add('join');
      if (joinFails != null) throw joinFails;
    },
    drainAll: () async => ran.add('drain'),
    report: (e, _) => reported.add(e),
  );

  test('a create left unanswered, the welcomes, then the outbox', () async {
    await resume();
    expect(ran, ['create', 'join', 'drain']);
    expect(reported, isEmpty);
  });

  test(
    'a device the key directory refused asks for no welcomes: the server '
    'answers those with a validation error, reported at every start',
    () async {
      await resume(refused: true);
      expect(ran, ['create', 'drain']);
      expect(reported, isEmpty);
    },
  );

  test('a failed step is reported and holds up none after it', () async {
    final error = StateError('broken');
    await resume(createFails: error);
    expect(ran, ['create', 'join', 'drain']);
    expect(reported, [error]);
  });

  test('offline is not reported', () async {
    await resume(
      createFails: const NetworkException('offline'),
      joinFails: const NetworkException('offline'),
    );
    expect(ran, ['create', 'join', 'drain']);
    expect(reported, isEmpty);
  });

  test('stops at the next step once the session is another', () async {
    await resume(live: () => ran.isEmpty);
    expect(ran, ['create']);
  });
}
