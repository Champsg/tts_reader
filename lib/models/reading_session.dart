// Session-level models returned by the backend.

import 'tts_chunk.dart';

class ReadingSession {
  const ReadingSession({
    required this.sessionId,
    required this.voice,
    required this.status,
    required this.totalWords,
    required this.totalChars,
    required this.chunkCount,
    required this.nextOffset,
    required this.chunks,
  });

  final String sessionId;
  final String voice;
  final String status;
  final int totalWords;
  final int totalChars;
  final int chunkCount;
  final int nextOffset;
  final List<TTSChunkSummary> chunks;

  factory ReadingSession.fromJson(Map<String, dynamic> json) {
    return ReadingSession(
      sessionId: json['sessionId'] as String,
      voice: json['voice'] as String? ?? '',
      status: json['status'] as String? ?? 'active',
      totalWords: (json['totalWords'] as num?)?.toInt() ?? 0,
      totalChars: (json['totalChars'] as num?)?.toInt() ?? 0,
      chunkCount: (json['chunkCount'] as num?)?.toInt() ?? 0,
      nextOffset: (json['nextOffset'] as num?)?.toInt() ?? 0,
      chunks: (json['chunks'] as List<dynamic>? ?? const [])
          .map((e) => TTSChunkSummary.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class ChunkPage {
  const ChunkPage({
    required this.sessionId,
    required this.offset,
    required this.limit,
    required this.total,
    required this.nextOffset,
    required this.chunks,
  });

  final String sessionId;
  final int offset;
  final int limit;
  final int total;
  final int? nextOffset;
  final List<TTSChunkSummary> chunks;

  factory ChunkPage.fromJson(Map<String, dynamic> json) {
    return ChunkPage(
      sessionId: json['sessionId'] as String,
      offset: (json['offset'] as num?)?.toInt() ?? 0,
      limit: (json['limit'] as num?)?.toInt() ?? 0,
      total: (json['total'] as num?)?.toInt() ?? 0,
      nextOffset: (json['nextOffset'] as num?)?.toInt(),
      chunks: (json['chunks'] as List<dynamic>? ?? const [])
          .map((e) => TTSChunkSummary.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class SessionStatus {
  const SessionStatus({
    required this.status,
    required this.ready,
    required this.generating,
    required this.failed,
    required this.total,
  });

  final String status;
  final int ready;
  final int generating;
  final int failed;
  final int total;

  factory SessionStatus.fromJson(Map<String, dynamic> json) {
    final counts = json['counts'] as Map<String, dynamic>? ?? const {};
    return SessionStatus(
      status: json['status'] as String? ?? 'unknown',
      ready: (counts['ready'] as num?)?.toInt() ?? 0,
      generating: (counts['generating'] as num?)?.toInt() ?? 0,
      failed: (counts['failed'] as num?)?.toInt() ?? 0,
      total: (counts['total'] as num?)?.toInt() ?? 0,
    );
  }
}
