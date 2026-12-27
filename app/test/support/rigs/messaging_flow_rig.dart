import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:drift/native.dart';
import 'package:fixnum/fixnum.dart' show Int64;
import 'package:dzeroth/features/rankings/domain/rankings_feature_flag.dart';
import 'package:dzeroth/app/session_wiring.dart';
import 'package:dzeroth/core/feature_flags/service_feature_gate.dart';
import 'package:dzeroth/core/network/api_client.dart';
import 'package:dzeroth/core/network/rate_limit_hold.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/storage/app_database.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/theme/theme_mode_cubit.dart';
import 'package:dzeroth/features/auth/domain/app_user.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_event.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_state.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/messages/data/messaging_repository.dart';
import 'package:dzeroth/features/messages/data/messaging_store.dart';
import 'package:dzeroth/features/messages/domain/e2ee/pipeline/encrypted_messaging.dart';
import 'package:dzeroth/features/messages/domain/e2ee/device/encryption_device.dart';
import 'package:dzeroth/features/messages/domain/chat_settings.dart';
import 'package:dzeroth/features/messages/domain/messaging_feature_gate.dart';
import 'package:dzeroth/features/messages/presentation/bloc/conversations_session.dart';
import 'package:dzeroth/features/moderation/data/moderation_repository.dart';
import 'package:dzeroth/features/notifications/presentation/bloc/unread_badge_cubit.dart';
import 'package:dzeroth/features/onboarding/data/identity_repository.dart';
import 'package:dzeroth/features/timeline/data/timeline_repository.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.connect.spec.dart';
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.connect.spec.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import 'package:dzeroth/gen/dzeroth/moderation/v1/moderation.connect.spec.dart';
import 'package:dzeroth/gen/dzeroth/moderation/v1/moderation.pb.dart'
    as moderation;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as ts;

import '../fakes/fake_transport.dart';
import '../fixtures/messaging_fixtures.dart';
import 'messaging_shell_rig.dart';
import '../fixtures/thread_test_support.dart';

class _MockAuthBloc extends MockBloc<AuthEvent, AuthState>
    implements AuthBloc {}

class _MockOnboardingBloc extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

class _MockIdentity extends Mock implements IdentityRepository {}

class _MockTimeline extends Mock implements TimelineRepository {}

class _NoThemeStore implements ThemeModeStore {
  @override
  Future<String?> read() async => null;

  @override
  Future<void> write(String value) async {}
}

/// A tiny in-memory messaging server behind a [FakeTransport] handler: it
/// keeps conversations and messages, answers the six messaging RPCs plus
/// graph `Block` and moderation `ReportContent`, and records what the client
/// sent. It is stateful (Accept moves a request to the Inbox, Send appends a
/// message), so a whole cross-screen flow can run through the real
/// repositories, store and cubits with only the wire faked.
class FakeMessagingServer {
  FakeMessagingServer({Iterable<pb.Conversation> conversations = const []}) {
    for (final c in conversations) {
      this.conversations[c.id] = c.deepCopy();
    }
  }

  final Map<String, pb.Conversation> conversations = {};

  /// Per conversation, newest first.
  final Map<String, List<pb.Message>> messages = {};

  /// Every procedure the client called, in order.
  final List<String> calls = [];

  /// The folder of every `ListConversations`, in order.
  final List<Folder> listFolders = [];

  /// The conversation of every `ListMessages`, in order.
  final List<String> listedThreads = [];
  final List<pb.SendMessageRequest> sends = [];
  final List<pb.UpdateChatSettingsRequest> settingChanges = [];

  /// Holds the answers to `UpdateChatSettings` until it completes.
  Completer<void>? settingsGate;
  final List<graph.BlockRequest> blocks = [];

  /// The people the caller follows.
  final List<common.AuthorSnapshot> following = [
    common.AuthorSnapshot(
      userId: 'u-sam',
      handle: 'sam',
      displayName: 'Sam Rivera',
    ),
  ];

  /// What the caller shares with people.
  final List<graph.CommonGround> commonGround = [];
  final List<moderation.ReportContentRequest> reports = [];

  /// The person a first message to a user id opens a conversation with.
  final Map<String, common.AuthorSnapshot> draftPeers = {
    'u-sam': common.AuthorSnapshot(
      userId: 'u-sam',
      handle: 'sam',
      displayName: 'Sam Rivera',
    ),
  };

  /// What `ListMessageSuggestions` answers.
  final List<pb.MessageSuggestion> suggestions = [];

  /// A procedure to fail with (once), e.g. to script an error.
  final Map<String, Object> failures = {};

  /// While set, `ListMessages` waits for it before answering (a response in
  /// flight, e.g. at sign-out).
  Completer<void>? listMessagesGate;

  int count(String procedure) => calls.where((c) => c == procedure).length;

  /// The `ListMessages` calls made so far (the polls and the opens).
  int get messageListCalls => count('/${MessagingService.name}/ListMessages');

  int _nextMessage = 1000;

  Future<Object> handle(String procedure, Object input) async {
    calls.add(procedure);
    final failure = failures.remove(procedure);
    if (failure != null) throw failure;
    if (procedure == '/${MessagingService.name}/ListConversations') {
      final request = input as pb.ListConversationsRequest;
      listFolders.add(request.folder);
      final rows =
          conversations.values
              .where(
                (c) => request.folder == Folder.FOLDER_ARCHIVED
                    ? c.settings.archived
                    : c.folder == request.folder,
              )
              .toList()
            ..sort(
              (a, b) =>
                  b.updatedAt.toDateTime().compareTo(a.updatedAt.toDateTime()),
            );
      return pb.ListConversationsResponse(
        conversations: rows,
        sinceToken: request.folder == Folder.FOLDER_ARCHIVED
            ? ''
            : 'since-${request.folder.value}',
        archivedCount: Int64(
          conversations.values.where((c) => c.settings.archived).length,
        ),
        requestCount: Int64(
          conversations.values
              .where((c) => c.folder == Folder.FOLDER_REQUESTS)
              .length,
        ),
      );
    }
    if (procedure == '/${MessagingService.name}/ListMessages') {
      final request = input as pb.ListMessagesRequest;
      listedThreads.add(request.conversationId);
      await listMessagesGate?.future;
      return pb.ListMessagesResponse(
        messages: messages[request.conversationId] ?? const [],
        conversation: conversations[request.conversationId],
        sinceToken: 'since-thread',
      );
    }
    if (procedure == '/${MessagingService.name}/SendMessage') {
      final request = input as pb.SendMessageRequest;
      sends.add(request);
      var id = request.conversationId;
      if (id.isEmpty && request.recipientUserId.isNotEmpty) {
        // A first message from the draft thread: the server opens the 1:1
        // conversation with that person (one per person).
        final existing = conversations.values
            .where((c) => c.peer.userId == request.recipientUserId)
            .firstOrNull;
        id = existing?.id ?? hexId(0xd00 + conversations.length);
        conversations[id] ??= pb.Conversation(
          id: id,
          kind: ConversationKind.CONVERSATION_KIND_DIRECT,
          peer:
              draftPeers[request.recipientUserId] ??
              common.AuthorSnapshot(userId: request.recipientUserId),
          state: ConversationState.CONVERSATION_STATE_REQUEST,
          folder: Folder.FOLDER_INBOX,
          canReply: true,
          updatedAt: ts.Timestamp.fromDateTime(DateTime.now().toUtc()),
        );
      }
      final message = pb.Message(
        id: hexId(_nextMessage++),
        conversationId: id,
        fromSelf: true,
        text: request.text,
        state: MessageState.MESSAGE_STATE_VISIBLE,
        createdAt: ts.Timestamp.fromDateTime(DateTime.now().toUtc()),
      );
      (messages[id] ??= []).insert(0, message);
      return pb.SendMessageResponse(
        message: message,
        conversation: conversations[id],
      );
    }
    if (procedure == '/${MessagingService.name}/MarkConversationRead') {
      final request = input as pb.MarkConversationReadRequest;
      conversations[request.conversationId]?.unreadCount = Int64.ZERO;
      return pb.MarkConversationReadResponse();
    }
    if (procedure == '/${MessagingService.name}/UpdateChatSettings') {
      final request = input as pb.UpdateChatSettingsRequest;
      settingChanges.add(request);
      await settingsGate?.future;
      final c = conversations[request.conversationId]!;
      c.settings = ChatSettingsChange(
        pinned: request.hasPinned() ? request.pinned : null,
        archived: request.hasArchived() ? request.archived : null,
        mute: request.hasMute() ? request.mute : null,
      ).applied(c.settings);
      if (request.mute == ChatMute.CHAT_MUTE_8_HOURS) {
        c.settings.mutedUntil = ts.Timestamp.fromDateTime(
          DateTime.now().toUtc().add(const Duration(hours: 8)),
        );
      }
      return pb.UpdateChatSettingsResponse(settings: c.settings);
    }
    if (procedure == '/${MessagingService.name}/AcceptMessageRequest') {
      final request = input as pb.AcceptMessageRequestRequest;
      conversations[request.conversationId]
        ?..state = ConversationState.CONVERSATION_STATE_ACCEPTED
        ..folder = Folder.FOLDER_INBOX
        ..canReply = true;
      return pb.AcceptMessageRequestResponse();
    }
    if (procedure == '/${MessagingService.name}/DeleteConversation') {
      final request = input as pb.DeleteConversationRequest;
      conversations.remove(request.conversationId);
      messages.remove(request.conversationId);
      return pb.DeleteConversationResponse();
    }
    if (procedure == '/${MessagingService.name}/ListMessageSuggestions') {
      return pb.ListMessageSuggestionsResponse(suggestions: suggestions);
    }
    if (procedure == '/${GraphService.name}/ListFollowing') {
      // The caller follows Sam only.
      return graph.ListFollowingResponse(
        users: [for (final p in following) graph.UserListItem(user: p)],
      );
    }
    if (procedure == '/${GraphService.name}/SearchFollowing') {
      final query = (input as graph.SearchFollowingRequest).query.toLowerCase();
      return graph.SearchFollowingResponse(
        users: [
          for (final p in following)
            if (p.displayName.toLowerCase().contains(query) ||
                p.handle.contains(query))
              graph.UserListItem(user: p),
        ],
      );
    }
    if (procedure == '/${GraphService.name}/ListCommonGround') {
      final ids = (input as graph.ListCommonGroundRequest).userIds;
      return graph.ListCommonGroundResponse(
        people: commonGround.where((c) => ids.contains(c.userId)),
      );
    }
    if (procedure == '/${GraphService.name}/Block') {
      final request = input as graph.BlockRequest;
      blocks.add(request);
      for (final c in conversations.values) {
        if (c.peer.userId == request.userId) c.canReply = false;
      }
      return graph.BlockResponse(
        relationship: graph.Relationship(
          userId: request.userId,
          blocking: true,
        ),
      );
    }
    if (procedure == '/${ModerationService.name}/ReportContent') {
      reports.add(input as moderation.ReportContentRequest);
      return moderation.ReportContentResponse(
        reportId: 'r${reports.length}',
        alreadyReported: false,
      );
    }
    throw StateError('FakeMessagingServer: unexpected $procedure');
  }
}

/// The whole messaging client over one fake server: the real [AppRouter], the
/// real [MessagingRepository], [GraphRepository] and [ModerationRepository]
/// (one in-memory drift database, one [FakeTransport]), with only the auth
/// and onboarding blocs mocked. It is the rig of the cross-screen
/// flows; per-screen tests use mocked repositories instead.
///
/// Create it inside a test or `setUp` (it registers its own teardown).
class MessagingFlowRig {
  MessagingFlowRig({
    required this.server,
    Set<String> flags = const {'messaging', 'graph', 'reports'},
    this.signedIn = true,
  }) : flags = Set.of(flags) {
    database = AppDatabase.forTesting(NativeDatabase.memory());
    transport = FakeTransport(server.handle);
    final api = ApiClient.withTransport(transport);
    messagingRepository = MessagingRepository(
      apiClient: api,
      store: MessagingStore(database),
      // The flag follows [flags]; without `messaging` the gate is
      // hidden until a probe (see [probeReadOnly]).
      gate: MessagingFeatureGate(
        isMessagingEnabled: () => this.flags.contains('messaging'),
      ),
      rateLimitHold: RateLimitHold(),
    );
    graphRepository = GraphRepository(apiClient: api, database: database);
    moderationRepository = ModerationRepository(
      apiClient: api,
      gate: ServiceFeatureGate(isEnabled: () => true),
    );
    shell = MessagingShellRig();
    addTearDown(() async {
      await unreadBadge.close();
      await _authStates.close();
      await _onboardingStates.close();
      await database.close();
    });
  }

  final FakeMessagingServer server;
  final Set<String> flags;
  final bool signedIn;

  late final AppDatabase database;
  late final FakeTransport transport;
  late final MessagingRepository messagingRepository;
  late final GraphRepository graphRepository;
  late final ModerationRepository moderationRepository;
  late final MessagingShellRig shell;
  final UnreadBadgeCubit unreadBadge = UnreadBadgeCubit();
  late AppRouter appRouter;

  /// What the app's `UnexpectedErrorReporter` calls; tests set it to record
  /// the errors a screen reports.
  void Function(Object error, StackTrace stack) onUnexpectedError = (_, _) {};

  /// The app-level inbox and Requests folders (`AppWidget` provides them),
  /// present when [pump] ran with `hoisted: true`. Disposed with the tree.
  ConversationsSession? session;

  /// The matched location of every page on the root stack, bottom first
  /// (a shell page counts once, as its top page).
  List<String> get stack => [
    for (final m
        in appRouter.router.routerDelegate.currentConfiguration.matches)
      m is ShellRouteMatch ? m.matches.last.matchedLocation : m.matchedLocation,
  ];

  /// How many `ShellRoute` pages are on the root stack.
  int get shellPages => appRouter
      .router
      .routerDelegate
      .currentConfiguration
      .matches
      .whereType<ShellRouteMatch>()
      .length;

  /// The `ListConversations` calls of [folder] made so far.
  int listCalls([Folder? folder]) => folder == null
      ? server.count('/${MessagingService.name}/ListConversations')
      : server.listFolders.where((f) => f == folder).length;

  /// The `ListMessages` calls for [conversationId] made so far.
  int threadCalls(String conversationId) =>
      server.listedThreads.where((id) => id == conversationId).length;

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

  final StreamController<AuthState> _authStates =
      StreamController<AuthState>.broadcast();
  late _MockAuthBloc _auth;

  /// The mocked onboarding bloc of the last [pump] (a mocktail mock: a test
  /// may stub `uidOf` / `currentUid` on it).
  late OnboardingBloc onboarding;

  /// The onboarding states after the first ([setFlags]).
  final StreamController<OnboardingState> _onboardingStates =
      StreamController<OnboardingState>.broadcast();

  static OnboardingState _readyWith(Set<String> flags) => OnboardingState(
    status: OnboardingStatus.ready,
    profile: identity.Profile(userId: 'uid-1', handle: 'me'),
    enabledFeatures: {...flags, kFeatureRankings},
  );

  /// A fresh GetMe answered with [next] as the flag set (a new set instance,
  /// as the real bloc emits): screens that select on a flag rebuild.
  Future<void> setFlags(WidgetTester tester, Set<String> next) async {
    flags
      ..clear()
      ..addAll(next);
    _onboardingStates.add(_readyWith(Set.of(next)));
    await tester.pumpAndSettle();
  }

  static const _signedIn = AuthState(
    status: AuthStatus.authenticated,
    user: AppUser(
      uid: 'uid-1',
      email: 'a@example.com',
      emailVerified: true,
      isPasswordProvider: true,
    ),
  );
  static const _signedOut = AuthState(status: AuthStatus.unauthenticated);

  /// The location the router is at.
  ///
  /// A `push` does not move the route information, so this reads the top of
  /// the match stack.
  String get path => appRouter
      .router
      .routerDelegate
      .currentConfiguration
      .matches
      .last
      .matchedLocation;

  /// A caller outside the rollout whose device holds conversations:
  /// loads the Inbox into the cache (as an earlier session did), then runs the
  /// session-start probe. [server].calls is cleared first, so a test counts
  /// only what follows.
  ///
  /// Run it through [primeReadOnly]: a drift query started inside
  /// `tester.runAsync` leaves the in-memory database waiting forever when the
  /// test ends.
  Future<void> probeReadOnly({bool seedCache = true}) async {
    if (seedCache) {
      await messagingRepository.refreshConversations(Folder.FOLDER_INBOX);
      await messagingRepository.refreshConversations(Folder.FOLDER_REQUESTS);
    }
    server.calls.clear();
    await messagingRepository.probeAccess();
  }

  /// [probeReadOnly], pumped in the test zone until it is done.
  Future<void> primeReadOnly(
    WidgetTester tester, {
    bool seedCache = true,
  }) async {
    var finished = false;
    final done = probeReadOnly(seedCache: seedCache)
        .whenComplete(() => finished = true);
    for (var i = 0; i < 200 && !finished; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    await done;
  }

  /// Opens the app at [location] (default the Inbox).
  Future<void> pump(
    WidgetTester tester, {
    String location = AppRouter.messagesPath,
    Size size = const Size(390, 844),
    Brightness brightness = Brightness.light,
    double textScale = 1,
    bool hoisted = false,
    TextDirection textDirection = TextDirection.ltr,
    List<RepositoryProvider<dynamic>> extraProviders = const [],
    List<BlocProvider<dynamic>> extraBlocs = const [],
    EncryptedMessaging? encrypted,
    EncryptionDevice? device,
    bool settle = true,
    // Shown alone in place of the app's routes (a screen given its own clock).
    Widget? page,
  }) async {
    final auth = _auth = _MockAuthBloc();
    final onboarding = _MockOnboardingBloc();
    this.onboarding = onboarding;
    whenListen(
      auth,
      _authStates.stream,
      initialState: signedIn ? _signedIn : _signedOut,
    );
    whenListen(
      onboarding,
      _onboardingStates.stream,
      initialState: _readyWith(flags),
    );
    appRouter = AppRouter(
      authBloc: auth,
      onboardingBloc: onboarding,
      messagingGate: messagingRepository.gate,
    );
    appRouter.router.go(location);
    final router = page == null
        ? appRouter.router
        : GoRouter(
            routes: [GoRoute(path: '/', builder: (_, _) => page)],
          );
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    final hoistedSession = session = hoisted
        ? ConversationsSession(
            repository: messagingRepository,
            onInboxSynced: (rows, {required hasMore}) =>
                shell.badge.resync(rows, hasMore: hasMore),
          )
        : null;
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          ...extraProviders,
          // Encrypted messaging, above the router (absent unless given).
          if (encrypted != null)
            RepositoryProvider<EncryptedMessaging>.value(value: encrypted),
          if (device != null)
            RepositoryProvider<EncryptionDevice>.value(value: device),
          if (hoistedSession != null)
            RepositoryProvider<ConversationsSession>.value(
              value: hoistedSession,
            ),
          RepositoryProvider<MessagingRepository>.value(
            value: messagingRepository,
          ),
          RepositoryProvider<GraphRepository>.value(value: graphRepository),
          RepositoryProvider<ModerationRepository>.value(
            value: moderationRepository,
          ),
          RepositoryProvider<IdentityRepository>.value(value: _MockIdentity()),
          RepositoryProvider<UnexpectedErrorReporter>.value(
            value: (e, s) => onUnexpectedError(e, s),
          ),
        ],
        child: MultiBlocProvider(
          providers: [
            BlocProvider<AuthBloc>.value(value: auth),
            BlocProvider<OnboardingBloc>.value(value: onboarding),
            BlocProvider<UnreadBadgeCubit>.value(value: unreadBadge),
            ...shell.providers,
            ...extraBlocs,
            BlocProvider<ThemeModeCubit>(
              create: (_) => ThemeModeCubit(_NoThemeStore()),
            ),
          ],
          child: _DisposeOnUnmount(
            onDispose: () => hoistedSession?.dispose(),
            child: MaterialApp.router(
              theme: buildAppTheme(brightness: brightness),
              routerConfig: router,
              builder: (context, child) => Directionality(
                textDirection: textDirection,
                child: MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: TextScaler.linear(textScale)),
                  child: child!,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (settle) await tester.pumpAndSettle();
  }

  /// Registers the device for push (Android, granted), as the app does once
  /// `GetMe` is ready; the open thread then polls at the slower hot interval
  /// when `notifications` is on for the caller.
  Future<void> start(WidgetTester tester) async {
    await shell.start();
    await tester.pump();
  }

  /// How many rows each messaging drift table holds.
  Future<({int conversations, int messages, int state})>
  messagingRowCounts() async {
    final db = database;
    return (
      conversations: (await db.select(db.conversationEntries).get()).length,
      messages: (await db.select(db.messageEntries).get()).length,
      state: (await db.select(db.messagingStateEntries).get()).length,
    );
  }

  /// Signs the user out the way the app does: the auth state turns
  /// unauthenticated (the router leaves the private screens) and the local
  /// cache is wiped by [wipeSessionData].
  Future<void> signOut(WidgetTester tester) async {
    when(() => _auth.state).thenReturn(_signedOut);
    _authStates.add(_signedOut);
    await tester.runAsync(
      () => wipeSessionData(
        database: database,
        timelineRepository: _MockTimeline(),
        messagingRepository: messagingRepository,
      ),
    );
    await tester.pumpAndSettle();
  }

  /// An accepted conversation with Sam (in the Inbox): his message `m2` and
  /// the caller's `m1`.
  static FakeMessagingServer serverWithConversation() {
    final accepted = threadConv().deepCopy()
      ..updatedAt = ts.Timestamp.fromDateTime(kMsgBase)
      ..lastMessage = pb.MessagePreview(
        snippet: 'hello from sam',
        state: MessageState.MESSAGE_STATE_VISIBLE,
        createdAt: ts.Timestamp.fromDateTime(kMsgBase),
      );
    final server = FakeMessagingServer(conversations: [accepted]);
    server.messages[accepted.id] = [
      msg(2, conversationId: accepted.id, secondsAgo: 5, text: 'm2'),
      msg(
        1,
        conversationId: accepted.id,
        secondsAgo: 10,
        text: 'm1',
        fromSelf: true,
      ),
    ];
    return server;
  }

  /// A message request from Sam, with two messages.
  static FakeMessagingServer serverWithRequest() {
    final request =
        threadConv(
            state: ConversationState.CONVERSATION_STATE_REQUEST,
            folder: Folder.FOLDER_REQUESTS,
          ).deepCopy()
          ..updatedAt = ts.Timestamp.fromDateTime(kMsgBase)
          ..lastMessage = pb.MessagePreview(
            snippet: 'm2',
            state: MessageState.MESSAGE_STATE_VISIBLE,
            createdAt: ts.Timestamp.fromDateTime(kMsgBase),
          );
    final server = FakeMessagingServer(conversations: [request]);
    server.messages[request.id] = [
      msg(2, conversationId: request.id, secondsAgo: 5, text: 'm2'),
      msg(1, conversationId: request.id, secondsAgo: 10, text: 'm1'),
    ];
    return server;
  }
}

/// Runs [onDispose] when the tree is torn down (before the test's pending
/// timer check, unlike `addTearDown`).
class _DisposeOnUnmount extends StatefulWidget {
  const _DisposeOnUnmount({required this.onDispose, required this.child});

  final VoidCallback onDispose;
  final Widget child;

  @override
  State<_DisposeOnUnmount> createState() => _DisposeOnUnmountState();
}

class _DisposeOnUnmountState extends State<_DisposeOnUnmount> {
  @override
  void dispose() {
    widget.onDispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
