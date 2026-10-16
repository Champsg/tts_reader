/// Timing of one spoken word, relative to its chunk's audio.
///
/// [index] is the word's global index across the whole document, so the
/// renderer can map timings straight back to the displayed text.
class WordTiming {
  const WordTiming({
    required this.word,
    required this.start,
    required this.end,
    required this.index,
    required this.originalStart,
    required this.originalEnd,
  });

  final String word;
  final double start;
  final double end;
  final int index;
  final int originalStart;
  final int originalEnd;

  factory WordTiming.fromJson(Map<String, dynamic> json) {
    return WordTiming(
      word: json['word'] as String? ?? '',
      start: (json['start'] as num?)?.toDouble() ?? 0,
      end: (json['end'] as num?)?.toDouble() ?? 0,
      index: (json['index'] as num?)?.toInt() ?? 0,
      originalStart: (json['originalStart'] as num?)?.toInt() ?? 0,
      originalEnd: (json['originalEnd'] as num?)?.toInt() ?? 0,
    );
  }
}
