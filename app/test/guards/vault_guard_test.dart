import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'vault_scan.dart';

/// Guards around the encrypted vault (`lib/core/vault`, `lib/features/keys`).
/// A wrong wipe destroys a user's message history, a stray log line can leak
/// a key or a message, and a vault that opens in memory silently stops being
/// durable. Each rule has a self-test that feeds the scanner a small violating
/// source and expects it to be flagged, so a guard cannot pass by scanning
/// nothing.
///
/// Run from app/ (like the other guards).

/// What a file outside the vault layer may import from lib/core/vault/.
/// Features reach the vault only through the session, the SecureVault types,
/// the status/exception types and the keyed mutex.
const Set<String> _defaultAllowedImports = {
  'vault_session.dart',
  'secure_vault.dart',
  'vault_status.dart',
  'keyed_mutex.dart',
  // The plain record types SecureVault's methods take and return. They carry
  // sealed JSON encoders only; no database, cipher or opener.
  'vault_records.dart',
};

/// Per-file extras, one reason each. Nothing here may be a platform file
/// (vault_database, vault_cipher_{android,web,stub}, vault_open_{io,web},
/// web_interop, vault_owner_{web,io}); those never leave the vault layer.
const Map<String, Set<String>> _extraImports = {
  // Builds the production VaultSession from the vault layer's facades.
  'lib/app/bootstrap.dart': {
    'cipher/vault_cipher.dart', // openVaultCipher, deleteVaultKeyForAlias
    'vault_markers.dart', // DriftVaultMarkers, vaultMarkersPersistent
    'open/vault_open.dart', // openVault, wipeVaultFileForAlias
    'owner/vault_owner.dart', // createVaultOwner
  },
  // Reads one pushed message in an isolate where no session runs. Only
  // openVaultReadOnly and an existing key: see 'the background reader' below.
  'lib/app/background_push.dart': {
    'cipher/vault_cipher.dart', // openVaultCipher(create: false), vaultKeyAlias
    'open/vault_open.dart', // openVaultReadOnly
  },
  // Names the account that asked for message text by its alias, not its uid.
  'lib/features/notifications/data/message_preview_setting.dart': {
    'cipher/vault_cipher.dart', // vaultKeyAlias
  },
};

/// The nine implementation files that must stay inside lib/core/vault/.
const List<String> _vaultPrivate = [
  'db/vault_database.dart',
  'cipher/vault_cipher_android.dart',
  'cipher/vault_cipher_web.dart',
  'cipher/vault_cipher_stub.dart',
  'open/vault_open_io.dart',
  'open/vault_open_web.dart',
  'owner/web_interop.dart',
  'owner/vault_owner_web.dart',
  'owner/vault_owner_io.dart',
];

/// The only code outside lib/core/vault/ that may mention a destructive
/// operation: bootstrap passes the production wipers into the session as
/// tear-offs. The link-preview exception closes a network socket.
/// Exact fragments; any other reference there still fails.
const Map<String, List<String>> _destructiveWiring = {
  'lib/shared/widgets/post/link_preview/link_preview_client_io.dart': [
    'connection?.destroy();',
  ],
  'lib/app/bootstrap.dart': [
    'wipeVaultFile: vault_open.wipeVaultFileForAlias,',
    'deleteVaultKey: deleteVaultKeyForAlias,',
  ],
};

/// The session's destructive entry points and the ONLY file outside
/// lib/core/vault that may reference each (null: none may, until a UI plan
/// adds a caller and updates this guard). `onSessionEnded` turns an explicit
/// end into a wipe; `noteAccountDeleted` journals one;
/// `resetByUser` destroys history on the user's own request: only the reset
/// screen may reference it (addendum R15).
const Map<String, String?> _sessionEntryOwners = {
  'onSessionEnded': 'lib/app/session_wiring.dart',
  'noteAccountDeleted': 'lib/app/bootstrap.dart',
  'resetByUser':
      'lib/features/settings/presentation/reset_encryption_screen.dart',
};

/// Same-named members that are NOT the session's: exact fragments removed
/// before scanning that file. `AuthRepository.noteAccountDeleted` records the
/// deletion (bootstrap forwards it to the session).
const Map<String, List<String>> _sessionEntryExempt = {
  'lib/features/account/presentation/bloc/account_cubit.dart': [
    '_auth.noteAccountDeleted(',
  ],
};

/// The vault layer's test-only top-level hooks: set by tests, never by app
/// code (a production assignment would disable a check or corrupt a key).
const Set<String> _vaultDebugHooks = {
  'debugFailWebVaultKeyCheck',
  'debugCorruptWebVaultReadBack',
  'debugBeforeWebVaultKeyDelete',
  'debugWebCryptoKeyConstructorName',
  'debugLocksProvider',
};

/// The only `=` on a hook allowed in lib/: each declaration's own
/// initializer, by file and count (`debugBeforeWebVaultKeyDelete` is
/// declared without one).
const Map<String, Map<String, int>> _vaultDebugHookDeclarations = {
  'lib/core/vault/cipher/vault_cipher_web.dart': {
    'debugFailWebVaultKeyCheck': 1,
    'debugCorruptWebVaultReadBack': 1,
    'debugWebCryptoKeyConstructorName': 1,
  },
  'lib/core/vault/owner/vault_owner_web.dart': {'debugLocksProvider': 1},
};

/// Every `toString` the vault and keys code may define, and its exact body.
/// A new one, or a changed body, fails the guard: read it, then add it here
/// only if it prints no secret. Bodies show ids, counts, step or status names,
/// never keys, state, content or ciphertext.
const Map<String, Map<String, String>> _allowedToStrings = {
  'lib/core/vault/vault_models.dart': {
    'StoredMessage': "=> 'StoredMessage(\$conversationId, \$messageId)';",
    'StoredMediaSend': "=> 'StoredMediaSend(\$localId)';",
    'OutboxItem': "=> 'OutboxItem(\$idempotencyKey)';",
    'GroupRecord': "=> 'GroupRecord(\$conversationId)';",
    'OutboxRead': "=> 'OutboxRead(\${items.length} items, \${unreadableKeys.length} unreadable)';",
  },
  'lib/core/vault/vault_markers.dart': {
    'KnownVault': "=> 'KnownVault(\$storage)';",
    'OwedWipe': "=> 'OwedWipe(fileStarted: \$fileStarted, fileDone: \$fileDone, ' 'anyCopy: \$anyCopy)';",
  },
  'lib/core/vault/cipher/vault_cipher.dart': {
    'VaultKeyException': "=> 'VaultKeyException(\${failure.name})';",
    'VaultRowException': "=> 'VaultRowException';",
  },
  'lib/core/vault/vault_status.dart': {
    'VaultOpenException': "=> 'VaultOpenException(\${status.name})';",
    'VaultCorruptException': "=> 'VaultCorruptException(\$table)';",
  },
  'lib/core/vault/owner/web_interop.dart': {
    'WebOperationError': "=> 'WebOperationError(\$name)';",
  },
  'lib/core/vault/vault_session.dart': {
    'VaultSessionError': "=> 'VaultSessionError(\$step)';",
  },
  // The engine's generation/epoch pair: two small integers.
  'lib/core/crypto/mls_pair.dart': {
    'MlsPair': "=> 'MlsPair(\$generation, \$epoch)';",
  },
  // Prints the code and the core's own text (fixed wording with sizes and
  // counts, never ids, keys or content; the native engine passes it through,
  // internal errors included); uncoded engine errors are replaced by a fixed
  // text (MlsException.fromEngineReply, mls_worker.js failure()).
  'lib/core/crypto/crypto_types.dart': {
    'MlsException': "=> 'MlsException(\${code.wire}): \$message';",
  },
  'lib/features/keys/domain/device_keys_service.dart': {
    'DeviceKeysStatus': "=> phase == DeviceKeysPhase.failed ? 'DeviceKeysStatus.failed(retryable: \$retryable)' : 'DeviceKeysStatus.\${phase.name}';",
    'DeviceKeysError': "=> 'DeviceKeysError(\$step)';",
  },
  // The message pipeline (plan 5a Task 15): every toString under
  // lib/features/messages/domain/e2ee/ is pinned here.
  'lib/features/messages/domain/e2ee/pipeline/e2ee_types.dart': {
    // Enum names, booleans and counts only (resetAllowedAt as a boolean).
    'ConversationCryptoState':
        r"=> 'ConversationCryptoState(phase: ${phase.name}, ' "
        r"'sendBlock: ${sendBlock.name}, requestAccepted: $requestAccepted, ' "
        r"'incomingRequest: $incomingRequest, ' "
        r"'deviceListUnverifiable: $deviceListUnverifiable, ' "
        r"'unknownDevicePresent: $unknownDevicePresent, ' "
        r"'committingPausedToday: $committingPausedToday, ' "
        r"'unattributedPresent: $unattributedPresent, ' "
        r"'myDeviceCount: $myDeviceCount, theirDeviceCount: $theirDeviceCount, ' "
        r"'canReset: $canReset, hasResetAllowedAt: ${resetAllowedAt != null}, ' "
        r"'keyHistoryClosed: $keyHistoryClosed, ' "
        r"'mayAllowMoreDevices: $mayAllowMoreDevices)';",
    'E2eePipelineError': "=> 'E2eePipelineError(\$step)';",
  },
  // Not in the plan's list; added by #1074 (receive walks): the outcome's
  // kind name only, never its time or anything received.
  'lib/features/messages/domain/e2ee/receiver/message_receiver_types.dart': {
    'ReceiveOutcome': "=> 'ReceiveOutcome(\${kind.name})';",
  },
  // Not in the plan's list; added by #1060 (the pipeline's seam): a fixed
  // name, the exception carries nothing.
  'lib/features/messages/domain/e2ee/sync/sync_budget.dart': {
    'BudgetPaused': "=> 'BudgetPaused';",
  },
};

/// The session entry points [source] (at [path], outside lib/core/vault)
/// references without owning them.
List<String> _entryViolations(String path, String source) => [
  for (final name in memberReferences(
    source,
    _sessionEntryOwners.keys.toSet(),
    exemptSnippets: _sessionEntryExempt[path] ?? const [],
  ))
    if (_sessionEntryOwners[name] != path) name,
];

bool _inVaultLayer(String path) =>
    path.startsWith('lib/core/vault/') || path.startsWith('lib/features/keys/');

Map<String, String> _libFiles() => libFiles();

Map<String, String> _vaultAndKeys() => {
  for (final e in _libFiles().entries)
    if (_inVaultLayer(e.key) && !e.key.endsWith('.g.dart')) e.key: e.value,
};

/// The message search (it holds the typed query and decrypted hits) and the
/// E2EE wiring, scanned for logging with the layers below (Task 15 fix
/// round, SA L5).
const Set<String> _extraLoggingFiles = {
  'lib/features/messages/domain/message_search.dart',
  'lib/features/messages/presentation/bloc/message_search_cubit.dart',
  'lib/features/messages/presentation/bloc/message_search_state.dart',
  'lib/features/messages/presentation/widgets/message_search_panel.dart',
  'lib/app/e2ee_wiring.dart',
};

/// Exact fragments the logging scan skips, by file (each with why).
const Map<String, List<String>> _loggingExempt = {
  // #1103 (Task 13): the wiring reports a failed resume step by name
  // ('deviceKeys'); `deviceKeysResumed()` is the future it awaits, not a key.
  'lib/app/e2ee_wiring.dart': ['deviceKeysResumed()'],
};

/// Where the logging scan looks: the vault layer, the keys feature, the
/// crypto engine layer (not its generated bridge), the pipeline, the
/// encrypted presentation code and [_extraLoggingFiles].
bool _inLoggingScope(String path) =>
    _inVaultLayer(path) ||
    (path.startsWith('lib/core/crypto/') &&
        !path.startsWith('lib/core/crypto/frb_generated/')) ||
    path.startsWith('lib/features/messages/domain/e2ee/') ||
    path.startsWith('lib/features/messages/presentation/e2ee/') ||
    _extraLoggingFiles.contains(path);

/// Every `toString` the pinned scan finds in [lib] (path -> source): the
/// vault and keys layers (not `.g.dart`), the whole pipeline directory (a
/// new file included), `MlsPair` and `MlsException`. Compared with
/// [_allowedToStrings].
Map<String, Map<String, String>> _toStringScanned(Map<String, String> lib) {
  final found = <String, Map<String, String>>{};
  for (final e in lib.entries) {
    final scanned =
        (_inVaultLayer(e.key) && !e.key.endsWith('.g.dart')) ||
        inPipeline(e.key) ||
        e.key == 'lib/core/crypto/mls_pair.dart' ||
        e.key == 'lib/core/crypto/crypto_types.dart';
    if (!scanned) continue;
    final d = toStringDeclarations(e.value);
    if (d.isNotEmpty) found[e.key] = d;
  }
  return found;
}

/// Generated `.freezed.dart` files in [lib] whose toString belongs to a
/// guarded type (`@freezed` on a pipeline or port type prints every field).
List<String> _generatedToStringViolations(
  Map<String, String> lib,
  Set<String> port,
) => [
  for (final e in lib.entries)
    if (e.key.endsWith('.freezed.dart') &&
        codeMatches(e.value, toStringDeclaration).isNotEmpty)
      for (final m in RegExp(
        r'\bmixin\s+_\$(\w+)',
      ).allMatches(stripSource(e.value, keepStrings: false)))
        if (_noToStringViolation(m.group(1)!, port: port))
          '${e.key}: ${m.group(1)}',
];

Map<String, String> _loggingFiles() => {
  for (final e in _libFiles().entries)
    if (_inLoggingScope(e.key) && !e.key.endsWith('.g.dart')) e.key: e.value,
};

/// Types that carry keys, state, content or wire bytes and so must never get a
/// `toString` (the default `Instance of ...` prints nothing). Checked across
/// all of lib/, not only the vault layer.
const Set<String> _noToStringTypes = {
  'KeyPackageInfo',
  'DecodedContent',
  'PendingCommit',
  'MemberRecord',
  'ConversationSync',
  'ConversationRecord',
  'SystemLineContent',
  // The message pipeline (plan 5a Task 15).
  'OutgoingRow',
  'DirectoryDevice',
  'DeviceList',
  'UsableClaim',
  'ConversationContext',
  'DailyRecord',
  'KnownConversations',
  'FormerPins',
};

/// The port 5b reads decrypted content through. Every type it declares
/// (read from the file, so a new one is covered) and every subclass of
/// `ThreadEntry` anywhere define no toString.
const String _portFile =
    'lib/features/messages/domain/e2ee/pipeline/encrypted_messaging.dart';

/// The port types the plan names; checked to still be declared there.
const Set<String> _namedPortTypes = {
  'ThreadEntry',
  'DecryptedMessage',
  'SystemLineEntry',
  'EncryptedThread',
  'SecurityCode',
  'ConversationPreview',
  'EncryptedSearchHit',
  'OwnDevice',
  'OwnDeviceList',
  'SendOutcome',
};

/// A type declaration: class (also `class X = A with B;`), mixin, enum,
/// extension type. Group 1 the name, group 2 the clause up to the body.
final RegExp _typeDeclaration = RegExp(
  r'\b(?:class|mixin|enum|extension\s+type)\s+(\w+)([^{;]*)[{;]',
);

/// Type names declared in [source] (class, mixin, enum, extension type;
/// comments and strings ignored).
Set<String> _declaredClasses(String source) => {
  for (final m in _typeDeclaration.allMatches(
    stripSource(source, keepStrings: false),
  ))
    m.group(1)!,
};

/// Types declared in [sources] that extend, implement, mix in or are
/// constrained to (`mixin M on X`) any of [bases], directly or through one
/// another (to a fixed point).
Set<String> _subtypesOf(Set<String> bases, Iterable<String> sources) {
  final heads = <(String, String)>[
    for (final s in sources)
      for (final m in _typeDeclaration.allMatches(
        stripSource(s, keepStrings: false),
      ))
        (m.group(1)!, m.group(2)!),
  ];
  final found = <String>{};
  var grew = true;
  while (grew) {
    grew = false;
    for (final (name, clause) in heads) {
      if (found.contains(name)) continue;
      final supers = {
        for (final id in RegExp(r'\b[A-Z]\w*').allMatches(clause)) id.group(0)!,
      };
      if (supers.any((t) => bases.contains(t) || found.contains(t))) {
        found.add(name);
        grew = true;
      }
    }
  }
  return found;
}

Set<String>? _portTypesCache;

/// The port file's types plus every subtype of `ThreadEntry` in lib/.
Set<String> _portTypes() => _portTypesCache ??= {
  ..._declaredClasses(_libFiles()[_portFile]!),
  ..._subtypesOf({'ThreadEntry'}, _handWrittenLib().values),
};

bool _noToStringViolation(String className, {Set<String> port = const {}}) =>
    _noToStringTypes.contains(className) ||
    port.contains(className) ||
    className.startsWith('RemovalQueue');

/// Files under lib/ outside the generated trees.
bool _isGenerated(String path) => isGeneratedPath(path);

Map<String, String> _handWrittenLib() => handWrittenLib();

void main() {
  test('the background reader opens the vault read only, with a key that is '
      'there already', () {
    final source = File('lib/app/background_push.dart').readAsStringSync();
    expect('openVaultReadOnly('.allMatches(source), hasLength(1));
    expect(source, isNot(contains(RegExp(r'\bopenVault\('))));
    expect('openVaultCipher('.allMatches(source), hasLength(1));
    expect(
      source,
      contains('openVaultCipher(uid: uid, engine: _engine, create: false)'),
    );
    expect(source, isNot(contains(RegExp('wipe|deleteVaultKey|runWrite'))));
  });

  group('import boundary', () {
    test('outside lib/core/vault the vault is reached only through the '
        'session, SecureVault, status and KeyedMutex', () {
      final bad = <String>[];
      for (final e in _libFiles().entries) {
        if (e.key.startsWith('lib/core/vault/')) continue;
        for (final f in importViolations(
          e.key,
          e.value,
          defaultAllowed: _defaultAllowedImports,
          extraAllowed: _extraImports,
        )) {
          bad.add('${e.key} imports core/vault/$f');
        }
      }
      expect(
        bad,
        isEmpty,
        reason:
            'The vault is opened, closed and wiped by VaultSession only; '
            'depend on vault_session.dart / secure_vault.dart instead:\n'
            '${bad.join('\n')}',
      );
    });

    test('no allowlist entry names a private implementation file', () {
      for (final extras in _extraImports.values) {
        expect(extras.intersection(_vaultPrivate.toSet()), isEmpty);
      }
      expect(
        _defaultAllowedImports.intersection(_vaultPrivate.toSet()),
        isEmpty,
      );
      // Whatever files exist under the private name patterns are not public.
      final patterned = {
        for (final k in _libFiles().keys)
          if (k.startsWith('lib/core/vault/') &&
              RegExp(r'/(vault_database|vault_cipher\w*|vault_open\w*)\.dart$')
                  .hasMatch(k))
            k.substring('lib/core/vault/'.length),
      };
      expect(
        patterned,
        containsAll(
          _vaultPrivate.where(
            (f) =>
                f.startsWith('vault_database') ||
                f.startsWith('vault_cipher_') ||
                f.startsWith('vault_open_'),
          ),
        ),
      );
      expect(_defaultAllowedImports.intersection(patterned), isEmpty);
      // vault_records.dart is the one public implementation-layer file.
      expect(_defaultAllowedImports, contains('vault_records.dart'));
    });

    test('self-test: each private file is flagged, in both import forms', () {
      for (final f in _vaultPrivate) {
        expect(
          importViolations(
            'lib/features/keys/domain/x.dart',
            "import '../../../core/vault/$f';",
            defaultAllowed: _defaultAllowedImports,
            extraAllowed: _extraImports,
          ),
          [f],
          reason: f,
        );
        expect(
          importViolations(
            'lib/features/x/y.dart',
            "import 'package:dzeroth/core/vault/$f';",
            defaultAllowed: _defaultAllowedImports,
            extraAllowed: _extraImports,
          ),
          [f],
          reason: f,
        );
      }
      // A conditional import spanning lines and an export are read too.
      expect(
        importViolations(
          'lib/core/x.dart',
          "import 'a.dart'\n    if (dart.library.io) '../core/vault/open/vault_open_io.dart';",
          defaultAllowed: _defaultAllowedImports,
          extraAllowed: _extraImports,
        ),
        ['open/vault_open_io.dart'],
      );
      expect(
        importViolations(
          'lib/core/x.dart',
          "export 'vault/db/vault_database.dart';",
          defaultAllowed: _defaultAllowedImports,
          extraAllowed: _extraImports,
        ),
        ['db/vault_database.dart'],
      );
      // The records file is public: importable from anywhere, in both forms.
      for (final src in [
        "import '../../../core/vault/vault_records.dart';",
        "import 'package:dzeroth/core/vault/vault_records.dart';",
      ]) {
        expect(
          importViolations(
            'lib/features/messages/domain/x.dart',
            src,
            defaultAllowed: _defaultAllowedImports,
            extraAllowed: _extraImports,
          ),
          isEmpty,
          reason: src,
        );
      }
      // An allowed one and a comment mentioning a private one are not.
      expect(
        importViolations(
          'lib/features/x/y.dart',
          "// import 'package:dzeroth/core/vault/db/vault_database.dart';\n"
              "import 'package:dzeroth/core/vault/vault_session.dart';",
          defaultAllowed: _defaultAllowedImports,
          extraAllowed: _extraImports,
        ),
        isEmpty,
      );
      // bootstrap's extras do not extend to another file.
      expect(
        importViolations(
          'lib/app/other.dart',
          "import '../core/vault/open/vault_open.dart';",
          defaultAllowed: _defaultAllowedImports,
          extraAllowed: _extraImports,
        ),
        ['open/vault_open.dart'],
      );
    });
  });

  group('destructive calls belong to the session', () {
    test('wipe/destroy/delete-key are referenced only in lib/core/vault', () {
      final bad = <String>[];
      for (final e in _libFiles().entries) {
        if (e.key.startsWith('lib/core/vault/')) continue;
        for (final r in destructiveReferences(
          e.value,
          exemptSnippets: _destructiveWiring[e.key] ?? const [],
        )) {
          bad.add('${e.key}: $r');
        }
      }
      expect(
        bad,
        isEmpty,
        reason:
            'Wipes belong to the session: only VaultSession decides to erase '
            'a vault file or its key (a wrong wipe destroys the user\'s '
            'message history). Ask the session; do not wipe from here.\n'
            '${bad.join('\n')}',
      );
    });

    test('the exempt wiring in bootstrap still exists exactly once', () {
      final src = File('lib/app/bootstrap.dart').readAsStringSync();
      for (final s in _destructiveWiring['lib/app/bootstrap.dart']!) {
        expect(
          RegExp(s.split(RegExp(r'\s+')).map(RegExp.escape).join(r'\s*'))
              .allMatches(stripSource(src, keepStrings: false))
              .length,
          1,
          reason: s,
        );
      }
    });

    test('self-test: calls, tear-offs and method forms are flagged', () {
      for (final bad in [
        'await wipeVaultFile(uid: u);',
        'await vault_open.wipeVaultFileForAlias(alias: a);',
        'final f = deleteVaultKey;',
        'await deleteVaultKeyForAlias(alias: a);',
        'await wipeVaultDatabase(db);', // B-M2: any wipeVault* name
        'await vault_open.wipeVaultSomethingNew();',
        'await vault.wipe();',
        'await vault?.wipe();',
        'await cipher.destroy();',
        'final w = vault.wipe;',
      ]) {
        expect(destructiveReferences(bad), isNotEmpty, reason: bad);
      }
      // Comments and string text are not references; the exempt wiring is
      // removed only when it matches exactly.
      expect(
        destructiveReferences("// vault.wipe()\nfinal s = 'wipeVaultFile';"),
        isEmpty,
      );
      final wired =
          'VaultSession(\n  wipeVaultFile: vault_open.wipeVaultFileForAlias,\n);';
      expect(
        destructiveReferences(
          wired,
          exemptSnippets: ['wipeVaultFile: vault_open.wipeVaultFileForAlias,'],
        ),
        isEmpty,
      );
      expect(
        destructiveReferences(
          '$wired\nawait wipeVaultFileForAlias(alias: a);',
          exemptSnippets: ['wipeVaultFile: vault_open.wipeVaultFileForAlias,'],
        ),
        isNotEmpty,
      );
    });
  });

  group('who may end or reset the vault session (B-M1)', () {
    test('each destructive session entry point is referenced only by its '
        'owner outside lib/core/vault', () {
      final bad = <String>[];
      for (final e in _libFiles().entries) {
        if (e.key.startsWith('lib/core/vault/')) continue;
        for (final name in _entryViolations(e.key, e.value)) {
          bad.add('${e.key}: $name');
        }
      }
      expect(
        bad,
        isEmpty,
        reason:
            'Only the session wiring ends the vault session '
            '(onSessionEnded), only bootstrap forwards an account deletion '
            '(noteAccountDeleted), and nothing calls '
            'resetByUser yet (a UI plan must update this '
            'guard). Each can wipe a vault.\n${bad.join('\n')}',
      );
    });

    test('each owner still references its entry point exactly once', () {
      for (final e in _sessionEntryOwners.entries) {
        final owner = e.value;
        if (owner == null) continue;
        expect(memberReferences(File(owner).readAsStringSync(), {e.key}), [
          e.key,
        ], reason: '$owner: ${e.key}');
      }
    });

    test('the exempt same-named member still exists exactly once', () {
      for (final e in _sessionEntryExempt.entries) {
        final text = stripSource(
          File(e.key).readAsStringSync(),
          keepStrings: false,
        );
        for (final s in e.value) {
          expect(
            RegExp(s.split(RegExp(r'\s+')).map(RegExp.escape).join(r'\s*'))
                .allMatches(text)
                .length,
            1,
            reason: '${e.key}: $s',
          );
        }
      }
    });

    test('self-test: calls, null-aware calls, cascades and tear-offs are '
        'flagged; comments, strings, declarations and exempt snippets not', () {
      final names = _sessionEntryOwners.keys.toSet();
      for (final bad in [
        'await session.onSessionEnded(uid, SessionEnd.userSignedOut);',
        'unawaited(vaultSession?.onSessionEnded(a, b));',
        'final f = vaultSession.noteAccountDeleted;',
        'session..resetByUser();',
        'await s.resetByUser();',
      ]) {
        expect(memberReferences(bad, names), isNotEmpty, reason: bad);
      }
      for (final ok in [
        '// vaultSession.onSessionEnded(a, b)',
        "final s = 'x.resetByUser()';",
        'void noteAccountDeleted(String uid) {}',
      ]) {
        expect(memberReferences(ok, names), isEmpty, reason: ok);
      }
      expect(
        memberReferences(
          '_auth.noteAccountDeleted(uid);',
          names,
          exemptSnippets: ['_auth.noteAccountDeleted('],
        ),
        isEmpty,
      );
      expect(
        memberReferences(
          '_auth.noteAccountDeleted(uid); vaultSession.noteAccountDeleted(u);',
          names,
          exemptSnippets: ['_auth.noteAccountDeleted('],
        ),
        ['noteAccountDeleted'],
      );
      // An owner's allowance covers its own entry point in its own file
      // only; the exempt snippet only in its own file.
      const end = 'unawaited(vaultSession?.onSessionEnded(a, b));';
      expect(_entryViolations('lib/app/session_wiring.dart', end), isEmpty);
      expect(_entryViolations('lib/app/other.dart', end), ['onSessionEnded']);
      expect(
        _entryViolations(
          'lib/app/session_wiring.dart',
          'vaultSession.noteAccountDeleted(u);',
        ),
        ['noteAccountDeleted'],
      );
      expect(
        _entryViolations(
          'lib/app/bootstrap.dart',
          'session.onSessionEnded(a);',
        ),
        ['onSessionEnded'],
      );
      expect(
        _entryViolations('lib/app/bootstrap.dart', 'x.noteAccountDeleted(u);'),
        isEmpty,
      );
      expect(
        _entryViolations('lib/app/other.dart', '_auth.noteAccountDeleted(u);'),
        ['noteAccountDeleted'],
      );
      expect(
        _entryViolations(
          'lib/features/account/presentation/bloc/account_cubit.dart',
          '_auth.noteAccountDeleted(u);',
        ),
        isEmpty,
      );
      expect(
        _entryViolations('lib/app/bootstrap.dart', 'session.resetByUser();'),
        ['resetByUser'],
      );
    });
  });

  group('vault debug hooks are never set by app code (A-M7)', () {
    test('no file under lib/ assigns a vault debug* top-level (only the '
        'pinned declaration initializers)', () {
      final found = <String, Map<String, int>>{};
      for (final e in _libFiles().entries) {
        for (final name in assignmentsTo(e.value, _vaultDebugHooks)) {
          final counts = found.putIfAbsent(e.key, () => {});
          counts[name] = (counts[name] ?? 0) + 1;
        }
      }
      expect(
        found,
        _vaultDebugHookDeclarations,
        reason:
            'The vault debug hooks are for tests only; app code never sets '
            'them. The only `=` allowed is each declaration\'s own '
            'initializer.',
      );
    });

    test('every listed hook is still declared in lib/core/vault (the list '
        'is not stale)', () {
      final vault = [
        for (final e in _libFiles().entries)
          if (e.key.startsWith('lib/core/vault/'))
            stripSource(e.value, keepStrings: false),
      ].join('\n');
      for (final name in _vaultDebugHooks) {
        expect(
          RegExp(r'\b' + RegExp.escape(name) + r'\b').hasMatch(vault),
          isTrue,
          reason: name,
        );
      }
    });

    test('self-test: every assignment form is counted (declarations too, '
        'which the real-tree test pins); reads and comments are not', () {
      for (final bad in [
        'debugFailWebVaultKeyCheck = true;',
        'void f() { debugLocksProvider = () => null; }',
        'web.debugCorruptWebVaultReadBack = true;',
        "x..debugWebCryptoKeyConstructorName = 'Other';",
        'debugBeforeWebVaultKeyDelete ??= () {};',
        'final f = () => debugFailWebVaultKeyCheck = true;',
        'if (kDebugMode) debugFailWebVaultKeyCheck = true;',
        'if (a) {} else debugLocksProvider = f;',
        'switch (x) { case 1: debugCorruptWebVaultReadBack = true; }',
        "String g() { return debugWebCryptoKeyConstructorName = 'x'; }",
        'debugFailWebVaultKeyCheck |= true;',
        'debugFailWebVaultKeyCheck ^= true;',
        'debugFailWebVaultKeyCheck &= false;',
        'debugFailWebVaultKeyCheck ??= y;',
        '(debugFailWebVaultKeyCheck, _) = (true, 0);',
        '(a, debugCorruptWebVaultReadBack) = f();',
      ]) {
        expect(assignmentsTo(bad, _vaultDebugHooks), isNotEmpty, reason: bad);
      }
      // A declaration initializer counts once; the real tree pins exactly
      // those, so a second `=` in the declaring file is still caught.
      expect(
        assignmentsTo(
          'bool debugFailWebVaultKeyCheck = false;',
          _vaultDebugHooks,
        ),
        ['debugFailWebVaultKeyCheck'],
      );
      expect(
        assignmentsTo(
          'bool debugFailWebVaultKeyCheck = false;\n'
          'void f() { if (x) debugFailWebVaultKeyCheck = true; }',
          _vaultDebugHooks,
        ),
        ['debugFailWebVaultKeyCheck', 'debugFailWebVaultKeyCheck'],
      );
      for (final ok in [
        'void Function()? debugBeforeWebVaultKeyDelete;',
        'if (debugFailWebVaultKeyCheck) throw StateError("x");',
        'final same = debugCorruptWebVaultReadBack == true;',
        'final other = debugCorruptWebVaultReadBack != true;',
        'final g = () => debugLocksProvider();',
        '// debugFailWebVaultKeyCheck = true;',
        "final s = 'debugFailWebVaultKeyCheck = true';",
        'final xdebugFailWebVaultKeyCheck = true;',
        'final g = (debugLocksProvider) => 1;',
        'final h = (debugLocksProvider, a) == b;',
      ]) {
        expect(assignmentsTo(ok, _vaultDebugHooks), isEmpty, reason: ok);
      }
    });
  });

  group('no sensitive logging', () {
    test('vault, keys, crypto and message-codec code prints nothing and '
        'reports no secret names', () {
      final bad = <String>[];
      for (final e in _loggingFiles().entries) {
        final src = withoutSnippets(e.value, _loggingExempt[e.key] ?? const []);
        for (final v in loggingViolations(src)) {
          bad.add('${e.key}: $v');
        }
      }
      // Each exemption is still needed.
      for (final e in _loggingExempt.entries) {
        expect(
          loggingViolations(_libFiles()[e.key]!),
          isNotEmpty,
          reason: '${e.key}: the exemption is no longer needed',
        );
      }
      expect(
        bad,
        isEmpty,
        reason:
            'Do not print, log or report a value named like a key, state, '
            'content, sealed data, ciphertext, device id or uid. Report a '
            'fixed step name instead (VaultSessionError / DeviceKeysError).\n'
            '${bad.join('\n')}',
      );
    });

    test('self-test: prints and secret-named arguments are flagged', () {
      for (final bad in [
        "print('hi');",
        "debugPrint('hi');",
        'reportUnexpectedError(e, stack, state);',
        'reportUnexpectedError(deviceId, stack);',
        '_report(vault.uid, stack);',
        '_onUnexpectedError?.call(plaintext, stack);',
        r"_log.warning('failed $storageKey');",
        r"_log.info('x ${sealedBytes.length}');",
        "Logger('x').severe(ciphertext);",
        '_report(contentFor(id), stack);',
        // The message layer's secret names.
        '_report(commit, stack);',
        '_report(welcomeBytes, stack);',
        // One case per new fragment, each name containing ONLY that fragment
        // (no 'key', 'commit', ...), so deleting a fragment fails its case.
        "_log.warning('x \$pendingOps');",
        'reportUnexpectedError(initBytes, stack);',
        '_report(digest, stack);',
        "Logger('x').info(payload);",
        // 'reportkey' is covered by 'key' already; this case holds either way.
        'reportUnexpectedError(reportKey, stack);',
        // The pipeline's names (plan 5a Task 15), one fragment each.
        "_log.info('x \$text');",
        '_report(sharedPostId, stack);',
        '_report(conversationId, stack);',
        "_log.fine('\${messageId}');",
        '_report(peerUserId, stack);',
        '_report(signatureKey, stack);',
        '_report(keyPackage, stack);',
        '_report(row.ciphertext, stack);',
        // The pipeline's own reporters and dart:developer's log.
        "_reportIfBug(e, s, 'x\$conversationId');",
        '_reportBug(plaintext);',
        'log(text);',
        'developer.log(messageId);',
        // Every other sink (Task 15 fix round, SA L5).
        'Logger.root.info(text);',
        'final l = Logger(\'x\'); l.info(text);',
        'Logger audit; audit.fine(messageId);',
        'searchLog.warning(query.text);',
        'logger.d(messageId);',
        '_portLogger.e(conversationId);',
        'reportPortError(conversationId, stack);',
        'FlutterError.reportError(FlutterErrorDetails(exception: text));',
        'FirebaseCrashlytics.instance.recordError(text, stack);',
        'crashlytics.recordError(content, stack);',
        'FirebaseCrashlytics.instance.log(messageId);',
      ]) {
        expect(loggingViolations(bad), isNotEmpty, reason: bad);
      }
      for (final ok in [
        "_report('keyMismatch', stack);",
        '_report(step, stack);',
        '_onUnexpectedError?.call(VaultSessionError(step), stack);',
        'reportUnexpectedError(const DeviceKeysError(step), StackTrace.current);',
        'reportUnexpectedError(VaultKeyException(failure), stack);',
        'void _report(String step, StackTrace stack) => null;',
        '// print(state)',
        "_reportIfBug(e, s, 'commit.send');",
        'void _reportIfBug(Object e, StackTrace s, String step) {}',
        "_log.info('textless');",
      ]) {
        expect(loggingViolations(ok), isEmpty, reason: ok);
      }
    });

    test('self-test: the scope covers crypto and the message codec, not the '
        'generated bridge or other features', () {
      for (final p in [
        'lib/core/vault/secure_vault.dart',
        'lib/features/keys/domain/device_keys_service.dart',
        'lib/core/crypto/guarded_crypto_engine.dart',
        'lib/core/crypto/mls_pair.dart',
        'lib/features/messages/domain/e2ee/sender/message_content_codec.dart',
        'lib/features/messages/presentation/e2ee/encryption_status_card.dart',
        'lib/features/messages/domain/message_search.dart',
        'lib/features/messages/presentation/bloc/message_search_cubit.dart',
        'lib/features/messages/presentation/widgets/message_search_panel.dart',
        'lib/app/e2ee_wiring.dart',
      ]) {
        expect(_inLoggingScope(p), isTrue, reason: p);
      }
      for (final f in _extraLoggingFiles) {
        expect(_libFiles().containsKey(f), isTrue, reason: '$f is gone');
      }
      for (final p in [
        'lib/core/crypto/frb_generated/api.dart',
        'lib/features/messages/data/messaging_repository.dart',
        'lib/features/posts/domain/post.dart',
      ]) {
        expect(_inLoggingScope(p), isFalse, reason: p);
      }
    });
  });

  group('web integers (no 64-bit ByteData accessors)', () {
    test('lib/ outside gen and frb_generated has no set/get Int64/Uint64', () {
      final bad = <String>[];
      for (final e in _handWrittenLib().entries) {
        for (final a in wideIntAccessors(e.value)) {
          bad.add('${e.key}: $a');
        }
      }
      expect(
        bad,
        isEmpty,
        reason:
            'On the web an int is a double; setUint64/getUint64/setInt64/'
            'getInt64 lose bits past 2^53. Use Int64 or a range-checked '
            '53-bit value.\n${bad.join('\n')}',
      );
    });

    test('self-test: the generated-code exclusions, and nothing else', () {
      for (final p in [
        'lib/gen/dzeroth/messaging/v1/messaging.pb.dart',
        'lib/core/crypto/frb_generated/api.dart',
        'lib/core/vault/db/vault_database.g.dart',
        'lib/features/x/y.freezed.dart',
      ]) {
        expect(_isGenerated(p), isTrue, reason: p);
      }
      for (final p in [
        'lib/core/crypto/mls_pair.dart',
        'lib/core/crypto/native_crypto_engine.dart',
        'lib/generated_name.dart',
        'lib/core/vault/vault_records.dart',
      ]) {
        expect(_isGenerated(p), isFalse, reason: p);
      }
    });

    test('the scans still see files under crypto and the message codec', () {
      final logging = _loggingFiles().keys;
      expect(
        logging.where(
          (k) =>
              k.startsWith('lib/core/crypto/') &&
              !k.startsWith('lib/core/crypto/frb_generated/'),
        ),
        isNotEmpty,
      );
      expect(
        logging.where(
          (k) => k.startsWith('lib/features/messages/domain/e2ee/'),
        ),
        isNotEmpty,
      );
      expect(
        _handWrittenLib().keys.where((k) => k.startsWith('lib/core/crypto/')),
        isNotEmpty,
      );
    });

    test(
      'self-test: each accessor is flagged, comments and strings are not',
      () {
        for (final bad in [
          'data.setUint64(0, v);',
          'final x = bd.getUint64(8);',
          'bd.setInt64(0, v, Endian.big);',
          'return view.getInt64(0);',
          'final f = bd.getInt64;',
        ]) {
          expect(wideIntAccessors(bad), isNotEmpty, reason: bad);
        }
        for (final ok in [
          '// bd.setUint64(0, v)',
          "final s = 'getInt64';",
          'data.setUint32(0, v); data.getInt32(0);',
          'final v = Int64(3);',
        ]) {
          expect(wideIntAccessors(ok), isEmpty, reason: ok);
        }
      },
    );
  });

  group('vault schema is pinned', () {
    final src = File('lib/core/vault/db/vault_database.dart')
        .readAsStringSync();

    test('kVaultSchemaVersion is 3 and vaultTables has the fourteen tables', () {
      expect(vaultSchemaVersion(src), 3);
      final tables = vaultTableNames(src);
      expect(tables, hasLength(14));
      expect(tables, containsAll(['vaultMedia', 'vaultMediaSends', 'vaultSearch']));
      expect(tables, contains('vaultTranscripts'));
      expect(tables.toSet(), hasLength(14));
      expect(tables, contains('vaultGroups'));
      expect(tables, contains('vaultGroupStates'));
    });

    test('self-test: a changed version or table list is seen', () {
      expect(vaultSchemaVersion('const int kVaultSchemaVersion = 3;'), 3);
      expect(vaultSchemaVersion('// const int kVaultSchemaVersion = 2;'), null);
      expect(vaultSchemaVersion('const int other = 2;'), null);
      final nine =
          'List<TableInfo> get vaultTables => [ a, b, c, d, e, f, g, h, i ];';
      expect(vaultTableNames(nine), hasLength(9));
      expect(
        vaultTableNames('get vaultTables => [vaultGroups, /* x */ vaultMeta];'),
        ['vaultGroups', 'vaultMeta'],
      );
      expect(vaultTableNames('final nothing = 1;'), isEmpty);
    });
  });

  group('no printable secrets', () {
    test('only the pinned vault, keys, MlsPair and message-pipeline types '
        'define toString', () {
      expect(
        _toStringScanned(_libFiles()),
        _allowedToStrings,
        reason:
            'A toString on a vault type must print ids, counts or names only. '
            'If this is a new or changed one, check it shows no key, state, '
            'content or ciphertext, then pin it in _allowedToStrings. '
            '(The drift row classes in vault_database.g.dart print their '
            'sealed columns, which are ciphertext at rest; they never leave '
            'lib/core/vault because vault_database.dart is import-guarded.)',
      );
    });

    test('self-test: a new or changed toString is seen', () {
      final d = toStringDeclarations(
        'class StoredMessage {\n'
        '  String toString() => \'StoredMessage(\$content)\';\n'
        '}\n'
        'class Other {\n'
        '  @override\n'
        '  String toString() {\n    return \'x\';\n  }\n'
        '}\n',
      );
      expect(d.keys, ['StoredMessage', 'Other']);
      expect(d['StoredMessage'], "=> 'StoredMessage(\$content)';");
      expect(
        d['StoredMessage'],
        isNot(
          _allowedToStrings['lib/core/vault/vault_models.dart']!['StoredMessage'],
        ),
      );
    });

    test(
      'self-test: a toString planted in a new pipeline file, or a '
      'changed E2eePipelineError / ConversationCryptoState body, is seen',
      () {
        const types =
            'lib/features/messages/domain/e2ee/pipeline/e2ee_types.dart';
        // A new file in the directory (13b's port implementation, say) lands
        // in the scan, because the scan is by directory, and changes what it
        // finds; one outside the scanned layers does not.
        const newFile = 'lib/features/messages/domain/e2ee/new_port_impl.dart';
        const planted =
            'class EncryptedMessagingImpl {\n'
            '  @override\n'
            '  toString() => \'Impl(\$conversationId)\';\n'
            '}\n';
        final real = _libFiles();
        final withNew = _toStringScanned({...real, newFile: planted});
        expect(withNew[newFile], {
          'EncryptedMessagingImpl': "=> 'Impl(\$conversationId)';",
        });
        expect(withNew, isNot(_toStringScanned(real)));
        expect(
          _toStringScanned({
            ...real,
            'lib/features/posts/domain/x.dart': planted,
          }),
          _toStringScanned(real),
        );
        final changed = toStringDeclarations(
          'class E2eePipelineError {\n'
          '  String toString() => \'E2eePipelineError(\$step, \$detail)\';\n'
          '}\n'
          'class ConversationCryptoState {\n'
          '  String toString() => \'ConversationCryptoState(\$peerUserId)\';\n'
          '}\n',
        );
        for (final c in ['E2eePipelineError', 'ConversationCryptoState']) {
          expect(changed[c], isNotNull, reason: c);
          expect(changed[c], isNot(_allowedToStrings[types]![c]), reason: c);
        }
      },
    );
  });

  group('secret-carrying types define no toString', () {
    test('the named types, RemovalQueue*, the port file\'s types and every '
        'ThreadEntry subtype have none, anywhere in lib/', () {
      final port = _portTypes();
      final bad = <String>[
        // A generated toString (freezed) on a guarded type counts too.
        ..._generatedToStringViolations(_libFiles(), port),
      ];
      for (final e in _handWrittenLib().entries) {
        for (final c in toStringDeclarations(e.value).keys) {
          if (_noToStringViolation(c, port: port)) bad.add('${e.key}: $c');
        }
      }
      expect(
        bad,
        isEmpty,
        reason:
            'These types hold keys, state, content or wire bytes; the '
            'default toString prints none of it. Do not define one.\n'
            '${bad.join('\n')}',
      );
    });

    test('every named type is still declared (the list is not stale)', () {
      final all = _handWrittenLib().values
          .map((s) => stripSource(s, keepStrings: false))
          .join('\n');
      for (final c in [
        ..._noToStringTypes,
        'RemovalQueueEntry',
        'RemovalQueue',
      ]) {
        expect(
          RegExp(r'\bclass\s+' + c + r'\b').hasMatch(all),
          isTrue,
          reason: c,
        );
      }
      // The port's named types are declared in the port file, and every
      // ThreadEntry subtype is found as one.
      final port = _portTypes();
      expect(
        _declaredClasses(_libFiles()[_portFile]!),
        containsAll(_namedPortTypes),
      );
      expect(port, containsAll(_namedPortTypes));
      expect(port, containsAll(['DecryptedMessage', 'SystemLineEntry']));
    });

    test('self-test: a planted toString on a port type, a new port type or '
        'an indirect ThreadEntry subtype is seen', () {
      // A type added to the port file is covered without a list change.
      expect(
        _declaredClasses(
          'final class ThreadEntry {}\nfinal class BrandNewPortType {}\n'
          '// class InAComment {}\n',
        ),
        {'ThreadEntry', 'BrandNewPortType'},
      );
      // Mixins, enums, extension types and `class X = A with B;` too.
      expect(
        _declaredClasses(
          'mixin M on ThreadEntry {}\nenum E { a }\n'
          'extension type T(int v) {}\nclass X = A with B;\n',
        ),
        {'M', 'E', 'T', 'X'},
      );
      final subs = _subtypesOf(
        {'ThreadEntry'},
        [
          'final class A extends ThreadEntry {}',
          'final class B extends A {}',
          'final class C implements ThreadEntry, Other {}',
          'final class D extends Unrelated {}',
          'mixin M on ThreadEntry {}',
          'enum K implements ThreadEntry { a }',
          'extension type T(int v) implements ThreadEntry {}',
          'class W = Object with M;',
        ],
      );
      expect(subs, {'A', 'B', 'C', 'M', 'K', 'T', 'W'});
      // A generated (freezed) toString on a guarded type is seen; on another
      // type it is not.
      const gen =
          'mixin _\$OutgoingRow {\n  @override\n  String toString() {\n'
          "    return 'OutgoingRow(text: \$text)';\n  }\n}\n";
      expect(
        _generatedToStringViolations({'lib/x.freezed.dart': gen}, const {}),
        ['lib/x.freezed.dart: OutgoingRow'],
      );
      expect(
        _generatedToStringViolations({
          'lib/x.freezed.dart': gen.replaceAll('OutgoingRow', 'PlainState'),
        }, const {}),
        isEmpty,
      );
      // A toString with no return type is seen.
      expect(
        toStringDeclarations(
          "class OutgoingRow {\n  toString() => '\$text';\n}",
        ).keys,
        ['OutgoingRow'],
      );
      final port = {..._namedPortTypes, ...subs, 'BrandNewPortType'};
      for (final c in port) {
        final d = toStringDeclarations(
          'class $c {\n  @override\n  String toString() => \'\$c(\$text)\';\n}\n',
        );
        expect(d.keys.where((k) => _noToStringViolation(k, port: port)), [
          c,
        ], reason: c);
        // Without the port set it is not flagged: the port set is the guard.
        expect(_noToStringViolation(c), isFalse, reason: c);
      }
    });

    test('self-test: a planted toString on each is seen', () {
      for (final c in [
        ..._noToStringTypes,
        'RemovalQueueEntry',
        'RemovalQueueX',
      ]) {
        final d = toStringDeclarations(
          'class $c {\n  @override\n  String toString() => \'\$c(\$state)\';\n}\n',
        );
        expect(d.keys.where(_noToStringViolation), [c], reason: c);
      }
      // A pinned one is not on the list.
      expect(_noToStringViolation('MlsPair'), isFalse);
      expect(_noToStringViolation('StoredMessage'), isFalse);
    });
  });

  group('no cache habits', () {
    test('the vault never caps messages or opens in memory', () {
      final bad = <String>[];
      for (final e in _vaultAndKeys().entries) {
        for (final h in cacheHabits(e.value)) {
          bad.add('${e.key}: $h');
        }
      }
      expect(
        bad,
        isEmpty,
        reason:
            'The vault is durable history, not a cache: no '
            'kMessagesPerConversation, no in-memory database.\n'
            '${bad.join('\n')}',
      );
    });

    test('self-test: each habit is flagged, comments are not', () {
      for (final bad in [
        'final n = kMessagesPerConversation;',
        'final e = inMemoryExecutor();',
        'NativeDatabase.memory()',
        'AppDatabase.keepingNothing()',
        'sessionMemoryExecutor(x)',
      ]) {
        expect(cacheHabits(bad), isNotEmpty, reason: bad);
      }
      expect(cacheHabits('/// e.g. `NativeDatabase.memory()`'), isEmpty);
    });
  });

  group('flag-off inertness stays pinned by tests', () {
    // A meta-test: these tests assert that with the flag off nothing is
    // opened, generated or sent. Brittle by design; if one is renamed, update
    // the name here, do not delete the test.
    String joined(String path) =>
        File(path)
            .readAsStringSync()
            .replaceAll(RegExp(r'''(['"])\s+\1'''), '');

    const pinned = {
      'test/core/vault/vault_session_test.dart':
          'no vault on this device, flag off or unknown, or unsupported: no '
          'collaborator is ever called',
      'test/features/keys/device_keys_service_test.dart':
          'no device in the vault, flag off or unknown: nothing is generated '
          'or sent',
      'test/features/keys/keys_repository_test.dart':
          'flag off and no vault on this device: nothing is sent and '
          'FeatureDisabled is thrown',
      // Plan 5a Task 13 (gate item 30): the pipeline's inertness test.
      'test/features/messages/domain/e2ee/pipeline/e2ee_pipeline_test.dart':
          'no vault on this device, flag off or unknown: no MLS call',
    };

    for (final e in pinned.entries) {
      test('${e.key} still has "${e.value}"', () {
        expect(
          RegExp(r'''\btest\(\s*['"]''' + RegExp.escape(e.value) + r'''['"]''')
              .hasMatch(joined(e.key)),
          isTrue,
          reason: 'Restore the flag-off inertness test in ${e.key}.',
        );
      });
    }
  });
}
