// Client-side word/paragraph tokenization.
//
// The word pattern intentionally matches the backend's regex so global word
// indexes are identical on both sides.

class WordToken {
  const WordToken({
    required this.text,
    required this.start,
    required this.end,
    required this.globalIndex,
  });

  final String text;
  final int start;
  final int end;
  final int globalIndex;
}

class DisplayParagraph {
  const DisplayParagraph({
    required this.index,
    required this.start,
    required this.end,
    required this.wordStartIndex,
    required this.wordCount,
  });

  final int index;
  final int start;
  final int end;
  final int wordStartIndex;
  final int wordCount;

  bool containsWord(int globalWordIndex) {
    return globalWordIndex >= wordStartIndex &&
        globalWordIndex < wordStartIndex + wordCount;
  }

  String textOf(String document) => document.substring(start, end);
}

final RegExp wordPattern = RegExp(r"[A-Za-z0-9']+");
final RegExp paragraphBreakPattern = RegExp(r'\n\s*\n');
final RegExp sentenceEndPattern = RegExp(r'[.!?…]+["\u201d\u2019)]*\s+');

int countWordsIn(String text) {
  var count = 0;
  for (final _ in wordPattern.allMatches(text)) {
    count++;
  }
  return count;
}

/// Splits a document into display paragraphs, preserving all visible content.
///
/// Long paragraphs are further split at sentence boundaries into items of at
/// most [maxChars] characters, so auto-scroll can keep the spoken word
/// visible even in documents without any paragraph breaks.
List<DisplayParagraph> buildParagraphs(
  String document, {
  int maxChars = 260,
}) {
  final paragraphs = <DisplayParagraph>[];
  var cursor = 0;
  var wordIndex = 0;

  void pushItem(int start, int end) {
    final text = document.substring(start, end);
    if (text.trim().isEmpty) return;
    final words = countWordsIn(text);
    paragraphs.add(
      DisplayParagraph(
        index: paragraphs.length,
        start: start,
        end: end,
        wordStartIndex: wordIndex,
        wordCount: words,
      ),
    );
    wordIndex += words;
  }

  for (final match in paragraphBreakPattern.allMatches(document)) {
    _splitTextIntoItems(document, cursor, match.start, maxChars, pushItem);
    cursor = match.end;
  }
  _splitTextIntoItems(document, cursor, document.length, maxChars, pushItem);
  return paragraphs;
}

void _splitTextIntoItems(
  String document,
  int start,
  int end,
  int maxChars,
  void Function(int start, int end) push,
) {
  if (start >= end) return;
  final sentenceEnds = <int>[];
  for (final match in sentenceEndPattern.allMatches(document, start)) {
    if (match.end > end) break;
    sentenceEnds.add(match.end);
  }

  var itemStart = start;
  var lastSentenceEnd = start;
  for (final sentenceEnd in sentenceEnds) {
    if (sentenceEnd - itemStart >= maxChars) {
      if (lastSentenceEnd > itemStart) {
        push(itemStart, lastSentenceEnd);
        itemStart = lastSentenceEnd;
      } else {
        // A single sentence is longer than maxChars: hard-split it.
        _pushHardSplit(document, itemStart, sentenceEnd, maxChars, push);
        itemStart = sentenceEnd;
      }
    }
    lastSentenceEnd = sentenceEnd;
  }

  // Trailing text after the last matched sentence boundary.
  if (itemStart < end) {
    if (end - itemStart >= maxChars && lastSentenceEnd > itemStart) {
      push(itemStart, lastSentenceEnd);
      itemStart = lastSentenceEnd;
    }
    _pushHardSplit(document, itemStart, end, maxChars, push);
  }
}

void _pushHardSplit(
  String document,
  int start,
  int end,
  int maxChars,
  void Function(int start, int end) push,
) {
  final clausePattern = RegExp(r'[,;:]\s');
  var cursor = start;
  while (cursor < end) {
    final cut = cursor + maxChars;
    if (cut >= end) {
      push(cursor, end);
      return;
    }
    // Prefer a clause boundary (comma/semicolon/colon) so sentences are never
    // cut mid-clause when they have one; otherwise back up to whitespace.
    var boundary = cut;
    for (final match in clausePattern.allMatches(document, cursor)) {
      if (match.start >= cut) break;
      // Keep the comma/semicolon/colon with the preceding piece.
      boundary = match.start + 1;
    }
    if (boundary == cut) {
      for (var i = cut; i > cursor; i--) {
        if (RegExp(r'\s').hasMatch(document[i - 1])) {
          boundary = i;
          break;
        }
      }
    }
    if (boundary <= cursor) boundary = cut;
    push(cursor, boundary);
    cursor = boundary;
  }
}

/// Tokenizes a paragraph's text into words with document-absolute offsets.
List<WordToken> tokenizeParagraph(
  String document,
  DisplayParagraph paragraph,
) {
  final text = document.substring(paragraph.start, paragraph.end);
  final tokens = <WordToken>[];
  var localIndex = 0;
  for (final match in wordPattern.allMatches(text)) {
    tokens.add(
      WordToken(
        text: match.group(0)!,
        start: match.start + paragraph.start,
        end: match.end + paragraph.start,
        globalIndex: paragraph.wordStartIndex + localIndex,
      ),
    );
    localIndex++;
  }
  return tokens;
}
