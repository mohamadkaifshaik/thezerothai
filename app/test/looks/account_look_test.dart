import 'package:drift/native.dart';
import 'package:dzeroth/core/storage/session_epoch.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/storage/app_database.dart';
import 'package:dzeroth/features/account/data/account_repository.dart';
import 'package:dzeroth/features/account/presentation/data_export_screen.dart';
import 'package:dzeroth/features/account/presentation/delete_account_screen.dart';
import 'package:dzeroth/features/auth/data/auth_repository.dart';
import 'package:dzeroth/features/beacons/data/beacons_repository.dart';
import 'package:dzeroth/features/notifications/data/push_opt_in_store.dart';
import 'package:dzeroth/features/posts/data/drafts_repository.dart';
import 'package:dzeroth/features/premium/presentation/bloc/subscription_cubit.dart';
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:fixnum/fixnum.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../support/fakes/fake_drafts_repository.dart';
import '../support/fakes/fake_push_opt_in_store.dart';
import '../support/fakes/free_upsell_repository.dart';
import '../support/helpers/screen_golden.dart';
import '../support/helpers/screen_looks.dart';
import '../support/rigs/settings_tablet_rig.dart';

// How the account's own pages look: Export data and Delete account.

class _Accounts extends Mock implements AccountRepository {}

class _Auth extends Mock implements AuthRepository {}

class _Plans extends Mock implements BeaconsRepository {}

void main() {
  setUpAll(loadScreenFonts);

  Future<void> open(
    WidgetTester tester,
    ScreenLook look, {
    required String location,
    bool profile = true,
  }) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final auth = _Auth();
    when(() => auth.reauthUsesPassword).thenReturn(false);
    when(() => auth.linkedSignInProviders).thenReturn(['google.com']);
    final plans = _Plans();
    when(() => plans.listHosted(any()))
        .thenAnswer((_) async => const HostedPlans(views: [], hosted: 9));
    final subscription = SubscriptionCubit(
      repository: FreeUpsellRepository(),
      sessionEpoch: SessionEpoch(),
    );
    addTearDown(subscription.close);
    await SettingsTabletRig().pump(
      tester,
      location: location,
      width: look.width,
      height: look.height,
      brightness: look.brightness,
      textScale: look.textScale,
      flags: {...kSettingsTabletFlags, 'beacons', 'export_zip'},
      accounts: _Accounts(),
      profile: profile
          ? identity.Profile(
              userId: 'u-alice',
              handle: 'ira',
              displayName: 'Ira Menon',
              postsCount: Int64(128),
            )
          : identity.Profile(),
      leaves: {
        AppRouter.exportDataPath: const DataExportScreen(),
        AppRouter.deleteAccountPath: BlocProvider<SubscriptionCubit>.value(
          value: subscription,
          child: const DeleteAccountScreen(),
        ),
      },
      providers: [
        RepositoryProvider<AuthRepository>.value(value: auth),
        RepositoryProvider<AppDatabase>.value(value: db),
        RepositoryProvider<PushOptInStore>.value(value: FakePushOptInStore()),
        RepositoryProvider<DraftsRepository>.value(
          value: FakeDraftsRepository(),
        ),
        RepositoryProvider<BeaconsRepository>.value(value: plans),
      ],
    );
  }

  pictureScreen(
    'account_export',
    (tester, look) => open(tester, look, location: AppRouter.exportDataPath),
    looks: [...kScreenLooks, kPhoneLargeText],
  );
  pictureScreen('account_delete', (tester, look) async {
    await open(tester, look, location: AppRouter.deleteAccountPath);
    final handle = find.byKey(const ValueKey('delete-account-handle'));
    await tester.ensureVisible(handle);
    await tester.enterText(handle, 'ira');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.drag(
      find.byType(SingleChildScrollView).last,
      const Offset(0, 2000),
    );
    await tester.pumpAndSettle();
  }, looks: [...kScreenLooks, kPhoneLargeText]);
  pictureScreen(
    'account_delete_setup',
    (tester, look) => open(
      tester,
      look,
      location: AppRouter.deleteAccountPath,
      profile: false,
    ),
    looks: [kPhoneLight, kPhoneDark, kTabletLight, kPhoneLargeText],
  );
}
