import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dzeroth/core/storage/app_database.dart';
import 'package:dzeroth/features/onboarding/data/onboarding_step_store.dart';
import 'package:dzeroth/features/onboarding/domain/onboarding_steps.dart';

void main() {
  late AppDatabase db;
  late DatabaseOnboardingStepStore store;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    store = DatabaseOnboardingStepStore(db);
  });
  tearDown(() => db.close());

  test('starts empty', () async {
    expect(await store.read('u1'), isEmpty);
  });

  test('keeps the steps per account', () async {
    await store.write('u1', {OnboardingStep.area, OnboardingStep.communities});
    await store.write('u2', {OnboardingStep.area});
    expect(await store.read('u1'), {
      OnboardingStep.area,
      OnboardingStep.communities,
    });
    expect(await store.read('u2'), {OnboardingStep.area});
  });

  test('an empty set forgets the account', () async {
    await store.write('u1', {OnboardingStep.area});
    await store.write('u1', const {});
    expect(await store.read('u1'), isEmpty);
    expect(await db.readSetting(DatabaseOnboardingStepStore.key('u1')), isNull);
  });

  test('a step there is no more (the photo) is ignored', () async {
    await db.writeSetting(DatabaseOnboardingStepStore.key('u1'), 'photo,area');
    expect(await store.read('u1'), {OnboardingStep.area});
  });

  test('sign-out wipes it (an account setting)', () async {
    await store.write('u1', {OnboardingStep.area});
    await db.clearAll();
    expect(await store.read('u1'), isEmpty);
  });
}
