import 'dart:collection';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../controllers/reader_controller.dart';

class BrowserTab {
  BrowserTab({
    required this.id,
    required this.url,
    this.title = 'WTR Browser',
  });

  final String id;
  String url;
  String title;
  InAppWebViewController? controller;
  double progress = 0.0;
  bool isLoading = false;
  bool hasStoryContent = false;
  bool canGoBack = false;
  bool canGoForward = false;
}

class BrowserScreen extends StatefulWidget {
  const BrowserScreen({super.key, this.onOpenFullReader});

  final VoidCallback? onOpenFullReader;

  @override
  State<BrowserScreen> createState() => _BrowserScreenState();
}

class _BrowserScreenState extends State<BrowserScreen> {
  final List<BrowserTab> _tabs = [];
  int _activeTabIndex = 0;
  final TextEditingController _urlInputController = TextEditingController();
  String? _loadedScriptContent;
  bool _tabsInitialized = false;

  static const String _defaultUrl = 'https://wtr-lab.com';
  static const String _kSavedTabsKey = 'browser.saved_tabs_urls';
  static const String _kSavedActiveTabKey = 'browser.saved_active_tab_index';

  BrowserTab? get _activeTab =>
      (_tabs.isNotEmpty && _activeTabIndex >= 0 && _activeTabIndex < _tabs.length)
          ? _tabs[_activeTabIndex]
          : null;

  @override
  void initState() {
    super.initState();
    _loadUserscript();
    _restoreTabsState();
  }

  @override
  void dispose() {
    _urlInputController.dispose();
    super.dispose();
  }

  Future<void> _restoreTabsState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedUrls = prefs.getStringList(_kSavedTabsKey);
      final savedIndex = prefs.getInt(_kSavedActiveTabKey) ?? 0;

      if (savedUrls != null && savedUrls.isNotEmpty) {
        _tabs.clear();
        for (int i = 0; i < savedUrls.length; i++) {
          final u = savedUrls[i].trim().isNotEmpty ? savedUrls[i].trim() : _defaultUrl;
          _tabs.add(BrowserTab(
            id: 'tab__',
            url: u,
            title: 'WTR Browser',
          ));
        }
        _activeTabIndex = savedIndex.clamp(0, _tabs.length - 1);
      } else {
        _tabs.add(BrowserTab(
          id: 'tab_init_',
          url: _defaultUrl,
          title: 'WTR Browser',
        ));
        _activeTabIndex = 0;
      }
    } catch (_) {
      if (_tabs.isEmpty) {
        _tabs.add(BrowserTab(
          id: 'tab_fallback',
          url: _defaultUrl,
          title: 'WTR Browser',
        ));
        _activeTabIndex = 0;
      }
    } finally {
      if (mounted) {
        setState(() {
          _tabsInitialized = true;
          _urlInputController.text = _activeTab?.url ?? _defaultUrl;
        });
      }
    }
  }

  Future<void> _saveTabsState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final urls = _tabs.map((t) => t.url).toList();
      await prefs.setStringList(_kSavedTabsKey, urls);
      await prefs.setInt(_kSavedActiveTabKey, _activeTabIndex);
      if (_activeTab != null) {
        await prefs.setString('browser.last_url', _activeTab!.url);
      }
    } catch (_) {}
  }

  void _addNewTab([String? initialUrl]) {
    final newUrl = (initialUrl != null && initialUrl.trim().isNotEmpty)
        ? initialUrl.trim()
        : _defaultUrl;

    setState(() {
      _tabs.add(BrowserTab(
        id: 'tab_',
        url: newUrl,
        title: 'New Tab',
      ));
      _activeTabIndex = _tabs.length - 1;
      _urlInputController.text = newUrl;
    });
    _saveTabsState();
  }

  void _closeTab(int index) {
    if (_tabs.length <= 1) {
      _tabs[0].controller?.loadUrl(
        urlRequest: URLRequest(url: WebUri(_defaultUrl)),
      );
      setState(() {
        _tabs[0].url = _defaultUrl;
        _tabs[0].title = 'WTR Browser';
        _urlInputController.text = _defaultUrl;
      });
      _saveTabsState();
      return;
    }

    setState(() {
      _tabs.removeAt(index);
      if (_activeTabIndex >= _tabs.length) {
        _activeTabIndex = _tabs.length - 1;
      }
      _urlInputController.text = _activeTab?.url ?? _defaultUrl;
    });
    _saveTabsState();
  }

  void _switchToTab(int index) {
    if (index >= 0 && index < _tabs.length) {
      setState(() {
        _activeTabIndex = index;
        _urlInputController.text = _tabs[index].url;
      });
      _saveTabsState();
    }
  }

  Future<void> _loadUserscript() async {
    try {
      final script = await rootBundle.loadString('assets/userscripts/wtr_title_blur.js');
      const bridgeScript = '''
window.GM_getValue = window.GM_getValue || function(k, d) {
  try { var v = localStorage.getItem('GM_' + k); return v !== null ? JSON.parse(v) : d; } catch(e) { return d; }
};
window.GM_setValue = window.GM_setValue || function(k, v) {
  try { localStorage.setItem('GM_' + k, JSON.stringify(v)); } catch(e) {}
};
window.GM_registerMenuCommand = window.GM_registerMenuCommand || function(name, fn) {};

(function() {
  if (!document.getElementById('wtr-copy-styles')) {
    var style = document.createElement('style');
    style.id = 'wtr-copy-styles';
    style.textContent = '.chapter-body .wtr-line, .chapter-container .wtr-line { transition: background 0.15s ease; cursor: pointer; } .chapter-body .wtr-line:hover, .chapter-container .wtr-line:hover { background: rgba(99, 102, 241, 0.15); border-radius: 4px; } .chapter-body .wtr-line:active, .chapter-container .wtr-line:active { background: rgba(99, 102, 241, 0.28); border-radius: 4px; }';
    (document.head || document.documentElement).appendChild(style);
  }

  window.wtrReaderBridge = {
    getStoryParagraphs: function() {
      var lineEls = document.querySelectorAll('.chapter-body .wtr-line, .chapter-container .wtr-line, .wtr-line.pr-line-array');
      var noisePattern = /^(gemini|deepseek|chatgpt|gpt|claude|qwen|meta|model|translation|translated by|ch\\.\\s*\\d+\\s*\\/\\s*\\d+|web\\+?|ai)\\b/i;
      var paragraphs = [];
      if (lineEls && lineEls.length > 0) {
        for (var i = 0; i < lineEls.length; i++) {
          var el = lineEls[i];
          if (el.classList.contains('wtr-title-blur') || el.querySelector('.wtr-title-blur')) continue;
          var text = el.textContent.trim();
          if (!text || noisePattern.test(text) || /^chapter\\s*\\d+/i.test(text) || /^#\\s*\\d+/i.test(text)) continue;
          paragraphs.push({ text: text, el: el, index: paragraphs.length });
        }
      }
      return paragraphs;
    },

    initTapToCopy: function() {
      var paras = this.getStoryParagraphs();
      paras.forEach(function(item, idx) {
        if (item.el.getAttribute('data-copy-bound') === 'true') return;
        item.el.setAttribute('data-copy-bound', 'true');
        item.el.addEventListener('click', function(e) {
          if (e.target.closest('button, a, input, select, textarea, [role="button"], .btn, svg')) return;
          if (item.el.classList.contains('wtr-title-blur') || item.el.querySelector('.wtr-title-blur')) return;
          if (window.flutter_inappwebview) {
            window.flutter_inappwebview.callHandler('onParagraphTapped', {
              paragraphIndex: idx,
              text: item.text,
              totalParagraphs: paras.length
            });
          }
        });
      });
    }
  };

  setInterval(function() {
    if (window.wtrReaderBridge) {
      var paras = window.wtrReaderBridge.getStoryParagraphs();
      if (paras.length > 0) {
        window.wtrReaderBridge.initTapToCopy();
        if (window.flutter_inappwebview) {
          window.flutter_inappwebview.callHandler('onStoryDetected', { count: paras.length });
        }
      }
    }
  }, 1000);
})();
''';
      setState(() { _loadedScriptContent = '$bridgeScript\n$script'; });
    } catch (e) {
      debugPrint('Error loading userscript: $e');
    }
  }
  Future<List<String>> _getCleanParagraphs() async {
    final controller = _activeTab?.controller;
    if (controller == null) return [];
    const extractJs = '''
(function() {
  try {
    var paras = window.wtrReaderBridge ? window.wtrReaderBridge.getStoryParagraphs() : [];
    return JSON.stringify(paras.map(function(p) { return p.text; }));
  } catch (err) { return JSON.stringify([]); }
})();
''';
    try {
      final res = await controller.evaluateJavascript(source: extractJs);
      if (res != null && res is String) {
        final list = jsonDecode(res) as List;
        return list.map((e) => e.toString()).toList();
      }
    } catch (e) {
      debugPrint('Extract error: $e');
    }
    return [];
  }

  Future<void> _copyFromParagraph(int startParagraphIndex) async {
    final allParagraphs = await _getCleanParagraphs();
    if (allParagraphs.isEmpty) {
      _showSnackbar('No story text found to copy.', isError: true);
      return;
    }
    final startIndex = startParagraphIndex.clamp(0, allParagraphs.length - 1);
    final selectedParagraphs = allParagraphs.sublist(startIndex);
    final combinedText = selectedParagraphs.join('\n\n');

    await Clipboard.setData(ClipboardData(text: combinedText));
    if (mounted) {
      context.read<ReaderController>().setInAppCopiedText(combinedText);
    }
    final count = selectedParagraphs.length;
    final total = allParagraphs.length;
    final String msg = startIndex == 0
        ? 'Copied entire chapter ($total paragraphs) to clipboard!'
        : 'Copied $count paragraphs (from paragraph ${startIndex + 1} to end) to clipboard!';
    _showSnackbar(msg, isSuccess: true);
  }

  Future<void> _copyFromCustomStartingText(String query) async {
    if (query.trim().isEmpty) return;
    final allParagraphs = await _getCleanParagraphs();
    if (allParagraphs.isEmpty) {
      _showSnackbar('No story text found on this page.', isError: true);
      return;
    }
    final lowerQuery = query.toLowerCase().trim();
    int matchIndex = -1;
    for (int i = 0; i < allParagraphs.length; i++) {
      if (allParagraphs[i].toLowerCase().contains(lowerQuery)) {
        matchIndex = i;
        break;
      }
    }
    if (matchIndex == -1) {
      _showSnackbar('Could not find starting text: "$query"', isError: true);
      return;
    }
    final selected = allParagraphs.sublist(matchIndex);
    final combined = selected.join('\n\n');
    await Clipboard.setData(ClipboardData(text: combined));
    if (mounted) {
      context.read<ReaderController>().setInAppCopiedText(combined);
    }
    _showSnackbar(
      'Found match at paragraph ${matchIndex + 1}! Copied ${selected.length} paragraphs to clipboard.',
      isSuccess: true,
    );
  }

  void _showCopyFromSearchDialog() {
    final searchController = TextEditingController();
    showDialog(
      context: context,
      useSafeArea: true,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF141824),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: const [
            Icon(Icons.find_in_page_rounded, color: Color(0xFF818CF8), size: 22),
            SizedBox(width: 8),
            Text('Copy From Starting Text', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Enter a phrase or sentence to start copying from:',
              style: TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: searchController,
              autofocus: true,
              style: const TextStyle(color: Colors.white, fontSize: 14),
              decoration: InputDecoration(
                hintText: 'Enter starting words...',
                hintStyle: const TextStyle(color: Color(0xFF64748B), fontSize: 13),
                filled: true,
                fillColor: const Color(0xFF0F172A),
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFF334155))),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFF334155))),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFF6366F1))),
              ),
              onSubmitted: (val) {
                Navigator.pop(ctx);
                _copyFromCustomStartingText(val);
              },
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel', style: TextStyle(color: Color(0xFF94A3B8))),
          ),
          FilledButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              _copyFromCustomStartingText(searchController.text);
            },
            icon: const Icon(Icons.copy_rounded, size: 16),
            label: const Text('Copy From Text'),
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF6366F1)),
          ),
        ],
      ),
    );
  }
  void _showParagraphActionSheet(int paragraphIdx, String paragraphText, int totalParas) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF141824),
      useSafeArea: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) {
        final remainingCount = totalParas - paragraphIdx;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(color: const Color(0xFF334155), borderRadius: BorderRadius.circular(2)),
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0F172A),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF1E293B)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.format_quote_rounded, size: 16, color: Color(0xFF818CF8)),
                          const SizedBox(width: 6),
                          Text(
                            'Starting at Paragraph ${paragraphIdx + 1} of $totalParas',
                            style: const TextStyle(color: Color(0xFF818CF8), fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(paragraphText, style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 13, height: 1.4), maxLines: 3, overflow: TextOverflow.ellipsis),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _copyFromParagraph(paragraphIdx);
                  },
                  icon: const Icon(Icons.content_copy_rounded, size: 18),
                  label: Text('Copy From Here to End ($remainingCount Paragraphs)'),
                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFF6366F1), padding: const EdgeInsets.symmetric(vertical: 14)),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          Navigator.pop(ctx);
                          await Clipboard.setData(ClipboardData(text: paragraphText));
                          if (mounted) context.read<ReaderController>().setInAppCopiedText(paragraphText);
                          _showSnackbar('Copied paragraph to clipboard!', isSuccess: true);
                        },
                        icon: const Icon(Icons.copy_rounded, size: 16),
                        label: const Text('Only This Line'),
                        style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 12)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _copyFromParagraph(0);
                        },
                        icon: const Icon(Icons.select_all_rounded, size: 16),
                        label: const Text('Copy All Chapter'),
                        style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 12)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: () async {
                    Navigator.pop(ctx);
                    final allParas = await _getCleanParagraphs();
                    final selected = allParas.sublist(paragraphIdx.clamp(0, allParas.length - 1));
                    final fullText = selected.join('\n\n');
                    await Clipboard.setData(ClipboardData(text: fullText));
                    if (mounted) context.read<ReaderController>().setInAppCopiedText(fullText);
                    widget.onOpenFullReader?.call();
                  },
                  icon: const Icon(Icons.open_in_new_rounded, size: 16, color: Color(0xFF94A3B8)),
                  label: const Text('Copy & Open in Reader Studio', style: TextStyle(color: Color(0xFF94A3B8))),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showTabsSwitcherModal() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF141824),
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (modalCtx, modalSetState) {
            return SafeArea(
              child: Container(
                constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.75),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Center(
                      child: Container(
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(color: const Color(0xFF334155), borderRadius: BorderRadius.circular(2)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.tab_rounded, color: Color(0xFF818CF8), size: 20),
                            const SizedBox(width: 8),
                            Text('Open Tabs (${_tabs.length})', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Color(0xFFF8FAFC))),
                          ],
                        ),
                        FilledButton.icon(
                          onPressed: () {
                            Navigator.pop(ctx);
                            _addNewTab();
                          },
                          icon: const Icon(Icons.add_rounded, size: 16),
                          label: const Text('New Tab', style: TextStyle(fontSize: 12)),
                          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF6366F1), padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), minimumSize: Size.zero),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: _tabs.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (itemCtx, index) {
                          final tab = _tabs[index];
                          final isActive = index == _activeTabIndex;
                          return Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: () {
                                Navigator.pop(ctx);
                                _switchToTab(index);
                              },
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                decoration: BoxDecoration(
                                  color: isActive ? const Color(0xFF1E2436) : const Color(0xFF0F172A),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: isActive ? const Color(0xFF6366F1) : const Color(0xFF1E293B), width: isActive ? 1.5 : 1.0),
                                ),
                                child: Row(
                                  children: [
                                    Icon(Icons.public_rounded, size: 18, color: isActive ? const Color(0xFF818CF8) : const Color(0xFF64748B)),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            tab.title.isNotEmpty ? tab.title : 'WTR Lab',
                                            style: TextStyle(fontSize: 13, fontWeight: isActive ? FontWeight.w600 : FontWeight.w500, color: isActive ? const Color(0xFFF8FAFC) : const Color(0xFFCBD5E1)),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          const SizedBox(height: 2),
                                          Text(tab.url, style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)), maxLines: 1, overflow: TextOverflow.ellipsis),
                                        ],
                                      ),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.close_rounded, size: 16, color: Color(0xFF94A3B8)),
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                                      onPressed: () {
                                        _closeTab(index);
                                        modalSetState(() {});
                                        if (_tabs.isEmpty) Navigator.pop(ctx);
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
  void _showSnackbar(String msg, {bool isError = false, bool isSuccess = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: const TextStyle(fontWeight: FontWeight.w500)),
        backgroundColor: isError ? const Color(0xFFDC2626) : isSuccess ? const Color(0xFF10B981) : const Color(0xFF4F46E5),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  void _navigateToUrl(String url) {
    String formatted = url.trim();
    if (formatted.isEmpty) return;
    if (!formatted.startsWith('http://') && !formatted.startsWith('https://')) {
      if (formatted.contains('.') && !formatted.contains(' ')) {
        formatted = 'https://$formatted';
      } else {
        formatted = 'https://www.google.com/search?q=${Uri.encodeComponent(formatted)}';
      }
    }
    _activeTab?.controller?.loadUrl(urlRequest: URLRequest(url: WebUri(formatted)));
  }

  @override
  Widget build(BuildContext context) {
    if (!_tabsInitialized || _tabs.isEmpty) {
      return const Scaffold(
        backgroundColor: Color(0xFF0B0E14),
        body: SafeArea(
          child: Center(
            child: CircularProgressIndicator(color: Color(0xFF6366F1)),
          ),
        ),
      );
    }

    final activeTab = _activeTab!;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final controller = activeTab.controller;
        if (controller != null && await controller.canGoBack()) {
          await controller.goBack();
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF0B0E14),
        appBar: PreferredSize(
          preferredSize: Size.fromHeight(54 + MediaQuery.paddingOf(context).top),
          child: Container(
            color: const Color(0xFF0F172A),
            child: SafeArea(
              bottom: false,
              left: true,
              right: true,
              child: SizedBox(
                height: 54,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  child: Row(
              children: [
                IconButton(
                  icon: Icon(
                    Icons.arrow_back_ios_new_rounded,
                    size: 16,
                    color: activeTab.canGoBack ? const Color(0xFFF8FAFC) : const Color(0xFF475569),
                  ),
                  tooltip: 'Back',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 30, minHeight: 36),
                  onPressed: activeTab.canGoBack ? () => activeTab.controller?.goBack() : null,
                ),
                IconButton(
                  icon: Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 16,
                    color: activeTab.canGoForward ? const Color(0xFFF8FAFC) : const Color(0xFF475569),
                  ),
                  tooltip: 'Forward',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 30, minHeight: 36),
                  onPressed: activeTab.canGoForward ? () => activeTab.controller?.goForward() : null,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Container(
                    height: 38,
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E293B),
                      borderRadius: BorderRadius.circular(19),
                      border: Border.all(color: const Color(0xFF334155)),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Row(
                      children: [
                        const Icon(Icons.lock_outline_rounded, size: 14, color: Color(0xFF10B981)),
                        const SizedBox(width: 6),
                        Expanded(
                          child: TextField(
                            controller: _urlInputController,
                            style: const TextStyle(color: Color(0xFFF8FAFC), fontSize: 13),
                            decoration: const InputDecoration(
                              hintText: 'Search or enter address...',
                              hintStyle: TextStyle(color: Color(0xFF64748B), fontSize: 12),
                              border: InputBorder.none,
                              isDense: true,
                              contentPadding: EdgeInsets.symmetric(vertical: 8),
                            ),
                            keyboardType: TextInputType.url,
                            textInputAction: TextInputAction.go,
                            onTap: () {
                              _urlInputController.selection = TextSelection(
                                baseOffset: 0,
                                extentOffset: _urlInputController.text.length,
                              );
                            },
                            onSubmitted: _navigateToUrl,
                          ),
                        ),
                        if (activeTab.isLoading)
                          const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF818CF8)),
                          )
                        else
                          IconButton(
                            icon: const Icon(Icons.refresh_rounded, size: 16, color: Color(0xFF94A3B8)),
                            tooltip: 'Reload',
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
                            onPressed: () => activeTab.controller?.reload(),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: _showTabsSwitcherModal,
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                      decoration: BoxDecoration(
                        border: Border.all(color: const Color(0xFF818CF8), width: 1.5),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        _tabs.length.toString(),
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF818CF8)),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 2),
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert_rounded, color: Color(0xFF94A3B8), size: 20),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 30, minHeight: 36),
                  color: const Color(0xFF141824),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  onSelected: (val) {
                    if (val == 'search_copy') {
                      _showCopyFromSearchDialog();
                    } else if (val == 'copy_all') {
                      _copyFromParagraph(0);
                    } else if (val == 'home') {
                      _navigateToUrl('https://wtr-lab.com');
                    } else if (val == 'new_tab') {
                      _addNewTab();
                    }
                  },
                  itemBuilder: (ctx) => [
                    const PopupMenuItem(
                      value: 'search_copy',
                      child: Row(
                        children: [
                          Icon(Icons.manage_search_rounded, color: Color(0xFF818CF8), size: 18),
                          SizedBox(width: 10),
                          Text('Copy Starting Text Phrase', style: TextStyle(color: Colors.white, fontSize: 13)),
                        ],
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'copy_all',
                      child: Row(
                        children: [
                          Icon(Icons.content_copy_rounded, color: Color(0xFF10B981), size: 18),
                          SizedBox(width: 10),
                          Text('Copy Entire Chapter', style: TextStyle(color: Colors.white, fontSize: 13)),
                        ],
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'home',
                      child: Row(
                        children: [
                          Icon(Icons.home_rounded, color: Color(0xFF94A3B8), size: 18),
                          SizedBox(width: 10),
                          Text('WTR-Lab Home', style: TextStyle(color: Colors.white, fontSize: 13)),
                        ],
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'new_tab',
                      child: Row(
                        children: [
                          Icon(Icons.add_rounded, color: Color(0xFF94A3B8), size: 18),
                          SizedBox(width: 10),
                          Text('Open New Tab', style: TextStyle(color: Colors.white, fontSize: 13)),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  ),
  body: Column(
          children: [
            if (activeTab.isLoading)
              LinearProgressIndicator(
                value: activeTab.progress > 0 ? activeTab.progress : null,
                backgroundColor: Colors.transparent,
                color: const Color(0xFF6366F1),
                minHeight: 2.0,
              ),
            Expanded(
              child: IndexedStack(
                index: _activeTabIndex,
                children: _tabs.map((tab) {
                  return InAppWebView(
                    key: ValueKey(tab.id),
                    initialUrlRequest: URLRequest(url: WebUri(tab.url)),
                    initialSettings: InAppWebViewSettings(
                      useShouldOverrideUrlLoading: true,
                      javaScriptEnabled: true,
                      javaScriptCanOpenWindowsAutomatically: true,
                      supportMultipleWindows: true,
                      domStorageEnabled: true,
                      databaseEnabled: true,
                      thirdPartyCookiesEnabled: true,
                      clearCache: false,
                      mediaPlaybackRequiresUserGesture: false,
                      allowsInlineMediaPlayback: true,
                      mixedContentMode: MixedContentMode.MIXED_CONTENT_ALWAYS_ALLOW,
                      useHybridComposition: true,
                      allowFileAccess: true,
                      allowContentAccess: true,
                      cacheEnabled: true,
                      builtInZoomControls: true,
                      displayZoomControls: false,
                      userAgent: 'Mozilla/5.0 (Linux; Android 14; Mobile) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36',
                    ),
                    initialUserScripts: _loadedScriptContent != null
                        ? UnmodifiableListView([
                            UserScript(
                              source: _loadedScriptContent!,
                              injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
                            ),
                          ])
                        : null,
                    onCreateWindow: (controller, createWindowAction) async {
                      final reqUrl = createWindowAction.request.url;
                      if (reqUrl != null) {
                        controller.loadUrl(urlRequest: createWindowAction.request);
                        return true;
                      }
                      return false;
                    },
                    shouldOverrideUrlLoading: (controller, navigationAction) async {
                      final uri = navigationAction.request.url;
                      if (uri == null) return NavigationActionPolicy.ALLOW;
                      return NavigationActionPolicy.ALLOW;
                    },
                    onJsAlert: (controller, jsAlertRequest) async {
                      return JsAlertResponse(
                        handledByClient: false,
                        action: JsAlertResponseAction.CONFIRM,
                      );
                    },
                    onJsConfirm: (controller, jsConfirmRequest) async {
                      return JsConfirmResponse(
                        handledByClient: false,
                        action: JsConfirmResponseAction.CONFIRM,
                      );
                    },
                    onWebViewCreated: (controller) {
                      tab.controller = controller;

                      controller.addJavaScriptHandler(
                        handlerName: 'onStoryDetected',
                        callback: (args) {
                          if (mounted && !tab.hasStoryContent) {
                            setState(() => tab.hasStoryContent = true);
                          }
                        },
                      );

                      controller.addJavaScriptHandler(
                        handlerName: 'onParagraphTapped',
                        callback: (args) {
                          if (args.isNotEmpty && args[0] is Map) {
                            final map = args[0] as Map;
                            final idx = map['paragraphIndex'] as int? ?? 0;
                            final text = map['text'] as String? ?? '';
                            final total = map['totalParagraphs'] as int? ?? 0;
                            if (text.isNotEmpty && mounted) {
                              _showParagraphActionSheet(idx, text, total);
                            }
                          }
                        },
                      );
                    },
                    onLoadStart: (controller, url) async {
                      final u = url?.toString() ?? '';
                      final canBack = await controller.canGoBack();
                      final canFwd = await controller.canGoForward();
                      if (mounted) {
                        setState(() {
                          tab.isLoading = true;
                          tab.url = u;
                          tab.canGoBack = canBack;
                          tab.canGoForward = canFwd;
                          if (tab == _activeTab) {
                            _urlInputController.text = u;
                          }
                        });
                      }
                      _saveTabsState();
                    },
                    onProgressChanged: (controller, progress) {
                      if (mounted) {
                        setState(() {
                          tab.progress = progress / 100.0;
                        });
                      }
                    },
                    onTitleChanged: (controller, title) {
                      if (title != null && title.isNotEmpty && mounted) {
                        setState(() {
                          tab.title = title;
                        });
                      }
                    },
                    onLoadStop: (controller, url) async {
                      final u = url?.toString() ?? '';
                      final title = await controller.getTitle() ?? '';
                      final canBack = await controller.canGoBack();
                      final canFwd = await controller.canGoForward();

                      if (mounted) {
                        setState(() {
                          tab.isLoading = false;
                          tab.url = u;
                          if (title.isNotEmpty) tab.title = title;
                          tab.canGoBack = canBack;
                          tab.canGoForward = canFwd;
                          if (tab == _activeTab) {
                            _urlInputController.text = u;
                          }
                        });
                      }

                      if (_loadedScriptContent != null) {
                        await controller.evaluateJavascript(source: _loadedScriptContent!);
                      }

                      _saveTabsState();
                    },
                  );
                }).toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}