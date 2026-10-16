// Chunked audio playback built on just_audio.
//
// Every generated chunk is appended to the player's playlist in sequence order
// and played gaplessly (ExoPlayer). Word highlighting uses the player's
// *actual* playback position as the source of truth, so 2x/3x speeds stay
// perfectly in sync.

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

import '../models/tts_chunk.dart';

export 'package:just_audio/just_audio.dart' show ProcessingState;

/// Playback surface used by [ReaderController], so the reader logic can be
/// tested with a fake implementation (no device/audio engine required).
abstract class IAudioService {
  Stream<Duration> get positionStream;
  Stream<ProcessingState> get processingStateStream;
  ProcessingState get processingState;
  bool get isPlaying;
  bool get isStoppedAtEnd;
  int get baseSequence;
  int get currentSequence;
  Duration get localPosition;

  double globalPositionMs();
  double generatedEndMs();
  List<int> orderedSequences();
  Future<void> addChunk(TTSChunkMetadata metadata, Uint8List audioBytes);
  Future<void> play();
  Future<void> pause();
  Future<void> setSpeed(double speed);
  Future<void> seekToGlobalMs(double ms);
  Future<void> reset(int baseSequence);
  Future<void> dispose();
}

class AudioService implements IAudioService {
  AudioService() {
    _player.playingStream.listen((playing) => _playing = playing);
  }

  final AudioPlayer _player = AudioPlayer();

  final Map<int, int> _sequenceToIndex = {};
  final Map<int, double> _durationMs = {};
  final Map<int, TTSChunkMetadata> _metadata = {};
  final Map<int, String> _audioFiles = {};
  final Map<int, TTSChunkMetadata> _pending = {};
  bool _sourceAttached = false;
  int _baseSequence = 0;
  bool _playing = false;

  Stream<int?> get currentIndexStream => _player.currentIndexStream;
  @override
  Stream<Duration> get positionStream => _player.positionStream;
  @override
  Stream<ProcessingState> get processingStateStream =>
      _player.processingStateStream;
  Stream<bool> get playingStream => _player.playingStream;
  @override
  ProcessingState get processingState => _player.processingState;
  @override
  bool get isPlaying => _playing;
  @override
  bool get isStoppedAtEnd =>
      _player.processingState == ProcessingState.completed ||
      _player.processingState == ProcessingState.idle;
  @override
  int get baseSequence => _baseSequence;

  @override
  int get currentSequence {
    final index = _player.currentIndex;
    return index == null || index < 0 ? _baseSequence : _baseSequence + index;
  }

  @override
  Duration get localPosition => _player.position;

  /// Global playback position across all appended chunks, in milliseconds.
  @override
  double globalPositionMs() {
    final index = _player.currentIndex ?? 0;
    var before = 0.0;
    for (var i = 0; i < index; i++) {
      before += _durationMs[_baseSequence + i] ?? 0;
    }
    return before + _player.position.inMilliseconds.toDouble();
  }

  /// Total duration of chunks appended so far, in milliseconds.
  @override
  double generatedEndMs() {
    final sequences = _durationMs.keys.toList()..sort();
    return sequences.fold<double>(
      0,
      (sum, seq) => sum + (_durationMs[seq] ?? 0),
    );
  }

  @override
  List<int> orderedSequences() {
    final sequences = _durationMs.keys.toList()..sort();
    return sequences.where((s) => s >= _baseSequence).toList();
  }

  /// Appends a generated chunk. Chunks are expected in sequence order; if one
  /// arrives early it is buffered until its predecessors are appended.
  @override
  Future<void> addChunk(TTSChunkMetadata metadata, Uint8List audioBytes) async {
    if (_sequenceToIndex.containsKey(metadata.sequence)) return;
    if (metadata.sequence != _baseSequence + _sequenceToIndex.length) {
      _pending[metadata.sequence] = metadata;
      _audioFiles[metadata.sequence] = await _cacheAudio(metadata, audioBytes);
      _flushPending();
      return;
    }
    await _appendChunk(metadata, audioBytes);
    _flushPending();
  }

  Future<void> _flushPending() async {
    var next = _baseSequence + _sequenceToIndex.length;
    while (_pending.containsKey(next)) {
      final metadata = _pending.remove(next)!;
      final bytes = await _readCached(_audioFiles[next]!);
      await _appendChunk(metadata, bytes);
      next++;
    }
  }

  Future<void> _appendChunk(
    TTSChunkMetadata metadata,
    Uint8List audioBytes,
  ) async {
    final filePath = await _cacheAudio(metadata, audioBytes);
    _audioFiles[metadata.sequence] = filePath;
    if (!_sourceAttached) {
      await _player.setAudioSources([AudioSource.uri(Uri.file(filePath))]);
      _sourceAttached = true;
    } else {
      await _player.addAudioSource(AudioSource.uri(Uri.file(filePath)));
    }
    final index = _sequenceToIndex.length;
    _sequenceToIndex[metadata.sequence] = index;
    _durationMs[metadata.sequence] = (metadata.duration ?? 0) * 1000;
    _metadata[metadata.sequence] = metadata;
  }

  Future<String> _cacheAudio(
    TTSChunkMetadata metadata,
    Uint8List audioBytes,
  ) async {
    final dir = await getTemporaryDirectory();
    final file = File(
      '${dir.path}/tts_${metadata.sessionId}_${metadata.sequence.toString().padLeft(5, '0')}.wav',
    );
    if (!file.existsSync()) {
      await file.writeAsBytes(audioBytes, flush: true);
    }
    return file.path;
  }

  Future<Uint8List> _readCached(String path) async {
    return File(path).readAsBytes();
  }

  @override
  Future<void> play() async {
    // just_audio emits playing=true even when the playlist is empty, which
    // would make the controller think playback started when it did not.
    if (!_sourceAttached) return;
    try {
      await _player.play();
    } catch (_) {}
  }

  @override
  Future<void> pause() async {
    await _player.pause();
  }

  @override
  Future<void> setSpeed(double speed) async {
    await _player.setSpeed(speed);
  }

  /// Seeks to an absolute position in the appended timeline.
  @override
  Future<void> seekToGlobalMs(double ms) async {
    final sequences = orderedSequences();
    if (sequences.isEmpty) return;
    var cumulative = 0.0;
    for (var i = 0; i < sequences.length; i++) {
      final duration = _durationMs[sequences[i]] ?? 0;
      if (ms < cumulative + duration || i == sequences.length - 1) {
        final local = (ms - cumulative).clamp(0.0, duration);
        await _player.seek(
          Duration(milliseconds: local.round()),
          index: i,
        );
        return;
      }
      cumulative += duration;
    }
  }

  /// Resets the playback timeline to start at [baseSequence].
  @override
  Future<void> reset(int baseSequence) async {
    await _player.stop();
    _sourceAttached = false;
    _baseSequence = baseSequence;
    _sequenceToIndex.clear();
    _durationMs.clear();
    _metadata.clear();
    _pending.clear();
    _audioFiles.clear();
    await _player.clearAudioSources();
  }

  @override
  Future<void> dispose() async {
    await _player.dispose();
  }
}
