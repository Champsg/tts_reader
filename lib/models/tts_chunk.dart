// Server-side chunk models.

import 'word_timing.dart';

class TTSChunkSummary {
  const TTSChunkSummary({
    required this.chunkId,
    required this.sequence,
    required this.textStart,
    required this.textEnd,
    required this.wordStartIndex,
    required this.wordCount,
    required this.status,
  });

  final String chunkId;
  final int sequence;
  final int textStart;
  final int textEnd;
  final int wordStartIndex;
  final int wordCount;
  final String status;

  factory TTSChunkSummary.fromJson(Map<String, dynamic> json) {
    return TTSChunkSummary(
      chunkId: json['chunkId'] as String,
      sequence: (json['sequence'] as num).toInt(),
      textStart: (json['textStart'] as num).toInt(),
      textEnd: (json['textEnd'] as num).toInt(),
      wordStartIndex: (json['wordStartIndex'] as num).toInt(),
      wordCount: (json['wordCount'] as num).toInt(),
      status: json['status'] as String? ?? 'pending',
    );
  }
}

class TTSChunkMetadata {
  const TTSChunkMetadata({
    required this.chunkId,
    required this.sessionId,
    required this.sequence,
    required this.status,
    this.text,
    required this.textStart,
    required this.textEnd,
    required this.wordStartIndex,
    this.duration,
    this.words = const [],
    this.audioUrl,
    this.error,
  });

  final String chunkId;
  final String sessionId;
  final int sequence;
  final String status;
  final String? text;
  final int textStart;
  final int textEnd;
  final int wordStartIndex;
  final double? duration;
  final List<WordTiming> words;
  final String? audioUrl;
  final String? error;

  factory TTSChunkMetadata.fromJson(Map<String, dynamic> json) {
    final rawWords = json['words'] as List<dynamic>? ?? const [];
    return TTSChunkMetadata(
      chunkId: json['chunkId'] as String,
      sessionId: json['sessionId'] as String,
      sequence: (json['sequence'] as num).toInt(),
      status: json['status'] as String? ?? 'pending',
      text: json['text'] as String?,
      textStart: (json['textStart'] as num?)?.toInt() ?? 0,
      textEnd: (json['textEnd'] as num?)?.toInt() ?? 0,
      wordStartIndex: (json['wordStartIndex'] as num?)?.toInt() ?? 0,
      duration: (json['duration'] as num?)?.toDouble(),
      words: rawWords
          .map((e) => WordTiming.fromJson(e as Map<String, dynamic>))
          .toList(),
      audioUrl: json['audioUrl'] as String?,
      error: json['error'] as String?,
    );
  }
}
