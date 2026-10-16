// Small helpers for durations and estimates.

String _two(int v) => v.toString().padLeft(2, '0');

String formatClock(double seconds) {
  final total = seconds.clamp(0, 1e9).round();
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final s = total % 60;
  if (h > 0) return '$h:${_two(m)}:${_two(s)}';
  return '${_two(m)}:${_two(s)}';
}

// Rough document duration estimate used for the progress bar before all
// chunks are generated (~2.5 words/second of speech at 1x).
// When played at faster speeds (e.g. 1.5x, 2.0x), total listening time is scaled by 1/speed.
double estimateDocumentSeconds(int totalWords, [double speed = 1.0]) {
  final effectiveSpeed = speed > 0 ? speed : 1.0;
  return (totalWords * 0.40) / effectiveSpeed;
}
