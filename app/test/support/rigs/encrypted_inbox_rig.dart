import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/app/session_wiring.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/vault/vault_status.dart';
import 'package:dzeroth/core/widgets/shell/shell_fab.dart';
import 'package:dzeroth/features/messages/data/messaging_repository.dart';
import 'package:dzeroth/features/messages/data/messaging_store.dart';
import 'package:dzeroth/features/messages/domain/e2ee/pipeline/encrypted_messaging.dart';
import 'package:dzeroth/features/messages/domain/e2ee/device/encryption_device.dart';
import 'package:dzeroth/features/messages/domain/messaging_feature_flag.dart';
import 'package:dzeroth/features/messages/presentation/conversations_screen.dart';
import 'package:dzeroth/features/messages/presentation/e2ee/encryption_status.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../fakes/fake_encrypted_messaging.dart';
import '../fakes/fake_encryption_device.dart';
import 'messaging_shell_rig.dart';

class MockInboxRepository extends Mock implements MessagingRepository {}

class _MockOnboardingBloc extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

/// The inbox screen over a mocked repository, with the encryption objects of
/// the tree under the test's control: [withDevice] / [withPort] /
/// [withStatusCubit] leave one out (a tree without the wiring).
class EncryptedInboxRig {
  EncryptedInboxRig({
    this.flag = E2eeFlag.on,
    bool vault = true,
    VaultStatus vaultStatus = VaultStatus.ready,
    bool historyLost = false,
    this.withDevice = true,
    this.withPort = true,
    this.withStatusCubit = true,
    FakeEncryptedMessaging? port,
    this.extraFeatures = const {},
    this.signedInAs,
  }) : port = port ?? FakeEncryptedMessaging(),
       device = FakeEncryptionDevice(
         status: vaultStatus,
         vaultKnown: vault,
         flag: flag,
         historyLostThisOpen: historyLost,
       ),
       repo = MockInboxRepository(),
       onboarding = _MockOnboardingBloc(),
       shell = MessagingShellRig() {
    when(() => repo.rateLimitedFor()).thenReturn(null);
    when(() => repo.conversationsChanged)
        .thenAnswer((_) => const Stream<void>.empty());
    when(() => repo.cachedConversations(any()))
        .thenAnswer((_) async => const ConversationsSnapshot());
    when(() => repo.refreshConversations(any())).thenAnswer(
      (_) async => const ConversationsResult(ConversationsSnapshot()),
    );
    if (signedInAs case final uid?) {
      registerFallbackValue(OnboardingState());
      when(() => onboarding.currentUid).thenReturn(uid);
      when(() => onboarding.uidOf(any())).thenAnswer((_) => stateUid);
      when(() => onboarding.flagsGeneration).thenReturn(0);
    }
  }

  /// With [signedInAs] set, the onboarding states are `ready` (the flag set
  /// is known) and belong to [stateUid] (default: the signed-in user), as the
  /// real bloc reports them. Null: today's states (status `unknown`, no uid).
  final String? signedInAs;

  /// The user the onboarding states belong to ([OnboardingBloc.uidOf]).
  late String? stateUid = signedInAs;

  /// Builds the claim's GetMe refresher in [open], once the bloc's stream is
  /// stubbed (it listens to it); null: none in the tree.
  ResumeFlagsRefresh Function(OnboardingBloc bloc)? flagsRefreshFactory;

  /// The refresher [open] built and provided, if any.
  ResumeFlagsRefresh? flagsRefresh;

  OnboardingState _state() => OnboardingState(
    status: signedInAs == null
        ? OnboardingStatus.unknown
        : OnboardingStatus.ready,
    enabledFeatures: features,
  );

  /// `unknown` and `off` both leave `e2ee_dm` out of `enabled_features`.
  final E2eeFlag flag;
  final bool withDevice;
  final bool withPort;
  final bool withStatusCubit;

  /// More `enabled_features` entries (for example `claim_live`).
  final Set<String> extraFeatures;
  final FakeEncryptedMessaging port;
  final FakeEncryptionDevice device;
  final MockInboxRepository repo;
  final OnboardingBloc onboarding;
  final MessagingShellRig shell;

  /// Every error handed to the unexpected-error reporter.
  final List<Object> reported = [];

  /// Every location the inbox pushed that this rig knows.
  final List<String> pushed = [];

  EncryptionStatusCubit? statusCubit;

  late bool _flagOn = flag == E2eeFlag.on;
  final StreamController<OnboardingState> _flagChanges =
      // Sync: a flag flip reaches the tree before the next frame is built.
      StreamController<OnboardingState>.broadcast(sync: true);

  Set<String> get features => {
    'messaging',
    if (_flagOn) kFeatureE2eeDm,
    ...extraFeatures,
  };

  /// Flips `e2ee_dm` in `enabled_features` while the screen is open.
  void setFlagOn(bool on) {
    _flagOn = on;
    _flagChanges.add(_state());
  }

  static ConversationsSnapshot snap(
    List<pb.Conversation> rows, {
    bool more = false,
  }) => ConversationsSnapshot(
    conversations: rows,
    sinceToken: 's',
    olderPageToken: more ? 'older' : '',
  );

  /// One folder: [cached] on disk, [network] after the refresh.
  void stub({
    List<pb.Conversation>? cached,
    List<pb.Conversation>? network,
    Folder folder = Folder.FOLDER_INBOX,
    bool more = false,
  }) {
    when(() => repo.cachedConversations(folder)).thenAnswer(
      (_) async =>
          cached == null ? const ConversationsSnapshot() : snap(cached),
    );
    when(() => repo.refreshConversations(folder)).thenAnswer(
      (_) async =>
          ConversationsResult(snap(network ?? cached ?? const [], more: more)),
    );
  }

  Future<void> open(
    WidgetTester tester, {
    Folder folder = Folder.FOLDER_INBOX,
    Size size = const Size(400, 800),
    double textScale = 1,
    TextDirection textDirection = TextDirection.ltr,
    bool settle = true,
    Widget? body,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    whenListen(onboarding, _flagChanges.stream, initialState: _state());
    addTearDown(_flagChanges.close);
    final status = statusCubit = withStatusCubit && withDevice
        ? EncryptionStatusCubit(
            device: device,
            messaging: withPort ? port : null,
            flagOn: () => features.contains(kFeatureE2eeDm),
          )
        : null;
    if (status != null) addTearDown(status.close);
    // After whenListen: the refresher listens to the stubbed stream.
    final refresh = flagsRefresh = flagsRefreshFactory?.call(onboarding);
    if (refresh != null) addTearDown(refresh.dispose);
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => body == null
              ? ShellFabHost(
                  child: ConversationsScreen(
                    folder: folder,
                    onNewMessage: () {},
                  ),
                )
              : Scaffold(body: body),
        ),
        GoRoute(
          path: '/messages',
          builder: (context, state) => const Scaffold(body: Text('inbox page')),
        ),
        GoRoute(
          path: '/messages/requests',
          builder: (context, state) => const Scaffold(body: Text('requests')),
        ),
        GoRoute(
          path: AppRouter.encryptionSettingsPath,
          builder: (context, state) {
            pushed.add(state.uri.path);
            return const Scaffold(body: Text('encryption settings'));
          },
        ),
        GoRoute(
          path: AppRouter.encryptionAboutPath,
          builder: (context, state) {
            pushed.add(state.uri.path);
            return const Scaffold(body: Text('encryption about'));
          },
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<MessagingRepository>.value(value: repo),
          RepositoryProvider<UnexpectedErrorReporter>.value(
            value: (error, _) => reported.add(error),
          ),
          if (withDevice)
            RepositoryProvider<EncryptionDevice>.value(value: device),
          if (withPort)
            RepositoryProvider<EncryptedMessaging?>.value(value: port),
          if (flagsRefresh case final refresh?)
            RepositoryProvider<ResumeFlagsRefresh>.value(value: refresh),
        ],
        child: MultiBlocProvider(
          providers: [
            BlocProvider<OnboardingBloc>.value(value: onboarding),
            ...shell.providers,
            if (status != null)
              BlocProvider<EncryptionStatusCubit>.value(value: status),
          ],
          child: MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: TextScaler.linear(textScale),
            ),
            child: Directionality(
              textDirection: textDirection,
              child: MaterialApp.router(
                theme: appLightTheme,
                routerConfig: router,
              ),
            ),
          ),
        ),
      ),
    );
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
    }
  }
}
