import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:connectrpc/connect.dart' as connect;
import 'package:drift/native.dart';
import 'package:dzeroth/core/network/api_client.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/network/auth_token_provider.dart';
import 'package:dzeroth/core/network/http_client_factory.dart';
import 'package:dzeroth/core/storage/app_database.dart';
import 'package:dzeroth/features/account/data/account_repository.dart';
import 'package:dzeroth/features/onboarding/data/identity_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

// Accounts smoke test (audit Phase E): the app's own account code (ApiClient
// with its interceptors, IdentityRepository, AccountRepository and the drift
// cache) against the REAL API on the Firebase emulators. Run by
// `make e2ee-smoke` (scripts/e2ee-smoke.sh), after the messaging scenario,
// with the defines below; with ACCOUNTS_SMOKE_API empty every test is
// skipped, so `make flutter-test` and CI's unit shards never run it.
//
// Four flows: a new email account from sign-up to Home; the app killed
// between sign-up and the profile (before and after the server stored it);
// switching accounts while the first account's answer is still on its way;
// deleting the account, after which its token is refused and the app is told
// the sign-in is dead. Each flow makes its own accounts. What this does not
// cover: the widgets and blocs over these repositories (their unit tests do),
// and the deletion job's later steps (backend integration tests do).

const _api = String.fromEnvironment('ACCOUNTS_SMOKE_API');
const _authHost = String.fromEnvironment(
  'ACCOUNTS_SMOKE_AUTH',
  defaultValue: '127.0.0.1:9099',
);
const _project = String.fromEnvironment(
  'ACCOUNTS_SMOKE_PROJECT',
  defaultValue: 'demo-dzeroth-local',
);
const _run = String.fromEnvironment('ACCOUNTS_SMOKE_RUN');

const String _password = 'correct horse battery staple';

/// The refresh errors the Auth emulator (as Firebase Auth) gives for a
/// sign-in that can never be refreshed again: the app's AuthRepository maps
/// the SDK's codes for these to [DeadSignInException].
const _deadRefreshErrors = {
  'USER_DISABLED',
  'USER_NOT_FOUND',
  'TOKEN_EXPIRED',
  'INVALID_REFRESH_TOKEN',
};

String _newKey() => const Uuid().v4();

/// The Auth emulator's REST API, as the auth SDK calls it.
class _Auth {
  final http.Client _http = http.Client();

  Uri _toolkit(String path) =>
      Uri.parse('http://$_authHost/identitytoolkit.googleapis.com/v1/$path');

  Future<http.Response> _post(String path, Map<String, Object?> body) =>
      _http.post(
        _toolkit(path),
        headers: {'content-type': 'application/json'},
        body: jsonEncode(body),
      );

  static Map<String, dynamic> _ok(http.Response res, String what) {
    if (res.statusCode != 200) {
      throw StateError('Auth emulator $what: ${res.statusCode} ${res.body}');
    }
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  /// A new email/password account, unverified, as the sign-up screen makes.
  Future<_Session> signUp(String email) async {
    final out = _ok(
      await _post('accounts:signUp?key=fake-api-key', {
        'email': email,
        'password': _password,
        'returnSecureToken': true,
      }),
      'signUp',
    );
    return _Session(
      this,
      uid: '${out['localId']}',
      idToken: '${out['idToken']}',
      refreshToken: '${out['refreshToken']}',
    );
  }

  /// A password sign-in: the raw answer, so a refusal can be checked.
  Future<http.Response> signInRaw(String email) =>
      _post('accounts:signInWithPassword?key=fake-api-key', {
        'email': email,
        'password': _password,
        'returnSecureToken': true,
      });

  Future<_Session> signIn(String email) async {
    final out = _ok(await signInRaw(email), 'signInWithPassword');
    return _Session(
      this,
      uid: '${out['localId']}',
      idToken: '${out['idToken']}',
      refreshToken: '${out['refreshToken']}',
    );
  }

  /// Verifies [session]'s email the way the user's tap on the mailed link
  /// does: the app asks for the mail, the emulator keeps the code, the code
  /// is applied.
  Future<void> verifyEmail(_Session session, String email) async {
    _ok(
      await _post('accounts:sendOobCode?key=fake-api-key', {
        'requestType': 'VERIFY_EMAIL',
        'idToken': session.idToken,
      }),
      'sendOobCode',
    );
    final res = await _http.get(
      Uri.parse('http://$_authHost/emulator/v1/projects/$_project/oobCodes'),
    );
    final codes = (_ok(res, 'oobCodes')['oobCodes'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>()
        .where(
          (c) => c['email'] == email && c['requestType'] == 'VERIFY_EMAIL',
        )
        .toList();
    if (codes.isEmpty) throw StateError('no verification code for $email');
    _ok(
      await _post('accounts:update?key=fake-api-key', {
        'oobCode': codes.last['oobCode'],
      }),
      'apply verification code',
    );
  }

  /// A token refresh (`getIdToken(true)`): the raw answer.
  Future<http.Response> refreshRaw(String refreshToken) => _http.post(
    Uri.parse(
      'http://$_authHost/securetoken.googleapis.com/v1/token?key=fake-api-key',
    ),
    headers: {'content-type': 'application/x-www-form-urlencoded'},
    body: {'grant_type': 'refresh_token', 'refresh_token': refreshToken},
  );

  void close() => _http.close();
}

/// One signed-in session's tokens.
class _Session {
  _Session(
    this._auth, {
    required this.uid,
    required this.idToken,
    required this.refreshToken,
  });

  final _Auth _auth;
  final String uid;
  String idToken;
  String refreshToken;

  /// Refreshes the ID token; a dead sign-in throws [DeadSignInException], as
  /// the app's AuthRepository does.
  Future<String> refresh() async {
    final res = await _auth.refreshRaw(refreshToken);
    if (res.statusCode != 200) {
      if (_deadRefreshErrors.any(res.body.contains)) {
        throw const DeadSignInException();
      }
      throw StateError('token refresh: ${res.statusCode} ${res.body}');
    }
    final out = jsonDecode(res.body) as Map<String, dynamic>;
    if ('${out['user_id']}' != uid) {
      throw StateError('refreshed as another uid than $uid');
    }
    idToken = '${out['id_token']}';
    refreshToken = '${out['refresh_token']}';
    return idToken;
  }
}

/// The app's token provider: the signed-in session, which an account switch
/// replaces, and the reports the interceptors make.
class _Tokens implements AuthTokenProvider {
  _Session? session;
  final List<String> signInRefused = [];
  final List<String> sessionEnded = [];

  String? get uid => session?.uid;

  @override
  Future<String?> getIdToken() async => session?.idToken;

  @override
  Future<String?> refreshIdToken() async {
    final s = session;
    if (s == null) return null;
    return s.refresh();
  }

  @override
  void reportSessionEnded(String uid) => sessionEnded.add(uid);

  @override
  void reportSignInRefused(String uid) => signInRefused.add(uid);
}

class _NoAppCheck implements AppCheckTokenProvider {
  const _NoAppCheck();

  @override
  Future<String?> getAppCheckToken() async => null;
}

/// The device's HTTP client: the platform client, with two test controls.
class _Wire {
  final connect.HttpClient _inner = createPlatformHttpClient();

  /// The next call of this method reaches the server, but its answer is lost
  /// (the app was killed, or the network dropped, after the server stored it).
  String? loseAnswerOf;

  /// While set, a call of this method reaches the server and its answer is
  /// held here until [release].
  String? holdAnswerOf;
  final Completer<void> _released = Completer<void>();
  final Completer<void> held = Completer<void>();

  void release() => _released.complete();

  Future<connect.HttpResponse> call(connect.HttpRequest req) async {
    final method = req.url.substring(req.url.lastIndexOf('/') + 1);
    final res = await _inner(req);
    final body = await _bytes(res.body);
    if (method == loseAnswerOf) {
      loseAnswerOf = null;
      throw connect.ConnectException(
        connect.Code.unavailable,
        'smoke: the answer was lost',
      );
    }
    if (method == holdAnswerOf) {
      holdAnswerOf = null;
      held.complete();
      await _released.future;
    }
    return connect.HttpResponse(
      res.status,
      res.header,
      Stream.value(body),
      res.trailer,
    );
  }

  static Future<Uint8List> _bytes(Stream<Uint8List>? body) async {
    if (body == null) return Uint8List(0);
    final out = BytesBuilder(copy: false);
    await for (final chunk in body) {
      out.add(chunk);
    }
    return out.takeBytes();
  }
}

/// One install of the app: its cache (kept across restarts), and the client
/// stack a launch builds over it.
class _Device {
  _Device(this.tokens);

  final _Tokens tokens;
  final AppDatabase cache = AppDatabase.forTesting(NativeDatabase.memory());
  late _Wire wire;
  late ApiClient api;
  late IdentityRepository identity;
  late AccountRepository account;

  /// The account the app's session belongs to (the auth bloc's user).
  String? sessionUid;

  /// Starts (or restarts) the app: a new client stack over the same cache,
  /// with the cache claimed for the signed-in account as the app does.
  Future<void> launch() async {
    wire = _Wire();
    sessionUid = tokens.uid;
    api = ApiClient(
      baseUrl: _api,
      authTokens: tokens,
      appCheckTokens: const _NoAppCheck(),
      sessionUid: () => sessionUid,
      httpClient: wire.call,
    );
    identity = IdentityRepository(apiClient: api, database: cache);
    account = AccountRepository(apiClient: api);
    await cache.claimCacheFor(sessionUid);
  }

  /// Switches the signed-in account as the app's session wiring does: the
  /// old session's epoch ends and its cache is wiped, then the cache is
  /// claimed for the new account.
  Future<void> switchTo(_Session next) async {
    tokens.session = next;
    sessionUid = next.uid;
    cache.sessionEpoch.end();
    identity.clearSession();
    await cache.clearAll();
    await cache.claimCacheFor(next.uid);
  }

  Future<void> close() => cache.close();
}

void main() {
  group(
    'Accounts smoke: the app account code against the real API',
    skip: _api.isEmpty
        ? 'ACCOUNTS_SMOKE_API is empty: run through `make e2ee-smoke`'
        : null,
    _flows,
  );
}

void _flows() {
  final auth = _Auth();
  final random = Random.secure();
  var accounts = 0;

  tearDownAll(auth.close);

  String email(String label) =>
      'acsmoke-$_run-$label-${accounts++}@example.test';

  String handle(String label) {
    const alphabet = 'abcdefghijklmnopqrstuvwxyz0123456789';
    final tail = [
      for (var i = 0; i < 10; i++) alphabet[random.nextInt(alphabet.length)],
    ].join();
    return 'ac$label$tail';
  }

  /// A device signed in to a new, verified account with no profile yet.
  Future<(_Device, String)> verifiedNewAccount(String label) async {
    final mail = email(label);
    final session = await auth.signUp(mail);
    await auth.verifyEmail(session, mail);
    await session.refresh(); // the token now says the email is verified
    final device = _Device(_Tokens()..session = session);
    await device.launch();
    addTearDown(device.close);
    return (device, mail);
  }

  /// A device signed in to a new account that has a profile.
  Future<(_Device, String, String)> accountWithProfile(String label) async {
    final (device, mail) = await verifiedNewAccount(label);
    final name = handle(label);
    await device.identity.createProfile(
      handle: name,
      displayName: 'Smoke $label',
      idempotencyKey: _newKey(),
    );
    return (device, mail, name);
  }

  test('sign up to Home: unverified, verified, profile, GetMe', () async {
    final mail = email('a');
    final session = await auth.signUp(mail);
    final device = _Device(_Tokens()..session = session);
    await device.launch();
    addTearDown(device.close);

    // Signed up, email not verified: the app routes to the profile step, and
    // the server will not make the profile yet.
    await expectLater(
      device.identity.getMe(),
      throwsA(isA<ProfileRequiredException>()),
    );
    final name = handle('a');
    await expectLater(
      device.identity.createProfile(
        handle: name,
        displayName: 'Smoke A',
        idempotencyKey: _newKey(),
      ),
      throwsA(isA<EmailNotVerifiedException>()),
    );

    // The user taps the mailed link; the app refreshes the token.
    await auth.verifyEmail(session, mail);
    await session.refresh();

    final profile = await device.identity.createProfile(
      handle: name,
      displayName: 'Smoke A',
      idempotencyKey: _newKey(),
    );
    expect(profile.handle, name);

    // Home: GetMe answers the profile and the cache holds it for the next
    // launch.
    final me = await device.identity.getMe();
    expect(me.profile.handle, name);
    final cached = await device.identity.cachedOwnProfile(session.uid);
    expect(cached?.handle, name);
    expect(device.tokens.signInRefused, isEmpty);
  });

  test('killed before the profile was sent: the next launch still asks for '
      'one', () async {
    final (device, _) = await verifiedNewAccount('b');

    await device.launch(); // the restart, with nothing sent
    await expectLater(
      device.identity.getMe(),
      throwsA(isA<ProfileRequiredException>()),
    );
    expect(await device.identity.cachedOwnProfile(device.tokens.uid!), isNull);
  });

  test('killed after the server stored the profile: the next launch goes '
      'Home, and a retry gets the same profile', () async {
    final (device, _) = await verifiedNewAccount('c');
    final name = handle('c');

    device.wire.loseAnswerOf = 'CreateProfile';
    await expectLater(
      device.identity.createProfile(
        handle: name,
        displayName: 'Smoke C',
        idempotencyKey: _newKey(),
      ),
      throwsA(isA<NetworkException>()),
    );
    expect(await device.identity.cachedOwnProfile(device.tokens.uid!), isNull);

    await device.launch(); // the restart
    final me = await device.identity.getMe();
    expect(me.profile.handle, name);

    // The profile form, if it is shown again, submits a new intent (a new
    // key, even another handle): the server answers the stored profile and
    // claims nothing else.
    final again = await device.identity.createProfile(
      handle: handle('c'),
      displayName: 'Smoke C again',
      idempotencyKey: _newKey(),
    );
    expect(again.handle, name);
  });

  test('switching accounts while the first answer is on its way: nothing of '
      'the first account is cached for the second', () async {
    final (device, _, nameA) = await accountWithProfile('d');
    final sessionA = device.tokens.session!;
    final (_, mailB, nameB) = await accountWithProfile('e');
    final sessionB = await auth.signIn(mailB);

    // A's GetMe reaches the server; its answer is held on the wire.
    device.wire.holdAnswerOf = 'GetMe';
    final pendingA = device.identity.getMe();
    await device.wire.held.future;

    // The user switches to B before A's answer lands.
    await device.switchTo(sessionB);
    device.wire.release();
    final lateA = await pendingA;
    expect(lateA.profile.handle, nameA);

    // A's late answer was dropped by the cache: B's cache holds nothing of A.
    expect(await device.cache.profileByUserId(lateA.profile.userId), isNull);
    expect(await device.identity.cachedOwnProfile(sessionA.uid), isNull);

    final meB = await device.identity.getMe();
    expect(meB.profile.handle, nameB);
    final cachedB = await device.identity.cachedOwnProfile(sessionB.uid);
    expect(cachedB?.handle, nameB);
    expect(cachedB?.userId, meB.profile.userId);
    expect(await device.cache.profileByUserId(lateA.profile.userId), isNull);
    expect(device.tokens.signInRefused, isEmpty);
  });

  test('delete the account: its token is refused, the app is told the '
      'sign-in is dead, and the account cannot sign in again', () async {
    final (device, mail, _) = await accountWithProfile('f');
    // DeleteAccount wants a recent sign-in: the user signs in again.
    final fresh = await auth.signIn(mail);
    device.tokens.session = fresh;

    final requestedAt = await device.account.deleteAccount(
      idempotencyKey: _newKey(),
    );
    expect(requestedAt, isNotNull);

    // The next call: the server refuses the token (the account is disabled
    // at the request), the forced refresh is refused as dead, and the app is
    // told once to sign the account out.
    await expectLater(
      device.identity.getMe(),
      throwsA(isA<UnauthenticatedException>()),
    );
    expect(device.tokens.signInRefused, [fresh.uid]);
    expect(device.tokens.sessionEnded, isEmpty);

    // A new sign-in with the same email and password is refused.
    final again = await auth.signInRaw(mail);
    expect(again.statusCode, 400, reason: again.body);
  });
}
