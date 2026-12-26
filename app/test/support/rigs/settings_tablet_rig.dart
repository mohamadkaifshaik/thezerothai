import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/features/rankings/domain/rankings_feature_flag.dart';
import 'package:dzeroth/app/session_wiring.dart' show UnexpectedErrorReporter;
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/router/main_shell.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/theme/text_size_cubit.dart';
import 'package:dzeroth/core/theme/theme_mode_cubit.dart';
import 'package:dzeroth/features/account/data/account_repository.dart';
import 'package:dzeroth/features/settings/presentation/sign_in_methods_screen.dart';
import 'package:dzeroth/features/auth/domain/app_user.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_event.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_state.dart';
import 'package:dzeroth/features/creator_studio/presentation/creator_studio_screen.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/graph/presentation/managed_accounts_screen.dart';
import 'package:dzeroth/features/location/data/location_repository.dart';
import 'package:dzeroth/features/location/presentation/area_picker_screen.dart';
import 'package:dzeroth/features/location/presentation/location_rationale_screen.dart';
import 'package:dzeroth/features/location/presentation/location_settings_screen.dart';
import 'package:dzeroth/features/search/presentation/explore_settings_screen.dart';
import 'package:dzeroth/features/messages/data/messaging_repository.dart';
import 'package:dzeroth/features/messages/domain/e2ee/pipeline/encrypted_messaging.dart';
import 'package:dzeroth/features/messages/domain/e2ee/device/encryption_device.dart';
import 'package:dzeroth/features/messages/domain/messaging_feature_flag.dart';
import 'package:dzeroth/features/messages/presentation/e2ee/encryption_status.dart';
import 'package:dzeroth/features/settings/presentation/encryption_about_screen.dart';
import 'package:dzeroth/features/settings/presentation/encryption_settings_screen.dart';
import 'package:dzeroth/features/settings/presentation/reset_encryption_screen.dart';
import 'package:dzeroth/features/messages/domain/messaging_feature_gate.dart';
import 'package:dzeroth/features/messages/presentation/bloc/messages_badge_cubit.dart';
import 'package:dzeroth/features/notifications/data/notifications_repository.dart';
import 'package:dzeroth/features/notifications/presentation/bloc/unread_badge_cubit.dart';
import 'package:dzeroth/features/notifications/presentation/notification_settings_screen.dart';
import 'package:dzeroth/features/onboarding/data/identity_repository.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/posts/data/drafts_repository.dart';
import 'package:dzeroth/features/posts/data/posts_repository.dart';
import 'package:dzeroth/features/profile/presentation/change_handle_screen.dart';
import 'package:dzeroth/features/settings/data/own_privacy_store.dart';
import 'package:dzeroth/features/settings/domain/settings_categories.dart';
import 'package:dzeroth/features/settings/presentation/bloc/data_usage_cubit.dart';
import 'package:dzeroth/features/settings/presentation/bloc/undo_send_cubit.dart';
import 'package:dzeroth/features/settings/presentation/data_usage_screen.dart';
import 'package:dzeroth/features/settings/presentation/message_settings_screen.dart';
import 'package:dzeroth/features/settings/presentation/settings_screen.dart';
import 'package:dzeroth/features/settings/presentation/settings_up.dart';
import 'package:dzeroth/features/settings/presentation/widgets/settings_choice_row.dart';
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/shared/widgets/primitives/layout/settings_group.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/app_page_bar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import '../fakes/fake_drafts_repository.dart';

class _MockOnboardingBloc extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

class _MockAuthBloc extends MockBloc<AuthEvent, AuthState>
    implements AuthBloc {}

class _MockGraph extends Mock implements GraphRepository {}

class SettingsRigIdentity extends Mock implements IdentityRepository {}

class _MockMessaging extends Mock implements MessagingRepository {}

class _MemoryThemeStore implements ThemeModeStore {
  @override
  Future<String?> read() async => null;

  @override
  Future<void> write(String value) async {}
}

/// Records external links instead of opening them (no platform channel).
class FakeUrlLauncher extends UrlLauncherPlatform {
  final launched = <String>[];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> canLaunch(String url) async => true;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    launched.add(url);
    return true;
  }
}

/// The signed-in user's email (the static Email row).
const kSettingsRigEmail = 'alice@example.com';

/// Every flag a Settings row reads, plus the tablet shell's two: Edit
/// profile and Change handle (`profile_snapshot`), Blocked and Muted
/// (`graph`), Download my data and Delete account (`account_lifecycle`),
/// Scheduled posts (`posts` + `scheduled_posts`) and Protect posts
/// (`private_accounts`).
const kSettingsTabletFlags = <String>{
  'profile_snapshot',
  'graph',
  'account_lifecycle',
  'posts',
  'scheduled_posts',
  'private_accounts',
};

/// The same without the two shell flags (legacy chrome, phone layout).
final kSettingsRowFlags = {...kSettingsTabletFlags};

/// The flag sets the tablet tests run under, by name. One shell since
/// `ui_shell` and `ui_tablet` were retired: the width alone picks the layout.
final kSettingsFlagModes = <String, Set<String>>{
  'tablet layout': kSettingsTabletFlags,
};

/// The stub leaves: an app bar with the Settings up button (as the real
/// AppBar leaves have) and a text field (state checks).
const kStubLeaves = <String>[
  AppRouter.editProfilePath,
  AppRouter.exportDataPath,
  AppRouter.deleteAccountPath,
];

/// The key of a stub leaf's text field.
Key stubLeafField(String path) => Key('field $path');

/// The real `MainShell` in a real `ShellRoute` around the real
/// `SettingsScreen` (with its `?c=` query), the real Blocked / Muted
/// accounts (`ManagedAccountsScreen`, an AppBar leaf) and Change handle (a
/// form-header leaf) over mocks, stub leaves for the rest, and a root-level
/// `/scheduled` stub (full screen, outside the shell, like the app's).
class SettingsTabletRig {
  late GoRouter router;

  /// The (mock) auth bloc, for `verify`.
  late AuthBloc auth;

  /// The (mock) onboarding bloc, for `verify` (flag refreshes).
  late OnboardingBloc onboarding;

  /// The (mock) identity repository: stub `updateProfile` before an R4
  /// save (read receipts, who can message).
  final identityRepository = SettingsRigIdentity();
  final launcher = FakeUrlLauncher();

  /// The location of the top page, query included (a pushed one too).
  Uri get uri => router.state.uri;

  Future<void> pump(
    WidgetTester tester, {
    String location = AppRouter.settingsPath,
    double width = 1024,
    double height = 900,
    Set<String> flags = kSettingsTabletFlags,
    String? email = kSettingsRigEmail,
    double textScale = 1,
    Brightness brightness = Brightness.light,
    TextDirection textDirection = TextDirection.ltr,
    EdgeInsets padding = EdgeInsets.zero,
    MessagingFeatureGate? messagingGate,
    FakeDraftsRepository? drafts,
    OwnPrivacyStore? ownPrivacy,
    TextSizeCubit? textSize,
    DataUsageCubit? dataUsage,
    UndoSendCubit? undoSend,
    NotificationsRepository? notifications,
    PostsRepository? posts,
    LocationRepository? locationRepo,
    AccountRepository? accounts,

    /// Real pages in place of [kStubLeaves] (or one with its own clock), with
    /// what they read.
    Map<String, Widget> leaves = const {},
    List<RepositoryProvider<Object?>> providers = const [],
    List<BlocProvider> blocs = const [],
    identity.Profile? profile,
    List<graph.UserListItem> blocked = const [],
    List<graph.UserListItem> muted = const [],
    Widget? draftsPage,

    /// Encrypted messages (Task 11): all absent by default, which is the app
    /// today (no row, no route body). With a device the Settings rows and the
    /// page read the access rule; a status cubit is built over it.
    EncryptionDevice? encryptionDevice,
    EncryptedMessaging? encryptedMessaging,
  }) async {
    UrlLauncherPlatform.instance = launcher;
    final onboarding = this.onboarding = _MockOnboardingBloc();
    registerFallbackValue(OnboardingState());
    when(() => onboarding.currentUid).thenReturn('u-alice');
    when(() => onboarding.uidOf(any())).thenReturn('u-alice');
    whenListen(
      onboarding,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(
        status: OnboardingStatus.ready,
        enabledFeatures: {...flags, kFeatureRankings},
        profile:
            profile ??
            identity.Profile(
              userId: 'u-alice',
              handle: 'alice',
              displayName: 'Alice A',
            ),
      ),
    );
    auth = _MockAuthBloc();
    whenListen(
      auth,
      const Stream<AuthState>.empty(),
      initialState: AuthState(
        status: AuthStatus.authenticated,
        user: AppUser(
          uid: 'u-alice',
          email: email,
          emailVerified: true,
          isPasswordProvider: true,
        ),
      ),
    );
    final unread = UnreadBadgeCubit(0);
    addTearDown(unread.close);
    final messages = MessagesBadgeCubit();
    addTearDown(messages.close);
    final graphs = _MockGraph();
    for (final (list, people) in [
      (graphs.listBlockedUsers, blocked),
      (graphs.listMutedUsers, muted),
    ]) {
      when(
        () => list(
          pageSize: any(named: 'pageSize'),
          pageToken: any(named: 'pageToken'),
        ),
      ).thenAnswer((_) async => GraphPage(items: people, nextPageToken: ''));
    }
    when(() => graphs.followRequestsUnavailable).thenReturn(false);
    when(() => identityRepository.privateAccountsRefused).thenReturn(false);
    when(() => identityRepository.checkHandleAvailability(any())).thenAnswer(
      (_) async => identity.CheckHandleAvailabilityResponse(available: true),
    );
    final messaging = _MockMessaging();
    if (messagingGate != null) {
      when(() => messaging.gate).thenReturn(messagingGate);
    }

    Widget stubLeaf(String path) => Builder(
      builder: (context) => Scaffold(
        appBar: AppPageBar(
          title: 'leaf $path',
          onBack: () => leaveSettingsLeaf(context, path),
        ),
        body: ListView(children: [TextField(key: stubLeafField(path))]),
      ),
    );

    router = GoRouter(
      initialLocation: location,
      routes: [
        if (draftsPage != null)
          GoRoute(
            path: AppRouter.draftsPath,
            builder: (context, state) => draftsPage,
          ),
        GoRoute(
          path: AppRouter.scheduledPostsPath,
          builder: (context, state) =>
              Scaffold(appBar: AppBar(title: const Text('Scheduled stub'))),
        ),
        GoRoute(
          path: AppRouter.areaPickerPath,
          pageBuilder: (context, state) => AreaPickerPage.of(state),
        ),
        ShellRoute(
          builder: (context, state, child) => MainShell(
            location: state.matchedLocation,
            uri: state.uri,
            child: child,
          ),
          routes: [
            GoRoute(
              path: AppRouter.homePath,
              builder: (context, state) =>
                  const Scaffold(body: Text('home body')),
            ),
            GoRoute(
              path: AppRouter.messagesPath,
              builder: (context, state) =>
                  const Scaffold(body: Text('inbox body')),
            ),
            GoRoute(
              path: AppRouter.settingsPath,
              builder: (context, state) => SettingsScreen(
                categoryId: state.uri.queryParameters[kSettingsCategoryParam],
              ),
            ),
            // The shells the desktop lists beside the categories (only
            // reachable with `shells` on, as in the app).
            GoRoute(
              path: AppRouter.creatorStudioPath,
              builder: (context, state) => const CreatorStudioScreen(),
            ),
            GoRoute(
              path: AppRouter.blockedAccountsPath,
              builder: (context, state) => const BlockedAccountsScreen(),
            ),
            GoRoute(
              path: AppRouter.mutedAccountsPath,
              builder: (context, state) => const MutedAccountsScreen(),
            ),
            GoRoute(
              path: AppRouter.changeHandlePath,
              builder: (context, state) => const ChangeHandleScreen(),
            ),
            for (final path in kStubLeaves)
              GoRoute(
                path: path,
                builder: (context, state) => leaves[path] ?? stubLeaf(path),
              ),
            for (final MapEntry(key: path, value: page) in leaves.entries)
              if (path == AppRouter.accountStatusPath ||
                  path.startsWith(AppRouter.moderationPath))
                GoRoute(path: path, builder: (_, _) => page),
            GoRoute(
              path: AppRouter.signInMethodsPath,
              builder: (context, state) => const SignInMethodsScreen(),
            ),
            // R4: the real leaves.
            GoRoute(
              path: AppRouter.notificationSettingsPath,
              builder: (context, state) => const NotificationSettingsScreen(),
            ),
            GoRoute(
              path: AppRouter.messageSettingsPath,
              builder: (context, state) => const MessageSettingsScreen(),
            ),
            GoRoute(
              path: AppRouter.encryptionSettingsPath,
              builder: (context, state) =>
                  leaves[AppRouter.encryptionSettingsPath] ??
                  const EncryptionSettingsScreen(),
            ),
            GoRoute(
              path: AppRouter.resetEncryptionPath,
              builder: (context, state) => const ResetEncryptionScreen(),
            ),
            GoRoute(
              path: AppRouter.encryptionAboutPath,
              builder: (context, state) => const EncryptionAboutScreen(),
            ),
            GoRoute(
              path: AppRouter.dataUsagePath,
              builder: (context, state) => const DataUsageScreen(),
            ),
            GoRoute(
              path: AppRouter.locationSettingsPath,
              builder: (context, state) => const LocationSettingsScreen(),
            ),
            GoRoute(
              path: AppRouter.locationConsentPath,
              builder: (context, state) => const LocationRationaleScreen(),
            ),
            GoRoute(
              path: AppRouter.exploreSettingsPath,
              builder: (context, state) => const ExploreSettingsScreen(),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);

    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, height);
    addTearDown(tester.view.reset);
    EncryptionStatusCubit? encryptionStatus;
    if (encryptionDevice != null) {
      encryptionStatus = EncryptionStatusCubit(
        device: encryptionDevice,
        messaging: encryptedMessaging,
        flagOn: () => flags.contains(kFeatureE2eeDm),
      );
      addTearDown(encryptionStatus.close);
    }
    Widget app = MultiBlocProvider(
      providers: [
        if (encryptionStatus != null)
          BlocProvider<EncryptionStatusCubit>.value(value: encryptionStatus),
        BlocProvider<OnboardingBloc>.value(value: onboarding),
        BlocProvider<AuthBloc>.value(value: auth),
        BlocProvider<UnreadBadgeCubit>.value(value: unread),
        BlocProvider<MessagesBadgeCubit>.value(value: messages),
        BlocProvider<ThemeModeCubit>(
          create: (_) => ThemeModeCubit(_MemoryThemeStore()),
        ),
        if (textSize != null)
          BlocProvider<TextSizeCubit>.value(value: textSize),
        if (dataUsage != null)
          BlocProvider<DataUsageCubit>.value(value: dataUsage),
        if (undoSend != null)
          BlocProvider<UndoSendCubit>.value(value: undoSend),
        ...blocs,
      ],
      child: MultiRepositoryProvider(
        providers: [
          RepositoryProvider<GraphRepository>.value(value: graphs),
          RepositoryProvider<IdentityRepository>.value(
            value: identityRepository,
          ),
          RepositoryProvider<UnexpectedErrorReporter>.value(value: (_, _) {}),
          if (encryptionDevice != null)
            RepositoryProvider<EncryptionDevice>.value(value: encryptionDevice),
          if (encryptionDevice != null)
            RepositoryProvider<EncryptedMessaging?>.value(
              value: encryptedMessaging,
            ),
          // The device's unsent posts (the Unsent posts row, and sign-out's
          // drafts question); none without it.
          if (drafts != null)
            RepositoryProvider<DraftsRepository>.value(value: drafts),
          if (ownPrivacy != null)
            RepositoryProvider<OwnPrivacyStore>.value(value: ownPrivacy),
          if (notifications != null)
            RepositoryProvider<NotificationsRepository>.value(
              value: notifications,
            ),
          if (posts != null)
            RepositoryProvider<PostsRepository>.value(value: posts),
          if (locationRepo != null)
            RepositoryProvider<LocationRepository>.value(value: locationRepo),
          if (accounts != null)
            RepositoryProvider<AccountRepository>.value(value: accounts),
          ...providers,
        ],
        child: MaterialApp.router(
          theme: buildAppTheme(brightness: brightness),
          routerConfig: router,
          builder: (context, child) => Directionality(
            textDirection: textDirection,
            child: MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(textScale),
                padding: padding,
                viewPadding: padding,
              ),
              // The app root's text size (F7): a no-op without a cubit.
              child: AppTextSizeScope(child: child!),
            ),
          ),
        ),
      ),
    );
    if (messagingGate != null) {
      app = RepositoryProvider<MessagingRepository>.value(
        value: messaging,
        child: app,
      );
    }
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();
  }

  /// Resizes the window and settles.
  Future<void> resize(
    WidgetTester tester,
    double width, [
    double? height,
  ]) async {
    tester.view.physicalSize = Size(
      width,
      height ?? tester.view.physicalSize.height,
    );
    await tester.pumpAndSettle();
  }
}

/// The band B list pane (the shell's categories), or nothing.
Finder findCategoriesPane() => find.byType(SettingsCategoriesPane);

/// [finder] inside the list pane.
Finder inCategoriesPane(Finder finder) =>
    find.descendant(of: findCategoriesPane(), matching: finder);

/// [finder] inside the route child of `/settings` (the page, or band B's
/// detail), not in the list pane.
Finder inSettingsPage(Finder finder) =>
    find.descendant(of: find.byType(SettingsScreen), matching: finder);

/// The row titles under [scope], in order: the plain rows and the rows with
/// inline choices (Appearance, Text size).
List<String> settingsRowTitles(WidgetTester tester, Finder scope) => [
  for (final row in tester.widgetList(
    find.descendant(
      of: scope,
      matching: find.byWidgetPredicate(
        (w) =>
            w is SettingsRow || w is SettingsPaneRow || w is SettingsChoiceRow,
      ),
    ),
  ))
    switch (row) {
      SettingsRow(:final title) ||
      SettingsPaneRow(:final title) ||
      SettingsChoiceRow(:final title) => title,
      _ => throw StateError('$row'),
    },
];

/// The title of the selected row of the categories pane (band B and the
/// desktop master), or null.
String? selectedInCategoriesPane(WidgetTester tester) {
  for (final row in tester.widgetList<SettingsPaneRow>(
    inCategoriesPane(find.byType(SettingsPaneRow)),
  )) {
    if (row.selected) return row.title;
  }
  return null;
}
