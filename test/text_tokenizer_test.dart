import 'package:flutter_test/flutter_test.dart';
import 'package:tts_reader/utils/playback_math.dart';
import 'package:tts_reader/utils/text_tokenizer.dart';

void main() {
  group('text tokenizer', () {
    test('counts words with the backend-compatible pattern', () {
      expect(countWordsIn('The solar system contains the Sun.'), 6);
      expect(countWordsIn("It's 3 o'clock."), 3);
      expect(countWordsIn('...'), 0);
    });

    test('builds paragraphs with contiguous global word indexes', () {
      const doc = 'First paragraph here.\n\nSecond paragraph, with more words.\n\nThird.';
      final paragraphs = buildParagraphs(doc);
      expect(paragraphs.length, 3);
      expect(paragraphs[0].wordCount, 3);
      expect(paragraphs[1].wordStartIndex, 3);
      expect(paragraphs[2].wordStartIndex, 8);
      expect(paragraphs[0].containsWord(2), isTrue);
      expect(paragraphs[0].containsWord(3), isFalse);
    });

    test('tokenizes a paragraph with document-absolute offsets', () {
      const doc = 'Alpha beta.\n\nGamma delta.';
      final paragraphs = buildParagraphs(doc);
      final tokens = tokenizeParagraph(doc, paragraphs[1]);
      expect(tokens.length, 2);
      expect(tokens[0].text, 'Gamma');
      expect(tokens[0].start, doc.indexOf('Gamma'));
      expect(tokens[0].globalIndex, 2);
      expect(tokens[1].globalIndex, 3);
    });

    test('splits long single paragraphs into sentence-sized items', () {
      const doc = 'First sentence here. Second sentence follows it. '
          'Third sentence is longer and keeps going. Fourth ends the run. '
          'Fifth sentence appears later in the same paragraph.';
      final paragraphs = buildParagraphs(doc, maxChars: 40);
      expect(paragraphs.length, greaterThan(1));
      // Items partition the document exactly (all words preserved in order).
      final rebuilt =
          paragraphs.map((p) => doc.substring(p.start, p.end)).join();
      expect(rebuilt, doc);
      for (var i = 1; i < paragraphs.length; i++) {
        expect(
          paragraphs[i].wordStartIndex,
          paragraphs[i - 1].wordStartIndex + paragraphs[i - 1].wordCount,
          reason: 'word indexes must stay contiguous across items',
        );
      }
    });

    test('hard-splits a wall of words without breaking tokens', () {
      final doc = 'word ' * 80;
      final paragraphs = buildParagraphs(doc.trim(), maxChars: 40);
      expect(paragraphs.length, greaterThan(1));
      for (final p in paragraphs) {
        final text = doc.substring(p.start, p.end).trim();
        expect(text.split(' ').every((w) => w == 'word'), isTrue,
            reason: 'words must never be split across items');
      }
    });

    test('never splits mid-sentence for a real novel paragraph', () {
      const doc = "The elevator doors slid open slowly, and Ji Shuying's "
          'foot, which was about to step out of the elevator, froze in place. '
          'She had thought that Su Wangchen had already boarded the high-speed '
          'train back to his hometown, which is why she specifically chose this '
          'time to return to the apartment to grab some of her personal items, '
          'but she never expected to run right into Su Wangchen pasting Spring '
          'Festival couplets. '
          'A fleeting awkwardness permeated the air, and even the breathing of '
          'the two became light and shallow. '
          '"You... why haven\'t you gone home yet?" '
          'It was almost noon already, was not Su Wangchen\'s high-speed train '
          'ticket for early on the morning of the thirtieth?';
      final paragraphs = buildParagraphs(doc, maxChars: 260);
      expect(paragraphs.length, greaterThan(1));
      for (final p in paragraphs) {
        expect(_endsAtSentenceBoundary(doc, p), isTrue,
            reason: 'item [${p.start},${p.end}) must end at a sentence '
                'boundary, got "${doc.substring(p.start, p.end).trimRight()}"');
      }
    });

    test('hard-split prefers clause boundaries for very long sentences', () {
      final doc = '${List.filled(60, 'word').join(', ')}.';
      final paragraphs = buildParagraphs(doc, maxChars: 40);
      expect(paragraphs.length, greaterThan(1));
      for (final p in paragraphs) {
        final text = doc.substring(p.start, p.end).trim();
        expect(RegExp(r'[.,]$').hasMatch(text), isTrue,
            reason: 'piece must end at a comma or period: "$text"');
        final withoutPeriod = text.replaceFirst(RegExp(r'\.$'), '');
        final words =
            withoutPeriod.split(RegExp(r',\s*')).where((w) => w.isNotEmpty).toList();
        expect(words.every((w) => w == 'word'), isTrue,
            reason: 'words must stay intact: "$text"');
      }
    });
  });

  group('playback math', () {
    test('formats clock times', () {
      expect(formatClock(0), '00:00');
      expect(formatClock(59.4), '00:59');
      expect(formatClock(60), '01:00');
      expect(formatClock(3723), '1:02:03');
    });
    test('estimates document duration with playback speed scaling', () {
      // 100 words at 1.0x -> 40 seconds
      expect(estimateDocumentSeconds(100, 1.0), closeTo(40.0, 0.01));
      // 100 words at 2.0x -> 20 seconds
      expect(estimateDocumentSeconds(100, 2.0), closeTo(20.0, 0.01));
      // 100 words at 1.5x -> 26.67 seconds
      expect(estimateDocumentSeconds(100, 1.5), closeTo(26.666, 0.01));
    });
  });
}

bool _endsAtSentenceBoundary(String doc, DisplayParagraph paragraph) {
  final text = doc.substring(paragraph.start, paragraph.end).trimRight();
  if (text.isEmpty) return true;
  if ('.!?…'.contains(text[text.length - 1])) return true;
  if (text.length > 1 &&
      '"\'”’)]'.contains(text[text.length - 1]) &&
      '.!?…'.contains(text[text.length - 2])) {
    return true;
  }
  return false;
}
