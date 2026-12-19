import '../widgets/server_settings_dialog.dart';
// Main screen: paste text, then read with synchronized highlighting.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../controllers/reader_controller.dart';
import '../utils/playback_math.dart';
import '../widgets/playback_controls.dart';
import '../widgets/progress_bar.dart';
import '../widgets/reader_text.dart';

class ReaderScreen extends StatefulWidget {
  const ReaderScreen({super.key, this.isActive = false});

  final bool isActive;

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen> {
  bool _hasOfferedResume = false;

  @override
  void initState() {
    super.initState();
    if (widget.isActive) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _checkAndOfferResume());
    }
  }

  @override
  void didUpdateWidget(covariant ReaderScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive && !oldWidget.isActive) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _checkAndOfferResume());
    }
  }

  Future<void> _checkAndOfferResume() async {
    if (_hasOfferedResume || !mounted || !widget.isActive) return;
    final controller = context.read<ReaderController>();
    if (controller.pendingInAppText != null && controller.pendingInAppText!.isNotEmpty) return;
    if (controller.session != null || controller.phase != ReaderPhase.input) return;

    _hasOfferedResume = true;
    await _offerResume();
  }

  Future<void> _offerResume() async {
    final controller = context.read<ReaderController>();
    final saved = await controller.loadSavedSession();
    if (!mounted || !widget.isActive || saved == null) return;
    final resume = await showDialog<bool>(
      context: context,
      useSafeArea: true,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.history_rounded, size: 28, color: Color(0xFF818CF8)),
        title: const Text(
          'Resume Reading?',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        ),
        content: Text(
          'You have a saved reading session from '
          '${saved.savedAt.toLocal().toString().split('.').first}.',
          style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Start Fresh', style: TextStyle(color: Color(0xFF94A3B8))),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Resume'),
          ),
        ],
      ),
    );
    if (resume == true && mounted) {
      await controller.resumeSession(saved);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<ReaderController>(
      builder: (context, controller, _) {
        final isReader = controller.phase != ReaderPhase.input;
        return Scaffold(
          appBar: AppBar(
            title: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: const Color(0xFF312E81),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.graphic_eq_rounded,
                    size: 18,
                    color: Color(0xFF818CF8),
                  ),
                ),
                const SizedBox(width: 10),
                const Text('Wtr Read'),
              ],
            ),
            actions: [
              if (isReader) ...[
                TextButton.icon(
                  onPressed: controller.startFresh,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('New Text'),
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFF94A3B8),
                  ),
                ),
                const SizedBox(width: 4),
              ],
              IconButton(
                icon: const Icon(Icons.settings_rounded, color: Color(0xFF818CF8), size: 20),
                tooltip: 'Settings',
                onPressed: () => showServerSettingsDialog(context),
              ),
              const SizedBox(width: 12),
            ],
          ),
          body: SafeArea(
            child: isReader
                ? _ReaderView(controller: controller)
                : _InputView(controller: controller),
          ),
        );
      },
    );
  }
}

class _InputView extends StatefulWidget {
  const _InputView({required this.controller});

  final ReaderController controller;

  @override
  State<_InputView> createState() => _InputViewState();
}

class _InputViewState extends State<_InputView> {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FocusNode _focusNode = FocusNode();
  int _words = 0;
  int _chars = 0;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(() => setState(() {}));
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkInAppCopiedText());
  }

  @override
  void dispose() {
    _textController.dispose();
    _scrollController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _updateCounts() {
    final text = _textController.text;
    setState(() {
      _chars = text.length;
      _words = RegExp(r"[A-Za-z0-9']+")
          .allMatches(text)
          .length;
    });
  }

  void _setTextWithTopScroll(String text) {
    _textController.value = TextEditingValue(
      text: text,
      selection: const TextSelection.collapsed(offset: 0),
    );
    _updateCounts();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(0.0);
      }
    });
  }

  void _checkInAppCopiedText() {
    final inAppText = widget.controller.consumeInAppCopiedText();
    if (inAppText != null && inAppText.isNotEmpty && mounted) {
      _setTextWithTopScroll(inAppText);
    }
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data?.text != null && data!.text!.isNotEmpty && mounted) {
      _setTextWithTopScroll(data.text!);
    }
  }

  void _start() {
    widget.controller.startNewDocument(_textController.text);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isFocused = _focusNode.hasFocus;
    final isCreating = widget.controller.phase == ReaderPhase.creating;

    final inAppText = widget.controller.consumeInAppCopiedText();
    if (inAppText != null && inAppText.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _setTextWithTopScroll(inAppText);
      });
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Paste Document',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFFF8FAFC),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Instant speech synthesis with background audio prefetching.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: const Color(0xFF94A3B8),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: _pasteFromClipboard,
                icon: const Icon(Icons.content_paste_rounded, size: 16),
                label: const Text('Paste'),
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Expanded(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              decoration: BoxDecoration(
                color: const Color(0xFF141824),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isFocused ? const Color(0xFF6366F1) : const Color(0xFF1E293B),
                  width: isFocused ? 1.5 : 1.0,
                ),
                boxShadow: isFocused
                    ? [
                        BoxShadow(
                          color: const Color(0xFF6366F1).withValues(alpha: 0.15),
                          blurRadius: 12,
                          spreadRadius: 1,
                        ),
                      ]
                    : [],
              ),
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _textController,
                      scrollController: _scrollController,
                      focusNode: _focusNode,
                      onChanged: (_) => _updateCounts(),
                      expands: true,
                      maxLines: null,
                      minLines: null,
                      textAlignVertical: TextAlignVertical.top,
                      keyboardType: TextInputType.multiline,
                      style: const TextStyle(
                        fontSize: 16,
                        height: 1.8,
                        letterSpacing: 0.2,
                        color: Color(0xFFF8FAFC),
                      ),
                      decoration: const InputDecoration(
                        border: InputBorder.none,
                        hintText: 'Paste or type your English text here...',
                        hintStyle: TextStyle(
                          color: Color(0xFF64748B),
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ),
                  if (_textController.text.isNotEmpty) ...[
                    const Divider(color: Color(0xFF1E293B), height: 1),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              _InfoStatBadge(
                                icon: Icons.text_fields_rounded,
                                label: '$_words words',
                              ),
                              _InfoStatBadge(
                                icon: Icons.tag_rounded,
                                label: '$_chars chars',
                              ),
                              if (widget.controller.showEstimatedReadTime)
                                _InfoStatBadge(
                                  icon: Icons.schedule_rounded,
                                  label: '~${formatClock(estimateDocumentSeconds(_words, widget.controller.speed))}',
                                ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Clear text',
                          icon: const Icon(Icons.clear_rounded, size: 18, color: Color(0xFF64748B)),
                          onPressed: () {
                            _textController.clear();
                            _updateCounts();
                          },
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (widget.controller.errorMessage != null) ...[
            _ErrorBanner(message: widget.controller.errorMessage!),
            const SizedBox(height: 12),
          ],
          SizedBox(
            height: 52,
            child: FilledButton.icon(
              onPressed: isCreating ? null : _start,
              icon: isCreating
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    )
                  : const Icon(Icons.play_arrow_rounded, size: 22),
              label: Text(
                isCreating ? 'Preparing Reader...' : 'Start Reading',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
            ),
          ),

        ],
      ),
    );
  }
}

class _InfoStatBadge extends StatelessWidget {
  const _InfoStatBadge({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFF1E2436),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: const Color(0xFF818CF8)),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: Color(0xFFCBD5E1),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReaderView extends StatelessWidget {
  const _ReaderView({required this.controller});

  final ReaderController controller;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        if (controller.isBuffering)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 16),
            color: const Color(0xFF1E2436),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: const [
                SizedBox(
                  width: 13,
                  height: 13,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF818CF8)),
                  ),
                ),
                SizedBox(width: 10),
                Text(
                  'Preparing next audio segment...',
                  style: TextStyle(
                    fontSize: 13,
                    color: Color(0xFFCBD5E1),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        if (controller.errorMessage != null)
          _ErrorBanner(message: controller.errorMessage!),
        Expanded(
          child: Stack(
            children: [
              ReaderTextView(controller: controller),
              if (!controller.followEnabled)
                Positioned(
                  bottom: 16,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: controller.resumeFollow,
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          decoration: BoxDecoration(
                            color: const Color(0xFF312E81),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: const Color(0xFF6366F1).withValues(alpha: 0.5)),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.3),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: const [
                              Icon(Icons.center_focus_strong_rounded, size: 16, color: Color(0xFFEEF2FF)),
                              SizedBox(width: 8),
                              Text(
                                'Resume Following',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFFEEF2FF),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Container(
          margin: const EdgeInsets.fromLTRB(14, 0, 14, 6),
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
          decoration: BoxDecoration(
            color: const Color(0xFF141824),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFF1E293B)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.35),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (controller.showEstimatedReadTime) ...[
                ProgressBar(controller: controller),
                const SizedBox(height: 2),
              ],
              PlaybackControls(controller: controller),
            ],
          ),
        ),
      ],
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF451A1A),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF7F1D1D)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline_rounded, size: 18, color: Color(0xFFF87171)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                fontSize: 13,
                height: 1.4,
                color: Color(0xFFFECACA),
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

