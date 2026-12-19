import 'package:shared_preferences/shared_preferences.dart';
// Central state machine for the reading experience.

// ignore_for_file: prefer_initializing_formals

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../config.dart';
import '../models/reading_session.dart';
import '../models/tts_chunk.dart';
import '../models/word_timing.dart';
import '../services/api_client.dart';
import '../services/audio_service.dart';
import '../services/session_store.dart';
import '../services/websocket_service.dart';
import '../utils/playback_math.dart';
import '../utils/text_tokenizer.dart';

enum ReaderPhase { input, creating, ready, error }

class ReaderController extends ChangeNotifier {
  ReaderController({
    required ApiClient api,
    required WebSocketService websocket,
    required IAudioService audio,
    required SessionStore store,
  })  : _api = api,
        _websocket = websocket,
        _audio = audio,
        _store = store;

  final ApiClient _api;
  final WebSocketService _websocket;
  final IAudioService _audio;
  final SessionStore _store;

  // --- UI state ---
  ReaderPhase phase = ReaderPhase.input;
  String documentText = '';
  ReadingSession? session;
  String? errorMessage;
  bool isPlaying = false;
  bool isBuffering = false;
  double speed = 1.0;
  double currentGlobalMs = 0;
  double generatedEndMs = 0;

  /// Total duration in seconds scaled by the current playback speed.
  double get totalDurationSeconds {
    final effectiveSpeed = speed > 0 ? speed : 1.0;
    if (totalChunkCount > 0 &&
        _readySequences.length >= totalChunkCount &&
        generatedEndMs > 0) {
      return (generatedEndMs / 1000) / effectiveSpeed;
    }
    return estimateDocumentSeconds(totalWords, effectiveSpeed);
  }

  /// Current playback position in seconds scaled by the current playback speed.
  double get currentPositionSeconds {
    final effectiveSpeed = speed > 0 ? speed : 1.0;
    return (currentGlobalMs / 1000) / effectiveSpeed;
  }
  bool followEnabled = true;
  final ValueNotifier<int> currentWordIndex = ValueNotifier<int>(-1);
  int currentParagraphIndex = -1;
  String? pendingInAppText;
  bool showEstimatedReadTime = true;
  bool showBrowserBar = true;

  void setInAppCopiedText(String text) {
    pendingInAppText = text;
    notifyListeners();
  }

  Future<void> setShowEstimatedReadTime(bool value) async {
    showEstimatedReadTime = value;
    await _store.setShowEstimatedReadTime(value);
    notifyListeners();
  }

  Future<void> setShowBrowserBar(bool value) async {
    showBrowserBar = value;
    await _store.setShowBrowserBar(value);
    notifyListeners();
  }

  String? consumeInAppCopiedText() {
    final text = pendingInAppText;
    pendingInAppText = null;
    return text;
  }

  String get serverBaseUrl => _api.baseUrl;

  Future<void> updateServerUrl(String newUrl) async {
    AppConfig.setBaseUrl(newUrl);
    _api.baseUrl = AppConfig.apiBaseUrl;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('server_base_url', AppConfig.apiBaseUrl);
    errorMessage = null;
    notifyListeners();
  }

  Future<String> restartServer({String? targetUrl}) async {
    final target = targetUrl != null && targetUrl.trim().isNotEmpty
        ? AppConfig.normalizeBaseUrl(targetUrl)
        : _api.baseUrl;
    if (session != null) {
      await _teardownCurrent();
      session = null;
      isPlaying = false;
      isBuffering = false;
      phase = ReaderPhase.input;
      notifyListeners();
    }
    final res = await _api.restartServer(overrideBaseUrl: target);
    final mode = res['mode'] as String? ?? 'soft';
    final cleared = (res['clearedSessions'] as num?)?.toInt() ?? 0;
    if (mode == 'process') {
      await Future<void>.delayed(const Duration(milliseconds: 400));
      final online = await _api.waitForHealth(overrideBaseUrl: target);
      return online
          ? 'Server restarted and back online! (cleared $cleared session(s))'
          : 'Restart signal sent; server is taking longer to come back.';
    }
    return 'Server reset complete (cleared $cleared active session(s)).';
  }

  // --- document model ---
  List<DisplayParagraph> paragraphs = const [];
  final List<TTSChunkSummary> chunkSummaries = [];
  bool _summariesComplete = false;
  int totalChunkCount = 0;
  int totalWords = 0;
  final Map<int, TTSChunkMetadata> _chunkMetadata = {};
  final Map<int, List<WordTiming>> _timingsByChunk = {};
  final Set<int> _readySequences = {};
  final Set<int> _failedSequences = {};

  // --- playback plumbing ---
  bool _autoPlayRequested = false;
  bool _waitingForBaseChunk = false;
  int _pendingSeekLocalMs = -1;
  int _lastAdvanceSequence = -1;
  Future<void> _taskChain = Future<void>.value();
  Timer? _saveTimer;
  Timer? _followTimer;
  Timer? _reconcileTimer;
  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<ProcessingState>? _stateSub;
  bool _disposed = false;
  bool _wsEventsSubscribed = false;

  // ------------------------------------------------------------------ init

  Future<void> init() async {
    showEstimatedReadTime = _store.showEstimatedReadTime;
    showBrowserBar = _store.showBrowserBar;
    _positionSub = _audio.positionStream.listen((_) => _onAudioTick());
    _stateSub = _audio.processingStateStream.listen(_onProcessingState);
    notifyListeners();
  }

  Future<SavedSession?> loadSavedSession() => _store.load();

  // ------------------------------------------------------------- sessions

  Future<void> startNewDocument(
    String text, {
    int startAtWord = 0,
    bool autoPlay = true,
    int? initialLocalMs,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      errorMessage = 'Please paste some English text to read.';
      phase = ReaderPhase.error;
      notifyListeners();
      return;
    }
    await _teardownCurrent();

    documentText = trimmed;
    paragraphs = buildParagraphs(trimmed);
    totalWords = paragraphs.fold<int>(
      0,
      (sum, p) => sum + p.wordCount,
    );
    phase = ReaderPhase.creating;
    errorMessage = null;
    isBuffering = autoPlay;
    _autoPlayRequested = autoPlay;
    notifyListeners();

    try {
      final voice = AppConfig.ttsVoice.isEmpty ? null : AppConfig.ttsVoice;
      final created = await _api.createSession(
        trimmed,
        voice: voice,
        startAtWord: startAtWord,
      );
      session = created;
      totalChunkCount = created.chunkCount;
      chunkSummaries
        ..clear()
        ..addAll(created.chunks);
      _summariesComplete = created.nextOffset == 0;

      if (startAtWord > 0) {
        await _ensureSummaryForWord(startAtWord);
        final baseSeq = _sequenceForWord(startAtWord);
        _pendingSeekLocalMs = initialLocalMs ?? 0;
        await _resetTimeline(baseSeq);
        currentWordIndex.value = startAtWord;
        currentParagraphIndex = _paragraphForWord(startAtWord);
      }

      _subscribeWs();
      await _websocket.connect(created.sessionId);
      _websocket.sendPrefetch(AppConfig.prefetchCount);

      phase = ReaderPhase.ready;
      notifyListeners();
      await _keepScreenOn(true);

      if (startAtWord > 0) {
        _waitingForBaseChunk = true;
      } else if (autoPlay) {
        await play();
      }
      _startSaveTimer();
      _startReconcileTimer();
    } catch (e) {
      _onError('Could not start reading: ${_describe(e)}');
    }
  }

  Future<void> resumeSession(SavedSession saved) async {
    speed = saved.speed;
    notifyListeners();
    await startNewDocument(
      saved.text,
      startAtWord: saved.wordIndex,
      autoPlay: false,
      initialLocalMs: saved.localMs,
    );
    if (phase == ReaderPhase.ready) {
      await _audio.setSpeed(saved.speed);
    }
  }

  // ----------------------------------------------------------- websocket

  void _subscribeWs() {
    if (_wsEventsSubscribed) return;
    _wsEventsSubscribed = true;
    _websocket.events.listen(_onWsEvent);
  }

  Future<void> _onWsEvent(WsEvent event) async {
    switch (event.type) {
      case WsEventType.connected:
        _websocket.sendPrefetch(AppConfig.prefetchCount);
        if (_audio.baseSequence > 0) {
          _websocket.sendJump(_audio.baseSequence);
        }
        unawaited(_reconcile());
        break;
      case WsEventType.chunkReady:
        final sequence = (event.data['sequence'] as num?)?.toInt();
        if (sequence != null) {
          _enqueueChunk(sequence);
        }
        break;
      case WsEventType.chunkError:
        final sequence = (event.data['sequence'] as num?)?.toInt();
        if (sequence != null) {
          _failedSequences.add(sequence);
          final message =
              event.data['message'] as String? ?? 'Chunk generation failed';
          errorMessage = 'Audio generation issue: $message';
          notifyListeners();
        }
        break;
      case WsEventType.serverError:
        errorMessage = event.data['message'] as String? ?? 'Server error';
        notifyListeners();
        break;
      case WsEventType.cancelled:
        errorMessage = 'Reading session was cancelled.';
        isPlaying = false;
        notifyListeners();
        break;
      default:
        break;
    }
  }

  void _enqueueChunk(int sequence) {
    _taskChain = _taskChain.then((_) async {
      try {
        await _processChunkReady(sequence);
      } catch (_) {
        // Never let one chunk's failure poison the queue for later chunks.
      }
    });
  }

  Future<void> _processChunkReady(int sequence) async {
    if (_readySequences.contains(sequence)) return;
    try {
      await _ensureSummaryForSequence(sequence);
      final summary = chunkSummaries.firstWhere(
        (c) => c.sequence == sequence,
        orElse: () => throw StateError('Missing chunk summary $sequence'),
      );
      final metadata = await _api.fetchChunkMetadata(summary.chunkId);
      final chunkStartMs = generatedEndMs;
      final audioBytes = await _api.downloadAudio(summary.chunkId);
      await _audio.addChunk(metadata, audioBytes);
      _chunkMetadata[sequence] = metadata;
      _timingsByChunk[sequence] = metadata.words;
      _readySequences.add(sequence);
      generatedEndMs = _audio.generatedEndMs();

      if (_waitingForBaseChunk && sequence == _audio.baseSequence) {
        _waitingForBaseChunk = false;
        final localMs = _pendingSeekLocalMs >= 0 ? _pendingSeekLocalMs : 0;
        await _audio.seekToGlobalMs(localMs.toDouble());
        _pendingSeekLocalMs = -1;
        if (_autoPlayRequested) {
          await play();
        }
      } else if (_autoPlayRequested && !_audio.isPlaying) {
        // The player stopped at the end of the previous chunk; just_audio's
        // play() is a no-op once completed/idle, so jump to the start of this
        // newly appended chunk and resume.
        if (_audio.isStoppedAtEnd) {
          await _audio.seekToGlobalMs(chunkStartMs);
        }
        await _audio.play();
        isPlaying = true;
        isBuffering = false;
      }
      notifyListeners();
    } catch (e) {
      final message = _describe(e);
      if (message.contains('not ready') || message.contains('202')) {
        // Metadata/audio not ready yet; the WS event was premature.
        return;
      }
      errorMessage = 'Could not load audio: $message';
      notifyListeners();
    }
  }

  // ------------------------------------------------------------ playback

  Future<void> play() async {
    if (session == null) return;
    if (_readySequences.isEmpty) {
      isBuffering = true;
      _autoPlayRequested = true;
      notifyListeners();
      return;
    }
    _autoPlayRequested = true;
    isBuffering = _audio.processingState == ProcessingState.loading ||
        _audio.processingState == ProcessingState.buffering;
    await _audio.play();
    isPlaying = true;
    phase = ReaderPhase.ready;
    notifyListeners();
    _startSaveTimer();
  }

  Future<void> pause() async {
    _autoPlayRequested = false;
    await _audio.pause();
    isPlaying = false;
    isBuffering = false;
    await _persistNow();
    notifyListeners();
  }

  Future<void> togglePlayPause() async {
    if (isPlaying) {
      await pause();
    } else {
      await play();
    }
  }

  Future<void> setSpeed(double value) async {
    speed = value;
    await _audio.setSpeed(value);
    await _persistNow();
    notifyListeners();
  }

  Future<void> skipForward(Duration delta) => _skipBy(delta);

  Future<void> skipBackward(Duration delta) => _skipBy(-delta);

  Future<void> _skipBy(Duration delta) async {
    final target = currentGlobalMs + delta.inMilliseconds;
    final end = _audio.generatedEndMs();
    if (target < end - 250) {
      await _audio.seekToGlobalMs(target);
      _onAudioTick();
    } else {
      final targetSeq = _estimateSequenceForMs(target);
      await _jumpToSequence(targetSeq, localMs: 0);
    }
  }

  Future<void> seekFraction(double fraction) async {
    final totalEstimate = estimateDocumentSeconds(totalWords) * 1000;
    final target = totalEstimate * fraction.clamp(0.0, 1.0);
    await _skipBy(Duration(milliseconds: target.round() - currentGlobalMs.round()));
  }

  Future<void> tapWord(int globalWordIndex) async {
    if (globalWordIndex < 0 || globalWordIndex >= totalWords) return;
    currentWordIndex.value = globalWordIndex;
    currentParagraphIndex = _paragraphForWord(globalWordIndex);
    followEnabled = true;
    notifyListeners();

    final sequence = _sequenceForWord(globalWordIndex);
    double? localMs;
    final timings = _timingsByChunk[sequence];
    if (timings != null) {
      for (final timing in timings) {
        if (timing.index == globalWordIndex) {
          localMs = timing.start * 1000;
          break;
        }
      }
    }
    await _jumpToSequence(sequence, localMs: localMs ?? 0);
  }

  Future<void> _jumpToSequence(int sequence, {double? localMs}) async {
    if (totalChunkCount == 0) return;
    final target = sequence.clamp(0, totalChunkCount - 1);
    await _ensureSummaryForSequence(target);
    await _audio.reset(target);
    generatedEndMs = 0;
    _websocket.sendJump(target);
    _pendingSeekLocalMs = (localMs ?? 0).round();
    _waitingForBaseChunk = true;
    isBuffering = true;
    notifyListeners();
    // Prune far-behind audio from the server to keep its disk footprint small.
    try {
      await _api.pruneAudio(session!.sessionId, (target - 3).clamp(0, 1 << 30));
    } catch (_) {}
  }

  Future<void> _resetTimeline(int baseSequence) async {
    await _audio.reset(baseSequence);
    _lastAdvanceSequence = -1;
  }

  // ------------------------------------------------------------- recovery

  void _startReconcileTimer() {
    _reconcileTimer?.cancel();
    _reconcileTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      // Poll only while we are waiting on audio, so a lost chunk_ready event
      // (e.g. after a WebSocket drop) can never stall playback forever.
      if (isBuffering || !_audio.isPlaying) {
        unawaited(_reconcile());
      }
    });
  }

  Future<void> _reconcile() async {
    if (session == null || _disposed) return;
    try {
      final status = await _api.fetchSessionStatus(session!.sessionId);
      if (status.ready > _readySequences.length) {
        final base = _audio.baseSequence;
        final page = await _api.fetchChunkPage(
          session!.sessionId,
          offset: base,
          limit: AppConfig.prefetchCount + 2,
        );
        for (final summary in page.chunks) {
          if (!_readySequences.contains(summary.sequence) &&
              summary.status == 'ready') {
            _enqueueChunk(summary.sequence);
          }
        }
      }
    } catch (_) {
      // Transient network error; the timer will retry.
    }
  }

  // ------------------------------------------------------------- position

  void _onAudioTick() {
    if (_disposed) return;
    currentGlobalMs = _audio.globalPositionMs();
    final word = _wordForPosition(currentGlobalMs);
    if (word != currentWordIndex.value) {
      currentWordIndex.value = word;
      currentParagraphIndex = _paragraphForWord(word);
    }
    // Slide the server's generation window forward as playback progresses,
    // otherwise the server stops generating after its initial lookahead and
    // playback stalls at the window edge.
    final currentSequence = _audio.currentSequence;
    if (_audio.isPlaying && currentSequence != _lastAdvanceSequence) {
      _lastAdvanceSequence = currentSequence;
      _websocket.sendJump(currentSequence + 1);
    }
    notifyListeners();
  }

  void _onProcessingState(ProcessingState state) {
    if (_disposed) return;
    if (state == ProcessingState.completed || state == ProcessingState.idle) {
      final reachedEnd =
          _readySequences.isNotEmpty && _readySequences.length >= totalChunkCount;
      if (_autoPlayRequested && _readySequences.isNotEmpty && !reachedEnd) {
        isBuffering = true;
        notifyListeners();
      } else {
        isPlaying = false;
        isBuffering = false;
        _autoPlayRequested = false;
      }
    } else if (state == ProcessingState.ready) {
      isBuffering = false;
    }
  }

  int _wordForPosition(double ms) {
    var cumulative = 0.0;
    for (final sequence in _audio.orderedSequences()) {
      final timings = _timingsByChunk[sequence];
      final duration = _chunkDurationMs(sequence);
      if (timings == null || timings.isEmpty) {
        cumulative += duration;
        continue;
      }
      final local = ms - cumulative;
      if (local < duration + 50) {
        var low = 0;
        var high = timings.length;
        while (low < high) {
          final mid = (low + high) ~/ 2;
          if (timings[mid].start * 1000 <= local) {
            low = mid + 1;
          } else {
            high = mid;
          }
        }
        final index = (low - 1).clamp(0, timings.length - 1);
        return timings[index].index;
      }
      cumulative += duration;
    }
    final last = currentWordIndex.value;
    return last;
  }

  double _chunkDurationMs(int sequence) {
    final metadata = _chunkMetadata[sequence];
    if (metadata?.duration != null) return metadata!.duration! * 1000;
    final timings = _timingsByChunk[sequence];
    if (timings != null && timings.isNotEmpty) {
      return timings.last.end * 1000;
    }
    return 0;
  }

  int _estimateSequenceForMs(double ms) {
    final avgChunkMs = _audio.generatedEndMs() / _readySequences.length;
    final perChunk = avgChunkMs.isFinite && avgChunkMs > 0
        ? avgChunkMs
        : 8000.0;
    final offset = (ms / perChunk).floor().clamp(0, 1 << 20);
    return _audio.baseSequence + offset;
  }

  // --------------------------------------------------------- text mapping

  int _paragraphForWord(int wordIndex) {
    var low = 0;
    var high = paragraphs.length;
    while (low < high) {
      final mid = (low + high) ~/ 2;
      if (paragraphs[mid].wordStartIndex <= wordIndex) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    return (low - 1).clamp(0, paragraphs.length - 1);
  }

  int _sequenceForWord(int wordIndex) {
    for (final summary in chunkSummaries) {
      if (wordIndex >= summary.wordStartIndex &&
          wordIndex < summary.wordStartIndex + summary.wordCount) {
        return summary.sequence;
      }
    }
    return 0;
  }

  Future<void> _ensureSummaryForWord(int wordIndex) async {
    if (chunkSummaries.isEmpty) return;
    if (_summaryContainsWord(wordIndex)) return;
    // Estimate which page contains the word using average words per chunk.
    final avgWordsPerChunk =
        (totalWords / totalChunkCount).ceil().clamp(1, 1000);
    final pageIndex = wordIndex ~/ (avgWordsPerChunk * AppConfig.chunkPageSize);
    await _loadSummaryPage(pageIndex * AppConfig.chunkPageSize);
  }

  bool _summaryContainsWord(int wordIndex) {
    for (final summary in chunkSummaries) {
      if (wordIndex >= summary.wordStartIndex &&
          wordIndex < summary.wordStartIndex + summary.wordCount) {
        return true;
      }
    }
    return false;
  }

  Future<void> _ensureSummaryForSequence(int sequence) async {
    if (chunkSummaries.any((c) => c.sequence == sequence)) return;
    final page = sequence ~/ AppConfig.chunkPageSize;
    await _loadSummaryPage(page * AppConfig.chunkPageSize);
  }

  Future<void> _loadSummaryPage(int offset) async {
    if (session == null || _summariesComplete) return;
    try {
      final page = await _api.fetchChunkPage(
        session!.sessionId,
        offset: offset,
        limit: AppConfig.chunkPageSize,
      );
      for (final summary in page.chunks) {
        if (!chunkSummaries.any((c) => c.sequence == summary.sequence)) {
          chunkSummaries.add(summary);
        }
      }
      chunkSummaries.sort((a, b) => a.sequence.compareTo(b.sequence));
      if (page.nextOffset == null) {
        _summariesComplete = true;
      }
      notifyListeners();
    } catch (e) {
      // Non-fatal: chunk summaries reload on demand later.
    }
  }

  /// Loads chunk summaries lazily as the user scrolls (or playback advances).
  void ensureSummariesNear(int paragraphIndex) {
    if (session == null || _summariesComplete) return;
    final paragraph = paragraphs[paragraphIndex.clamp(0, paragraphs.length - 1)];
    final targetWord = paragraph.wordStartIndex +
        (paragraph.wordCount ~/ 2);
    _ensureSummaryForWord(targetWord);
  }

  // -------------------------------------------------------------- scrolling

  void userScrolled() {
    followEnabled = false;
    _followTimer?.cancel();
    _followTimer = Timer(const Duration(seconds: 10), () {
      followEnabled = true;
      notifyListeners();
    });
    notifyListeners();
  }

  void resumeFollow() {
    _followTimer?.cancel();
    followEnabled = true;
    notifyListeners();
  }

  // ------------------------------------------------------------ persistence

  void _startSaveTimer() {
    _saveTimer?.cancel();
    _saveTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      _persistNow();
    });
  }

  Future<void> _persistNow() async {
    if (session == null || documentText.isEmpty) return;
    final sequence = _audio.currentSequence;
    final localMs = _audio.localPosition.inMilliseconds;
    final wordIndex = currentWordIndex.value >= 0
        ? currentWordIndex.value
        : _audio.baseSequence;
    await _store.save(
      text: documentText,
      sessionId: session!.sessionId,
      sequence: sequence,
      localMs: localMs,
      wordIndex: wordIndex,
      speed: speed,
    );
  }

  Future<void> startFresh() async {
    await _teardownCurrent();
    await _store.clear();
    documentText = '';
    session = null;
    paragraphs = const [];
    chunkSummaries.clear();
    phase = ReaderPhase.input;
    errorMessage = null;
    isPlaying = false;
    isBuffering = false;
    currentWordIndex.value = -1;
    currentParagraphIndex = -1;
    await _keepScreenOn(false);
    notifyListeners();
  }

  Future<void> _teardownCurrent() async {
    _saveTimer?.cancel();
    _saveTimer = null;
    _reconcileTimer?.cancel();
    _reconcileTimer = null;
    await _keepScreenOn(false);
    await _persistNow();
    try {
      if (session != null) {
        await _api.cancelSession(session!.sessionId);
      }
    } catch (_) {}
    await _websocket.disconnect();
    await _audio.reset(0);
    _chunkMetadata.clear();
    _timingsByChunk.clear();
    _readySequences.clear();
    _failedSequences.clear();
    _waitingForBaseChunk = false;
    _pendingSeekLocalMs = -1;
    _lastAdvanceSequence = -1;
  }

  void _onError(String message) {
    errorMessage = message;
    phase = ReaderPhase.error;
    isPlaying = false;
    isBuffering = false;
    _keepScreenOn(false);
    notifyListeners();
  }

  Future<void> _keepScreenOn(bool enabled) async {
    try {
      if (enabled) {
        await WakelockPlus.enable();
      } else {
        await WakelockPlus.disable();
      }
    } catch (_) {
      // Wakelock is best-effort; never break reading because of it.
    }
  }

  String _describe(Object error) {
    if (error is ApiException) {
      return error.message;
    }
    if (error is SocketException || error is HttpException) {
      return 'Cannot reach the TTS server. Is it running and is the URL correct?';
    }
    return error.toString();
  }

  @override
  void dispose() {
    _disposed = true;
    _saveTimer?.cancel();
    _followTimer?.cancel();
    _reconcileTimer?.cancel();
    _positionSub?.cancel();
    _stateSub?.cancel();
    currentWordIndex.dispose();
    _teardownCurrent();
    super.dispose();
  }
}
