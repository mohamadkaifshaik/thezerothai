import '../../../core/storage/app_database.dart';
import '../domain/onboarding_steps.dart';

/// The optional sign-up steps (area, communities) an account has not finished or
/// skipped yet, kept on the device so a restart in the middle of sign-up
/// picks them up again instead of dropping the account on Home.
abstract interface class OnboardingStepStore {
  /// The steps [uid] still has to see (empty when none).
  Future<Set<OnboardingStep>> read(String uid);

  /// Replaces the steps of [uid]; an empty set forgets them.
  Future<void> write(String uid, Set<OnboardingStep> steps);
}

/// Keeps nothing: the default, for tests and for a bloc built without a
/// database. Sign-up then behaves as before (no resume after a restart).
class NoOnboardingStepStore implements OnboardingStepStore {
  const NoOnboardingStepStore();

  @override
  Future<Set<OnboardingStep>> read(String uid) async => const {};

  @override
  Future<void> write(String uid, Set<OnboardingStep> steps) async {}
}

/// Keeps the steps in `AppSettingEntries` under a per-uid key that starts with
/// [kAccountSettingPrefix]: sign-out (`AppDatabase.clearAll`) deletes it, and
/// writes are guarded by the session epoch, so a step finished just before
/// sign-out cannot land after the wipe. 0 RPCs.
class DatabaseOnboardingStepStore implements OnboardingStepStore {
  DatabaseOnboardingStepStore(this._database);

  final AppDatabase _database;

  /// The `AppSettingEntries` key of [uid].
  static String key(String uid) =>
      '${kAccountSettingPrefix}onboarding_steps:$uid';

  @override
  Future<Set<OnboardingStep>> read(String uid) async {
    final raw = await _database.readSetting(key(uid));
    if (raw == null || raw.isEmpty) return const {};
    return {
      for (final name in raw.split(','))
        ?OnboardingStep.values.where((s) => s.name == name).firstOrNull,
    };
  }

  @override
  Future<void> write(String uid, Set<OnboardingStep> steps) async {
    final epoch = _database.sessionEpoch.value;
    if (steps.isEmpty) {
      await _database.deleteSetting(key(uid));
      return;
    }
    final value = [
      for (final s in OnboardingStep.values)
        if (steps.contains(s)) s.name,
    ].join(',');
    await _database.writeAccountSetting(key(uid), value, epoch: epoch);
  }
}
