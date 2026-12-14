import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

/// Opaque real-time event received over `/ws/messaging`.
class RealtimeEvent {
  const RealtimeEvent({
    required this.type,
    this.conversationId = '',
    this.messageId = '',
    this.mlsGen = 0,
    this.mlsEpoch = 0,
    this.peerUid = '',
    this.typing = false,
    this.online = false,
    this.lastSeenUnixMs = 0,
  });

  factory RealtimeEvent.fromJson(Map<String, Object?> m) => RealtimeEvent(
    type: (m['type'] as String?) ?? '',
    conversationId: (m['conversation_id'] as String?) ?? '',
    messageId: (m['message_id'] as String?) ?? '',
    mlsGen: (m['mls_gen'] as num?)?.toInt() ?? 0,
    mlsEpoch: (m['mls_epoch'] as num?)?.toInt() ?? 0,
    peerUid: (m['peer_uid'] as String?) ?? '',
    typing: (m['typing'] as bool?) ?? false,
    online: (m['online'] as bool?) ?? false,
    lastSeenUnixMs: (m['last_seen_unix_ms'] as num?)?.toInt() ?? 0,
  );

  final String type;
  final String conversationId;
  final String messageId;
  final int mlsGen;
  final int mlsEpoch;
  final String peerUid;
  final bool typing;
  final bool online;
  final int lastSeenUnixMs;
}

/// Platform-agnostic WebSocket handle (implemented by dart:io on mobile and
/// browser WebSocket on web, or faked in unit tests).
abstract interface class RealtimeSocket {
  Stream<String> get messages;
  void send(String data);
  Future<void> close();
}

/// Manages a persistent `/ws/messaging` connection with HMAC ticket auth,
/// exponential backoff + jitter on disconnect, heartbeat pings, and ordered
/// dispatch of opaque MLS sync hints, typing indicators, and presence updates.
class RealtimeConnectionManager {
  RealtimeConnectionManager({
    required Future<String> Function() fetchTicket,
    required Future<RealtimeSocket> Function(Uri wsUri) connectSocket,
    required Uri baseHttpUri,
    required void Function(RealtimeEvent event) onSyncHint,
    void Function(RealtimeEvent event)? onTyping,
    void Function(RealtimeEvent event)? onPresence,
    Duration initialBackoff = const Duration(seconds: 1),
    Duration maxBackoff = const Duration(seconds: 30),
    Duration pingInterval = const Duration(seconds: 25),
    Random? random,
  }) : _fetchTicket = fetchTicket,
       _connectSocket = connectSocket,
       _baseHttpUri = baseHttpUri,
       _onSyncHint = onSyncHint,
       _onTyping = onTyping,
       _onPresence = onPresence,
       _initialBackoff = initialBackoff,
       _maxBackoff = maxBackoff,
       _pingInterval = pingInterval,
       _random = random ?? Random();

  final Future<String> Function() _fetchTicket;
  final Future<RealtimeSocket> Function(Uri wsUri) _connectSocket;
  final Uri _baseHttpUri;
  final void Function(RealtimeEvent event) _onSyncHint;
  final void Function(RealtimeEvent event)? _onTyping;
  final void Function(RealtimeEvent event)? _onPresence;
  final Duration _initialBackoff;
  final Duration _maxBackoff;
  final Duration _pingInterval;
  final Random _random;

  final ValueNotifier<bool> _connected = ValueNotifier<bool>(false);
  ValueListenable<bool> get isConnected => _connected;

  RealtimeSocket? _socket;
  StreamSubscription<String>? _sub;
  Timer? _reconnectTimer;
  Timer? _pingTimer;
  int _attempt = 0;
  int _connectEpoch = 0;
  bool _running = false;
  bool _disposed = false;

  Uri _wsUri(String ticket) {
    final scheme = _baseHttpUri.scheme == 'https' ? 'wss' : 'ws';
    return _baseHttpUri.replace(
      scheme: scheme,
      path: '/ws/messaging',
      queryParameters: {'ticket': ticket},
    );
  }

  /// Starts maintaining the WebSocket connection until [stop] or [dispose].
  void start() {
    if (_disposed || _running) return;
    _running = true;
    unawaited(_connect());
  }

  /// Sends an ephemeral typing indicator (never persisted on the server).
  void sendTyping({
    required String conversationId,
    required String peerUid,
    required bool typing,
  }) {
    final sock = _socket;
    if (sock == null || !_connected.value) return;
    try {
      sock.send(
        jsonEncode({
          'type': 'typing',
          'conversation_id': conversationId,
          'peer_uid': peerUid,
          'typing': typing,
        }),
      );
    } on Object {
      _handleDisconnect(_connectEpoch);
    }
  }

  Future<void> _connect() async {
    if (!_running || _disposed) return;
    final epoch = ++_connectEpoch;
    try {
      final ticket = await _fetchTicket();
      if (epoch != _connectEpoch || !_running || _disposed) return;
      final sock = await _connectSocket(_wsUri(ticket));
      if (epoch != _connectEpoch || !_running || _disposed) {
        await sock.close();
        return;
      }
      _socket = sock;
      _attempt = 0;
      _connected.value = true;
      _startPing(epoch);
      _sub = sock.messages.listen(
        _handleMessage,
        onError: (_) => _handleDisconnect(epoch),
        onDone: () => _handleDisconnect(epoch),
      );
    } on Object {
      _handleDisconnect(epoch);
    }
  }

  void _handleMessage(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, Object?>) return;
      final ev = RealtimeEvent.fromJson(decoded);
      switch (ev.type) {
        case 'message':
        case 'sync':
        case 'commit':
        case 'welcome':
          _onSyncHint(ev);
        case 'typing':
          _onTyping?.call(ev);
        case 'presence':
          _onPresence?.call(ev);
        case 'pong':
          break;
      }
    } catch (_) {
      // Ignore malformed frames.
    }
  }

  void _startPing(int epoch) {
    _pingTimer?.cancel();
    _pingTimer = Timer.periodic(_pingInterval, (_) {
      if (epoch != _connectEpoch) return;
      final sock = _socket;
      if (_connected.value && sock != null) {
        try {
          sock.send(jsonEncode({'type': 'ping'}));
        } on Object {
          _handleDisconnect(epoch);
        }
      }
    });
  }

  void _handleDisconnect(int epoch) {
    if (epoch != _connectEpoch) return;
    _pingTimer?.cancel();
    _pingTimer = null;
    unawaited(_sub?.cancel());
    _sub = null;
    final old = _socket;
    _socket = null;
    if (old != null) unawaited(old.close());
    if (_connected.value) _connected.value = false;
    if (!_running || _disposed) return;
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    _reconnectTimer?.cancel();
    final factor = 1 << (_attempt.clamp(0, 6));
    var delayMs = _initialBackoff.inMilliseconds * factor;
    if (delayMs > _maxBackoff.inMilliseconds) {
      delayMs = _maxBackoff.inMilliseconds;
    }
    // Add 0-25% jitter to prevent thundering herd on Cloud Run restarts.
    final jitter = (delayMs * 0.25 * _random.nextDouble()).round();
    _attempt++;
    _reconnectTimer = Timer(
      Duration(milliseconds: delayMs + jitter),
      () => unawaited(_connect()),
    );
  }

  Future<void> stop() async {
    _connectEpoch++;
    _running = false;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _pingTimer?.cancel();
    _pingTimer = null;
    await _sub?.cancel();
    _sub = null;
    final sock = _socket;
    _socket = null;
    if (sock != null) await sock.close();
    if (_connected.value) _connected.value = false;
  }

  Future<void> dispose() async {
    _disposed = true;
    await stop();
    _connected.dispose();
  }
}
