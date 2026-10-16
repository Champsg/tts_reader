// WebSocket streaming client with automatic reconnection.

import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:web_socket_channel/io.dart';

import '../config.dart';

enum WsEventType {
  connected,
  sessionState,
  chunkStarted,
  chunkReady,
  chunkError,
  progress,
  cancelled,
  serverError,
  ack,
  pong,
  unknown,
}

class WsEvent {
  const WsEvent(this.type, this.data);

  final WsEventType type;
  final Map<String, dynamic> data;
}

class WebSocketService {
  WebSocketService({
    required this.apiKey,
  });

  final String? apiKey;

  final StreamController<WsEvent> _events =
      StreamController<WsEvent>.broadcast();
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;
  String? _sessionId;
  bool _active = false;
  bool _connected = false;
  Duration _backoff = const Duration(seconds: 1);
  Timer? _reconnectTimer;

  Stream<WsEvent> get events => _events.stream;
  bool get isConnected => _connected;

  Future<void> connect(String sessionId) async {
    _sessionId = sessionId;
    _active = true;
    await _open();
  }

  Future<void> _open() async {
    if (!_active || _sessionId == null) return;
    try {
      final headers = (apiKey != null && apiKey!.isNotEmpty)
          ? {'Authorization': 'Bearer $apiKey'}
          : null;
      _channel = IOWebSocketChannel.connect(
        AppConfig.websocketUri(_sessionId!),
        headers: headers,
      );
      _connected = true;
      _backoff = const Duration(seconds: 1);
      _subscription = _channel!.stream.listen(
        _onData,
        onError: (Object _) => _onDisconnect(),
        onDone: _onDisconnect,
        cancelOnError: true,
      );
      _events.add(const WsEvent(WsEventType.connected, {}));
    } catch (_) {
      _onDisconnect();
    }
  }

  void _onData(dynamic raw) {
    if (raw is! String) return;
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      _events.add(WsEvent(_mapType(json['type'] as String? ?? ''), json));
    } catch (_) {
      // Ignore malformed frames; the reconnect logic keeps the stream alive.
    }
  }

  void _onDisconnect() {
    if (!_active) return;
    _connected = false;
    try {
      _subscription?.cancel();
    } catch (_) {}
    _subscription = null;
    try {
      _channel?.sink.close();
    } catch (_) {}
    _channel = null;
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(_backoff, () {
      _backoff = Duration(
        milliseconds: (_backoff.inMilliseconds * 2)
            .clamp(1000, 30000),
      );
      _open();
    });
  }

  WsEventType _mapType(String type) {
    switch (type) {
      case 'session_state':
        return WsEventType.sessionState;
      case 'chunk_started':
        return WsEventType.chunkStarted;
      case 'chunk_ready':
        return WsEventType.chunkReady;
      case 'chunk_error':
        return WsEventType.chunkError;
      case 'progress':
        return WsEventType.progress;
      case 'cancelled':
        return WsEventType.cancelled;
      case 'error':
        return WsEventType.serverError;
      case 'ack':
        return WsEventType.ack;
      case 'pong':
        return WsEventType.pong;
      default:
        return WsEventType.unknown;
    }
  }

  void send(Map<String, dynamic> message) {
    if (!_connected || _channel == null) return;
    try {
      _channel!.sink.add(jsonEncode(message));
    } catch (_) {}
  }

  void sendPrefetch(int count) {
    send({'type': 'prefetch', 'count': count});
  }

  void sendJump(int sequence) {
    send({'type': 'jump', 'sequence': sequence});
  }

  Future<void> disconnect() async {
    _active = false;
    _reconnectTimer?.cancel();
    try {
      await _subscription?.cancel();
    } catch (_) {}
    try {
      await _channel?.sink.close();
    } catch (_) {}
    _subscription = null;
    _channel = null;
    _connected = false;
  }

  Future<void> dispose() async {
    await disconnect();
    await _events.close();
  }
}
