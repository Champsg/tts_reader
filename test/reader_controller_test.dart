import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tts_reader/controllers/reader_controller.dart';
import 'package:tts_reader/models/reading_session.dart';
import 'package:tts_reader/models/tts_chunk.dart';
import 'package:tts_reader/models/word_timing.dart';
import 'package:tts_reader/services/api_client.dart';
import 'package:tts_reader/services/audio_service.dart';
import 'package:tts_reader/services/session_store.dart';
import 'package:tts_reader/services/websocket_service.dart';

class FakeAudioService implements IAudioService {
  final StreamController<Duration> _position =
      StreamController<Duration>.broadcast();
  final StreamController<ProcessingState> _states =
      StreamController<ProcessingState>.broadcast();
  ProcessingState _state = ProcessingState.idle;
  bool _playing = false;
  double _positionMs = 0;
  int _base = 0;
  final Map<int, double> _durations = {};

  final List<int> addedSequences = [];
  final List<double> seekCalls = [];
  final Map<int, TTSChunkMetadata> _pending = {};
  final Map<int, Uint8List> _pendingBytes = {};
  int playCalls = 0;
  int pauseCalls = 0;

  @override
  Stream<Duration> get positionStream => _position.stream;

  @override
  Stream<ProcessingState> get processingStateStream => _states.stream;

  @override
  ProcessingState get processingState => _state;

  @override
  bool get isPlaying => _playing;

  @override
  bool get isStoppedAtEnd =>
      _state == ProcessingState.completed || _state == ProcessingState.idle;

  @override
  int get baseSequence => _base;

  @override
  int get currentSequence => _base;

  @override
  Duration get localPosition => Duration(milliseconds: _positionMs.round());

  @override
  double globalPositionMs() => _positionMs;

  @override
  double generatedEndMs() =>
      _durations.values.fold(0, (sum, d) => sum + d);

  @override
  List<int> orderedSequences() =>
      _durations.keys.toList()..sort();

  @override
  Future<void> addChunk(
    TTSChunkMetadata metadata,
    Uint8List audioBytes,
  ) async {
    if (addedSequences.contains(metadata.sequence)) return;
    if (metadata.sequence != _base + addedSequences.length) {
      // Out-of-order chunks are buffered until their predecessors arrive.
      _pending[metadata.sequence] = metadata;
      _pendingBytes[metadata.sequence] = audioBytes;
      return;
    }
    await _append(metadata, audioBytes);
    _flushPending();
  }

  Future<void> _append(
    TTSChunkMetadata metadata,
    Uint8List audioBytes,
  ) async {
    addedSequences.add(metadata.sequence);
    _durations[metadata.sequence] = (metadata.duration ?? 1.0) * 1000;
    // Mirror just_audio: the first chunk preloads (ready), later appends keep
    // the player's current state (playing/completed/idle) until play/seek.
    if (addedSequences.length == 1) {
      _setState(ProcessingState.ready);
    }
  }

  Future<void> _flushPending() async {
    var next = _base + addedSequences.length;
    while (_pending.containsKey(next)) {
      final metadata = _pending.remove(next)!;
      final bytes = _pendingBytes.remove(next)!;
      await _append(metadata, bytes);
      next++;
    }
  }

  @override
  Future<void> play() async {
    // Mirror the real player: play() on an empty playlist is a no-op.
    if (addedSequences.isEmpty) return;
    playCalls++;
    _playing = true;
    _setState(ProcessingState.ready);
  }

  @override
  Future<void> pause() async {
    pauseCalls++;
    _playing = false;
  }

  @override
  Future<void> setSpeed(double speed) async {}

  @override
  Future<void> seekToGlobalMs(double ms) async {
    seekCalls.add(ms);
    _positionMs = ms;
  }

  @override
  Future<void> reset(int baseSequence) async {
    _base = baseSequence;
    _durations.clear();
    _pending.clear();
    _pendingBytes.clear();
    _positionMs = 0;
    _playing = false;
    _setState(ProcessingState.idle);
  }

  @override
  Future<void> dispose() async {
    await _position.close();
    await _states.close();
  }

  void _setState(ProcessingState state) {
    _state = state;
    _states.add(state);
  }

  void emitPosition(Duration position) {
    _positionMs = position.inMilliseconds.toDouble();
    _position.add(position);
  }

  /// Simulates the real player reaching the end of the last appended chunk.
  void finishCurrentChunk() {
    _playing = false;
    _setState(ProcessingState.completed);
  }
}

class FakeApiClient extends ApiClient {
  FakeApiClient({required this.chunkCount}) : super(baseUrl: 'http://fake');

  final int chunkCount;
  int readyCount = 1;
  int metadataFetches = 0;

  List<TTSChunkSummary> get _chunks => List.generate(chunkCount, (i) {
        return TTSChunkSummary(
          chunkId: 's1_${i.toString().padLeft(5, '0')}',
          sequence: i,
          textStart: i * 40,
          textEnd: i * 40 + 40,
          wordStartIndex: i * 8,
          wordCount: 8,
          status: i < readyCount ? 'ready' : 'pending',
        );
      });

  @override
  Future<ReadingSession> createSession(
    String text, {
    String? voice,
    int startAtWord = 0,
  }) async {
    return ReadingSession(
      sessionId: 's1',
      voice: 'af_bella',
      status: 'active',
      totalWords: chunkCount * 8,
      totalChars: text.length,
      chunkCount: chunkCount,
      nextOffset: chunkCount,
      chunks: _chunks,
    );
  }

  @override
  Future<ChunkPage> fetchChunkPage(
    String sessionId, {
    int offset = 0,
    int limit = 200,
  }) async {
    final page = _chunks.where((c) => c.sequence >= offset).take(limit).toList();
    return ChunkPage(
      sessionId: sessionId,
      offset: offset,
      limit: limit,
      total: _chunks.length,
      nextOffset: null,
      chunks: page,
    );
  }

  @override
  Future<TTSChunkMetadata> fetchChunkMetadata(String chunkId) async {
    metadataFetches++;
    final sequence = int.parse(chunkId.split('_').last);
    final summary = _chunks[sequence];
    return TTSChunkMetadata(
      chunkId: chunkId,
      sessionId: 's1',
      sequence: sequence,
      status: 'ready',
      textStart: summary.textStart,
      textEnd: summary.textEnd,
      wordStartIndex: summary.wordStartIndex,
      duration: 2.0,
      words: List.generate(
        summary.wordCount,
        (i) => WordTiming(
          word: 'word$i',
          start: i * 0.2,
          end: i * 0.2 + 0.15,
          index: summary.wordStartIndex + i,
          originalStart: summary.textStart + i * 5,
          originalEnd: summary.textStart + i * 5 + 4,
        ),
      ),
      audioUrl: 'http://fake/audio',
    );
  }

  @override
  Future<Uint8List> downloadAudio(String chunkId) async => Uint8List(100);

  @override
  Future<SessionStatus> fetchSessionStatus(String sessionId) async {
    return SessionStatus(
      status: 'active',
      ready: readyCount,
      generating: 0,
      failed: 0,
      total: chunkCount,
    );
  }

  @override
  Future<void> cancelSession(String sessionId) async {}

  @override
  Future<void> pruneAudio(String sessionId, int beforeSequence) async {}
}

class FakeWebSocketService extends WebSocketService {
  FakeWebSocketService() : super(apiKey: null);

  final StreamController<WsEvent> _events =
      StreamController<WsEvent>.broadcast();
  int prefetchSent = 0;
  int? jumpSent;
  bool connected = false;

  @override
  Stream<WsEvent> get events => _events.stream;

  @override
  Future<void> connect(String sessionId) async {
    connected = true;
  }

  @override
  Future<void> disconnect() async {
    connected = false;
  }

  @override
  void sendPrefetch(int count) {
    prefetchSent = count;
  }

  @override
  void sendJump(int sequence) {
    jumpSent = sequence;
  }

  void emit(WsEvent event) {
    _events.add(event);
  }

  Future<void> close() => _events.close();
}

Future<ReaderController> makeController(
  FakeApiClient api,
  FakeWebSocketService ws,
  FakeAudioService audio,
) async {
  final store = SessionStore(await SharedPreferences.getInstance());
  final controller = ReaderController(
    api: api,
    websocket: ws,
    audio: audio,
    store: store,
  );
  await controller.init();
  return controller;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('resumes automatically when the next chunk arrives after completion',
      () async {
    final api = FakeApiClient(chunkCount: 2);
    final ws = FakeWebSocketService();
    final audio = FakeAudioService();
    final controller = await makeController(api, ws, audio);

    await controller.startNewDocument(
      'word word word word word word word word. '
      'word word word word word word word word.',
      autoPlay: true,
    );

    ws.emit(const WsEvent(WsEventType.chunkReady, {'sequence': 0}));
    await Future<void>.delayed(const Duration(milliseconds: 30));

    expect(audio.addedSequences, contains(0));
    expect(controller.isPlaying, isTrue,
        reason: 'first chunk should start playing right away');

    // Playback progressed: the app must slide the server's generation window.
    audio.emitPosition(const Duration(seconds: 1));
    await Future<void>.delayed(Duration.zero);
    expect(ws.jumpSent, 1,
        reason: 'the generation window must advance with playback');

    // Chunk 0 finishes while chunk 1 is still being generated.
    audio.finishCurrentChunk();
    await Future<void>.delayed(Duration.zero);
    expect(controller.isBuffering, isTrue);

    final playCallsBefore = audio.playCalls;
    ws.emit(const WsEvent(WsEventType.chunkReady, {'sequence': 1}));
    await Future<void>.delayed(const Duration(milliseconds: 30));

    expect(audio.addedSequences, contains(1));
    expect(audio.playCalls, greaterThan(playCallsBefore),
        reason: 'playback must restart when the next chunk is appended');
    expect(audio.seekCalls, isNotEmpty,
        reason: 'it must seek to the start of the new chunk before resuming');
    expect(audio.seekCalls.last, closeTo(2000, 1),
        reason: 'chunk 1 starts at the end of chunk 0 (2s)');
    expect(controller.isPlaying, isTrue);

    controller.dispose();
    await ws.close();
  });

  test('reconciles chunks whose chunk_ready event was missed', () async {
    final api = FakeApiClient(chunkCount: 2)..readyCount = 2;
    final ws = FakeWebSocketService();
    final audio = FakeAudioService();
    final controller = await makeController(api, ws, audio);

    await controller.startNewDocument(
      'word word word word word word word word. '
      'word word word word word word word word.',
      autoPlay: false,
    );

    // Only chunk 0's event reaches the client; chunk 1's event is lost.
    ws.emit(const WsEvent(WsEventType.chunkReady, {'sequence': 0}));
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(audio.addedSequences, [0]);

    // A WebSocket reconnect triggers reconciliation against the server.
    ws.emit(const WsEvent(WsEventType.connected, {}));
    await Future<void>.delayed(const Duration(milliseconds: 100));

    expect(audio.addedSequences, contains(1),
        reason: 'the client must fetch chunks the server reports as ready');

    controller.dispose();
    await ws.close();
  });

  test('starts playback when a later chunk arrives before the first '
      '(out-of-order ready events)', () async {
    final api = FakeApiClient(chunkCount: 2)..readyCount = 2;
    final ws = FakeWebSocketService();
    final audio = FakeAudioService();
    final controller = await makeController(api, ws, audio);

    await controller.startNewDocument(
      'word word word word word word word word. '
      'word word word word word word word word.',
      autoPlay: true,
    );

    // Parallel generation can emit chunk 1's event before chunk 0's, and
    // chunk 0's event can be lost before the WebSocket subscribes.
    ws.emit(const WsEvent(WsEventType.chunkReady, {'sequence': 1}));
    await Future<void>.delayed(const Duration(milliseconds: 30));

    // Chunk 1 is buffered but nothing is appended to the player yet, and the
    // app must NOT try to play an empty playlist (that marks it as "playing").
    expect(audio.addedSequences, isEmpty);
    expect(audio.playCalls, 0,
        reason: 'play must not be attempted before any audio is loaded');
    expect(audio.isPlaying, isFalse);

    // Reconcile discovers chunk 0 is ready (its event was lost).
    ws.emit(const WsEvent(WsEventType.connected, {}));
    await Future<void>.delayed(const Duration(milliseconds: 100));

    expect(audio.addedSequences, [0, 1],
        reason: 'both chunks must be appended once chunk 0 arrives');
    expect(audio.playCalls, greaterThan(0),
        reason: 'playback must start after the first chunk is appended');
    expect(controller.isPlaying, isTrue);

    controller.dispose();
    await ws.close();
  });
  test('scales current and total player time correctly when speed is changed (1x, 1.5x, 2x)', () async {
    final api = FakeApiClient(chunkCount: 2)..readyCount = 2;
    final ws = FakeWebSocketService();
    final audio = FakeAudioService();
    final controller = await makeController(api, ws, audio);

    await controller.startNewDocument(
      'word word word word word word word word. word word word word word word word word.',
      autoPlay: false,
    );

    // 16 words at 1.0x -> estimated 6.4s (6400ms)
    expect(controller.speed, 1.0);
    expect(controller.totalDurationSeconds, closeTo(6.4, 0.1));

    // Simulate audio tick at 2000ms global media position
    controller.currentGlobalMs = 2000;
    expect(controller.currentPositionSeconds, closeTo(2.0, 0.01));

    // Change to 2.0x speed
    await controller.setSpeed(2.0);
    expect(controller.speed, 2.0);
    // At 2x speed, 6.4s of speech only takes 3.2s of listening time
    expect(controller.totalDurationSeconds, closeTo(3.2, 0.1));
    // At 2x speed, 2.0s of speech elapsed is 1.0s of listening time
    expect(controller.currentPositionSeconds, closeTo(1.0, 0.01));

    // Change to 1.5x speed
    await controller.setSpeed(1.5);
    expect(controller.speed, 1.5);
    expect(controller.totalDurationSeconds, closeTo(6.4 / 1.5, 0.1));
    expect(controller.currentPositionSeconds, closeTo(2.0 / 1.5, 0.01));

    controller.dispose();
    await ws.close();
  });

  test('persists showEstimatedReadTime and showBrowserBar settings', () async {
    final api = FakeApiClient(chunkCount: 1);
    final ws = FakeWebSocketService();
    final audio = FakeAudioService();
    final controller = await makeController(api, ws, audio);

    expect(controller.showEstimatedReadTime, isTrue);
    expect(controller.showBrowserBar, isTrue);

    await controller.setShowEstimatedReadTime(false);
    await controller.setShowBrowserBar(false);
    expect(controller.showEstimatedReadTime, isFalse);
    expect(controller.showBrowserBar, isFalse);

    controller.dispose();

    final reloaded = await makeController(api, ws, FakeAudioService());
    expect(reloaded.showEstimatedReadTime, isFalse);
    expect(reloaded.showBrowserBar, isFalse);

    reloaded.dispose();
    await ws.close();
  });
}