// Virtualized reader text with per-word highlighting and tap-to-read.

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../controllers/reader_controller.dart';
import '../utils/text_tokenizer.dart';

class ReaderTextView extends StatefulWidget {
  const ReaderTextView({super.key, required this.controller});

  final ReaderController controller;

  @override
  State<ReaderTextView> createState() => _ReaderTextViewState();
}

class _ReaderTextViewState extends State<ReaderTextView> {
  final ItemScrollController _itemScroll = ItemScrollController();
  int _lastScrolledParagraph = -1;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_maybeScroll);
  }

  @override
  void didUpdateWidget(covariant ReaderTextView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_maybeScroll);
      widget.controller.addListener(_maybeScroll);
    }
  }

  void _maybeScroll() {
    final controller = widget.controller;
    if (!controller.followEnabled) return;
    final paragraph = controller.currentParagraphIndex;
    if (paragraph < 0 ||
        paragraph == _lastScrolledParagraph ||
        paragraph >= controller.paragraphs.length) {
      return;
    }
    _lastScrolledParagraph = paragraph;
    controller.ensureSummariesNear(paragraph);
    _itemScroll.scrollTo(
      index: paragraph,
      alignment: 0.35,
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    widget.controller.removeListener(_maybeScroll);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final paragraphs = widget.controller.paragraphs;
    if (paragraphs.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: const [
            Icon(Icons.article_outlined, size: 48, color: Color(0xFF475569)),
            SizedBox(height: 12),
            Text(
              'No text loaded',
              style: TextStyle(
                fontSize: 16,
                color: Color(0xFF64748B),
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      );
    }
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification is ScrollStartNotification &&
            notification.dragDetails != null) {
          widget.controller.userScrolled();
        }
        return false;
      },
      child: ScrollablePositionedList.builder(
        itemCount: paragraphs.length,
        itemScrollController: _itemScroll,
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 95),
        itemBuilder: (context, index) {
          return _ParagraphView(
            paragraph: paragraphs[index],
            controller: widget.controller,
          );
        },
      ),
    );
  }
}

class _ParagraphView extends StatefulWidget {
  const _ParagraphView({
    required this.paragraph,
    required this.controller,
  });

  final DisplayParagraph paragraph;
  final ReaderController controller;

  @override
  State<_ParagraphView> createState() => _ParagraphViewState();
}

class _ParagraphViewState extends State<_ParagraphView> {
  late final List<WordToken> _tokens;
  late final List<TapGestureRecognizer> _recognizers;
  int? _highlighted;

  @override
  void initState() {
    super.initState();
    _tokens = tokenizeParagraph(
      widget.controller.documentText,
      widget.paragraph,
    );
    _recognizers = List.generate(_tokens.length, (i) {
      return TapGestureRecognizer()
        ..onTap = () {
          widget.controller.tapWord(_tokens[i].globalIndex);
        };
    });
    widget.controller.currentWordIndex.addListener(_onWordChanged);
    _maybeHighlight(widget.controller.currentWordIndex.value, notify: false);
  }

  void _onWordChanged() {
    _maybeHighlight(
      widget.controller.currentWordIndex.value,
      notify: true,
    );
  }

  void _maybeHighlight(int word, {required bool notify}) {
    final contains = widget.paragraph.containsWord(word);
    if (!contains) {
      if (_highlighted != null) {
        _highlighted = null;
        if (notify && mounted) setState(() {});
      }
      return;
    }
    if (word != _highlighted) {
      _highlighted = word;
      if (notify && mounted) setState(() {});
    }
  }

  @override
  void dispose() {
    widget.controller.currentWordIndex.removeListener(_onWordChanged);
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const baseStyle = TextStyle(
      fontSize: 18,
      height: 1.75,
      color: Color(0xFFE2E8F0),
      letterSpacing: 0.1,
      fontWeight: FontWeight.w400,
    );
    const highlightStyle = TextStyle(
      fontSize: 18,
      height: 1.75,
      color: Color(0xFFEEF2FF),
      backgroundColor: Color(0xFF312E81),
      fontWeight: FontWeight.w600,
      letterSpacing: 0.1,
    );

    final document = widget.controller.documentText;
    final spans = <InlineSpan>[];
    var cursor = widget.paragraph.start;
    for (var i = 0; i < _tokens.length; i++) {
      final token = _tokens[i];
      if (token.start > cursor) {
        spans.add(TextSpan(text: document.substring(cursor, token.start)));
      }
      final isCurrent = token.globalIndex == _highlighted;
      spans.add(
        TextSpan(
          text: token.text,
          style: isCurrent ? highlightStyle : baseStyle,
          recognizer: _recognizers[i],
        ),
      );
      cursor = token.end;
    }
    if (cursor < widget.paragraph.end) {
      spans.add(TextSpan(text: document.substring(cursor, widget.paragraph.end)));
    }

    final hasHighlight = _highlighted != null;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: hasHighlight ? const Color(0xFF141824) : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        border: Border(
          left: BorderSide(
            color: hasHighlight ? const Color(0xFF6366F1) : Colors.transparent,
            width: 3,
          ),
        ),
      ),
      child: RichText(
        text: TextSpan(style: baseStyle, children: spans),
      ),
    );
  }
}