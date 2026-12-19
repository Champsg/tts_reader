import 'dart:collection';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../controllers/reader_controller.dart';
import '../widgets/server_settings_dialog.dart';

bool isAllowedWtrUrl(String? rawUrl) {
  if (rawUrl == null) return false;
  final trimmed = rawUrl.trim();
  if (trimmed.isEmpty) return false;
  final uri = Uri.tryParse(trimmed);
  if (uri == null) return false;
  final scheme = uri.scheme.toLowerCase();
  if (scheme == 'about' || scheme == 'data') return true;
  if (scheme != 'http' && scheme != 'https') return false;
  final host = uri.host.toLowerCase();
  return host == 'wtr-lab.com' || host.endsWith('.wtr-lab.com');
}

String? resolveWtrNavigationUrl(String rawInput) {
  final trimmed = rawInput.trim();
  if (trimmed.isEmpty) return null;
  if (trimmed.startsWith('/')) {
    return 'https://wtr-lab.com$trimmed';
  }
  final candidate = (trimmed.startsWith('http://') || trimmed.startsWith('https://'))
      ? trimmed
      : 'https://$trimmed';
  return isAllowedWtrUrl(candidate) ? candidate : null;
}

class BrowserTab {
  BrowserTab({
    required this.id,
    required this.url,
    this.title = 'Wtr Read',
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
  int _tabSeq = 0;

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
          final candidate = savedUrls[i].trim();
          final u = isAllowedWtrUrl(candidate) ? candidate : _defaultUrl;
          _tabs.add(BrowserTab(
            id: 'tab_${_tabSeq++}',
            url: u,
            title: 'Wtr Read',
          ));
        }
        _activeTabIndex = savedIndex.clamp(0, _tabs.length - 1);
      } else {
        _tabs.add(BrowserTab(
          id: 'tab_${_tabSeq++}',
          url: _defaultUrl,
          title: 'Wtr Read',
        ));
        _activeTabIndex = 0;
      }
    } catch (_) {
      if (_tabs.isEmpty) {
        _tabs.add(BrowserTab(
          id: 'tab_${_tabSeq++}',
          url: _defaultUrl,
          title: 'Wtr Read',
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
    final newUrl = (initialUrl != null && isAllowedWtrUrl(initialUrl))
        ? initialUrl.trim()
        : _defaultUrl;

    setState(() {
      _tabs.add(BrowserTab(
        id: 'tab_${_tabSeq++}',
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
        _tabs[0].title = 'Wtr Read';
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
      const bridgeScript = r'''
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
    _isStoryLine: function(text) {
      if (!text) return false;
      var noisePattern = /^(gemini|deepseek|chatgpt|gpt|claude|qwen|meta|model|translation|translated by|ch\.\s*\d+\s*\/\s*\d+|web\+?|ai)\b/i;
      return !noisePattern.test(text) && !/^chapter\s*\d+/i.test(text) && !/^#\s*\d+/i.test(text);
    },

    getStoryParagraphs: function(rootEl) {
      var lineEls = rootEl
        ? rootEl.querySelectorAll('.wtr-line')
        : document.querySelectorAll('.chapter-body .wtr-line, .chapter-container .wtr-line, .wtr-line.pr-line-array');
      var seen = [];
      var paragraphs = [];
      if (lineEls && lineEls.length > 0) {
        for (var i = 0; i < lineEls.length; i++) {
          var el = lineEls[i];
          if (seen.indexOf(el) !== -1) continue;
          seen.push(el);
          if (el.classList.contains('wtr-title-blur') || el.querySelector('.wtr-title-blur')) continue;
          var text = el.textContent.trim();
          if (!this._isStoryLine(text)) continue;
          paragraphs.push({ text: text, el: el, index: paragraphs.length });
        }
      }
      return paragraphs;
    },

    getChapterContext: function(explicitChapterNo) {
      var nextData = null;
      try {
        var nextEl = document.getElementById('__NEXT_DATA__');
        if (nextEl && nextEl.textContent) nextData = JSON.parse(nextEl.textContent);
      } catch(e) {}
      var pageProps = (nextData && nextData.props && nextData.props.pageProps) ? nextData.props.pageProps : {};
      var serieData = (pageProps.serie && pageProps.serie.serie_data) ? pageProps.serie.serie_data : {};
      var path = window.location.pathname || '';
      var rawMatch = path.match(/\/novel\/(\d+)\//i);
      var langMatch = path.match(/^\/([a-z]{2}(?:-[a-z]{2})?)\/novel\//i);
      var chapMatch = path.match(/\/chapter-(\d+)/i);
      var search = new URLSearchParams(window.location.search || '');
      var rawId = rawMatch ? Number(rawMatch[1]) : (serieData.raw_id || null);
      var language = langMatch ? langMatch[1] : ((pageProps.query && pageProps.query.locale) || 'en');
      var translate = search.get('service') || (pageProps.active_service && pageProps.active_service.id) || 'ai';
      var chapterNo = explicitChapterNo != null
        ? Number(explicitChapterNo)
        : (chapMatch ? Number(chapMatch[1]) : (pageProps.chapter && pageProps.chapter.order != null ? Number(pageProps.chapter.order) : null));
      return {
        rawId: rawId,
        language: language,
        translate: translate,
        chapterNo: chapterNo,
        chapterCountLimit: serieData.chapter_count ? Number(serieData.chapter_count) : null
      };
    },

    _decryptBody: async function(raw) {
      if (!raw || typeof raw !== 'string') return raw;
      var isArr = raw.indexOf('arr:') === 0;
      var payload = isArr ? raw.slice(4) : (raw.indexOf('str:') === 0 ? raw.slice(4) : raw);
      var parts = payload.split(':');
      if (parts.length !== 3) throw new Error('Invalid encrypted payload');
      var b64 = function(s) { return Uint8Array.from(atob(s), function(c) { return c.charCodeAt(0); }); };
      var iv = b64(parts[0]), tag = b64(parts[1]), ct = b64(parts[2]);
      var combined = new Uint8Array(ct.length + tag.length);
      combined.set(ct);
      combined.set(tag, ct.length);
      var keyBytes = new TextEncoder().encode('IJAFUUxjM25hyzL2AZrn0wl7cESED6Ru'.slice(0, 32));
      var key = await crypto.subtle.importKey('raw', keyBytes, { name: 'AES-GCM' }, false, ['decrypt']);
      var dec = await crypto.subtle.decrypt({ name: 'AES-GCM', iv: iv }, key, combined);
      var txt = new TextDecoder().decode(dec);
      return isArr ? JSON.parse(txt) : txt;
    },

    _resolveTerms: function(text, glossaryData) {
      if (!text || !glossaryData || !Array.isArray(glossaryData.terms)) return text;
      return text.replace(/※(\d+)[⛬〓]/g, function(m, num) {
        var entry = glossaryData.terms[parseInt(num, 10)];
        if (!entry) return m;
        return (entry[0] || entry[1] || m).replace(/_/g, ' ');
      });
    },

    _extractBodyLines: function(body, glossaryData) {
      var self = this;
      var lines = [];
      function walk(item) {
        if (!item) return;
        if (typeof item === 'string') {
          var clean = self._resolveTerms(item, glossaryData).trim();
          if (self._isStoryLine(clean)) lines.push(clean);
          return;
        }
        if (Array.isArray(item)) {
          item.forEach(walk);
          return;
        }
        if (Array.isArray(item.list)) {
          var joined = item.list.map(function(sub) {
            return typeof sub === 'string' ? sub : (sub && sub.text ? sub.text : '');
          }).join(' ');
          var cleanList = self._resolveTerms(joined, glossaryData).trim();
          if (self._isStoryLine(cleanList)) lines.push(cleanList);
          return;
        }
        if (typeof item.text === 'string') {
          var cleanText = self._resolveTerms(item.text, glossaryData).trim();
          if (self._isStoryLine(cleanText)) lines.push(cleanText);
        }
      }
      walk(body);
      return lines;
    },

    extractChaptersFrom: async function(startParagraphIndex, startChapterNo, chapterCount) {
      var count = Math.max(1, Math.min(10, Number(chapterCount) || 1));
      var ctx = this.getChapterContext(startChapterNo);
      var firstContainer = ctx.chapterNo != null ? document.getElementById('chapter-' + ctx.chapterNo) : null;
      var firstParas = this.getStoryParagraphs(firstContainer).map(function(p) { return p.text; });
      if (firstParas.length === 0) {
        firstParas = this.getStoryParagraphs().map(function(p) { return p.text; });
      }
      if (firstParas.length === 0) {
        return JSON.stringify({ text: '', chaptersCopied: 0, requestedChapters: count, paragraphCount: 0, stopReason: 'No story text found.' });
      }
      var startIdx = Math.max(0, Math.min(Number(startParagraphIndex) || 0, firstParas.length - 1));
      var selectedFirst = firstParas.slice(startIdx);
      var chunks = [selectedFirst.join('\n\n')];
      var totalParas = selectedFirst.length;
      var chaptersCopied = 1;
      var stopReason = '';

      if (count > 1) {
        if (!ctx.rawId || ctx.chapterNo == null) {
          stopReason = 'Multi-chapter copy requires an open WTR chapter page.';
        } else {
          for (var offset = 1; offset < count; offset++) {
            var nextNo = ctx.chapterNo + offset;
            if (ctx.chapterCountLimit && nextNo > ctx.chapterCountLimit) {
              stopReason = 'Reached last chapter (' + ctx.chapterCountLimit + ').';
              break;
            }
            var domContainer = document.getElementById('chapter-' + nextNo);
            if (domContainer) {
              var domParas = this.getStoryParagraphs(domContainer).map(function(p) { return p.text; });
              if (domParas.length > 0) {
                chunks.push(domParas.join('\n\n'));
                totalParas += domParas.length;
                chaptersCopied++;
                continue;
              }
            }
            try {
              var resp = await fetch('/api/reader/get', {
                method: 'POST',
                credentials: 'include',
                headers: { 'Content-Type': 'application/json' },
                body: JSON.stringify({
                  translate: ctx.translate,
                  language: ctx.language,
                  raw_id: ctx.rawId,
                  chapter_no: nextNo
                })
              });
              var json = await resp.json();
              if (!json || !json.success) {
                if (json && json.requireTurnstile) {
                  stopReason = 'Verification required on chapter ' + nextNo + '.';
                } else if (json && json.code === 'CHAPTER_LOCKED') {
                  stopReason = 'Chapter ' + nextNo + ' is locked.';
                } else {
                  stopReason = (json && (json.code || json.error)) || ('Could not load chapter ' + nextNo + '.');
                }
                break;
              }
              var payload = json.data;
              if (!payload && json.content_url) {
                var cResp = await fetch(json.content_url, { credentials: 'include' });
                var cJson = await cResp.json();
                payload = (cJson && cJson.data) ? cJson.data : cJson;
              }
              var inner = (payload && payload.data) ? payload.data : payload;
              var body = inner && inner.body;
              if (inner && inner.encrypted && body) {
                body = await this._decryptBody(body);
              }
              var lines = this._extractBodyLines(body, inner && inner.glossary_data);
              if (lines.length === 0) {
                stopReason = 'Chapter ' + nextNo + ' had no readable text.';
                break;
              }
              chunks.push(lines.join('\n\n'));
              totalParas += lines.length;
              chaptersCopied++;
            } catch (err) {
              stopReason = 'Failed while fetching chapter ' + nextNo + '.';
              break;
            }
          }
        }
      }

      return JSON.stringify({
        text: chunks.join('\n\n'),
        chaptersCopied: chaptersCopied,
        requestedChapters: count,
        paragraphCount: totalParas,
        stopReason: stopReason
      });
    },

    initTapToCopy: function() {
      var self = this;
      var paras = this.getStoryParagraphs();
      paras.forEach(function(item, idx) {
        if (item.el.getAttribute('data-copy-bound') === 'true') return;
        item.el.setAttribute('data-copy-bound', 'true');
        item.el.addEventListener('click', function(e) {
          if (e.target.closest('button, a, input, select, textarea, [role="button"], .btn, svg')) return;
          if (item.el.classList.contains('wtr-title-blur') || item.el.querySelector('.wtr-title-blur')) return;
          var container = item.el.closest('.chapter-container, [id^="chapter-"]');
          var chapMatch = container && container.id ? container.id.match(/chapter-(\d+)/i) : null;
          var explicitNo = chapMatch ? Number(chapMatch[1]) : null;
          var chapterParas = container ? self.getStoryParagraphs(container) : paras;
          var localIdx = idx;
          for (var i = 0; i < chapterParas.length; i++) {
            if (chapterParas[i].el === item.el) {
              localIdx = i;
              break;
            }
          }
          var ctx = self.getChapterContext(explicitNo);
          if (window.flutter_inappwebview) {
            window.flutter_inappwebview.callHandler('onParagraphTapped', {
              paragraphIndex: localIdx,
              text: item.text,
              totalParagraphs: chapterParas.length,
              chapterNo: ctx.chapterNo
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

  Future<Map<String, dynamic>?> _extractChapters(
    int startParagraphIndex, {
    int? startChapterNo,
    int chapterCount = 1,
  }) async {
    final controller = _activeTab?.controller;
    if (controller == null) return null;
    try {
      final result = await controller.callAsyncJavaScript(
        functionBody: '''
          if (!window.wtrReaderBridge) return null;
          return await window.wtrReaderBridge.extractChaptersFrom(startIdx, startChapterNo, chapterCount);
        ''',
        arguments: {
          'startIdx': startParagraphIndex,
          'startChapterNo': startChapterNo,
          'chapterCount': chapterCount,
        },
      );
      final raw = result?.value;
      if (raw is String && raw.isNotEmpty) {
        return jsonDecode(raw) as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('Multi-chapter extract error: $e');
    }
    return null;
  }

  Future<bool> _copyChaptersFromParagraph(
    int startParagraphIndex, {
    int? startChapterNo,
    int chapterCount = 1,
    bool openReader = false,
  }) async {
    var extracted = await _extractChapters(
      startParagraphIndex,
      startChapterNo: startChapterNo,
      chapterCount: chapterCount,
    );
    var combinedText = extracted?['text'] as String? ?? '';
    var copiedChapters = (extracted?['chaptersCopied'] as num?)?.toInt() ?? 1;
    var paraCount = (extracted?['paragraphCount'] as num?)?.toInt() ?? 0;
    var stopReason = extracted?['stopReason'] as String? ?? '';

    if (extracted == null) {
      final allParagraphs = await _getCleanParagraphs();
      if (allParagraphs.isNotEmpty) {
        final startIndex = startParagraphIndex.clamp(0, allParagraphs.length - 1);
        final selected = allParagraphs.sublist(startIndex);
        combinedText = selected.join('\n\n');
        paraCount = selected.length;
        copiedChapters = 1;
        if (chapterCount > 1) {
          stopReason = 'Copied current chapter only.';
        }
      }
    }

    if (combinedText.isEmpty) {
      _showSnackbar(
        stopReason.isNotEmpty ? stopReason : 'No story text found to copy.',
        isError: true,
      );
      return false;
    }

    await Clipboard.setData(ClipboardData(text: combinedText));
    if (mounted) {
      context.read<ReaderController>().setInAppCopiedText(combinedText);
    }

    if (openReader) {
      widget.onOpenFullReader?.call();
      if (stopReason.isNotEmpty) {
        _showSnackbar('Loaded $copiedChapters chapter(s). $stopReason');
      }
    } else {
      final chapterLabel = copiedChapters == 1 ? '1 chapter' : '$copiedChapters chapters';
      final suffix = stopReason.isNotEmpty ? ' ($stopReason)' : '';
      _showSnackbar('Copied $chapterLabel ($paraCount paragraphs) to clipboard!$suffix', isSuccess: true);
    }
    return true;
  }

  Future<void> _copyFromParagraph(int startParagraphIndex) async {
    await _copyChaptersFromParagraph(startParagraphIndex, chapterCount: 1);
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
  void _showParagraphActionSheet(
    int paragraphIdx,
    String paragraphText,
    int totalParas, {
    int? chapterNo,
  }) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF141824),
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) {
        final remainingCount = totalParas - paragraphIdx;
        int selectedChapters = 1;
        bool isCopying = false;
        return StatefulBuilder(
          builder: (sheetCtx, setSheetState) {
            final chapterLabel = selectedChapters == 1 ? '1 Chapter' : '$selectedChapters Chapters';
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
                                chapterNo != null
                                    ? 'Ch. $chapterNo · Paragraph ${paragraphIdx + 1} of $totalParas'
                                    : 'Starting at Paragraph ${paragraphIdx + 1} of $totalParas',
                                style: const TextStyle(color: Color(0xFF818CF8), fontSize: 12, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(paragraphText, style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 13, height: 1.4), maxLines: 3, overflow: TextOverflow.ellipsis),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Chapters to Copy (1–10)',
                          style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                        Text(
                          chapterNo != null
                              ? (selectedChapters == 1
                                  ? 'Ch. $chapterNo'
                                  : 'Ch. $chapterNo–${chapterNo + selectedChapters - 1}')
                              : chapterLabel,
                          style: const TextStyle(color: Color(0xFF818CF8), fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    for (final rowStart in [1, 6]) ...[
                      Row(
                        children: [
                          for (int count = rowStart; count < rowStart + 5; count++)
                            Expanded(
                              child: Padding(
                                padding: EdgeInsets.only(right: count < rowStart + 4 ? 6 : 0),
                                child: InkWell(
                                  onTap: isCopying ? null : () => setSheetState(() => selectedChapters = count),
                                  borderRadius: BorderRadius.circular(8),
                                  child: Container(
                                    height: 36,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: selectedChapters == count ? const Color(0xFF6366F1) : const Color(0xFF0F172A),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: selectedChapters == count ? const Color(0xFF818CF8) : const Color(0xFF334155),
                                      ),
                                    ),
                                    child: Text(
                                      '$count',
                                      style: TextStyle(
                                        color: selectedChapters == count ? Colors.white : const Color(0xFFCBD5E1),
                                        fontSize: 13,
                                        fontWeight: selectedChapters == count ? FontWeight.w700 : FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      if (rowStart == 1) const SizedBox(height: 6),
                    ],
                    const SizedBox(height: 14),
                    FilledButton.icon(
                      onPressed: isCopying
                          ? null
                          : () async {
                              setSheetState(() => isCopying = true);
                              await _copyChaptersFromParagraph(
                                paragraphIdx,
                                startChapterNo: chapterNo,
                                chapterCount: selectedChapters,
                              );
                              if (ctx.mounted) Navigator.pop(ctx);
                            },
                      icon: isCopying
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.content_copy_rounded, size: 18),
                      label: Text(
                        isCopying
                            ? 'Copying $chapterLabel...'
                            : (selectedChapters == 1
                                ? 'Copy 1 Chapter from Here ($remainingCount Paragraphs)'
                                : 'Copy $chapterLabel from Here'),
                      ),
                      style: FilledButton.styleFrom(backgroundColor: const Color(0xFF6366F1), padding: const EdgeInsets.symmetric(vertical: 14)),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: isCopying
                                ? null
                                : () async {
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
                            onPressed: isCopying
                                ? null
                                : () async {
                                    setSheetState(() => isCopying = true);
                                    await _copyChaptersFromParagraph(
                                      paragraphIdx,
                                      startChapterNo: chapterNo,
                                      chapterCount: selectedChapters,
                                      openReader: true,
                                    );
                                    if (ctx.mounted) Navigator.pop(ctx);
                                  },
                            icon: const Icon(Icons.open_in_new_rounded, size: 16),
                            label: const Text('Read in Studio'),
                            style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 12)),
                          ),
                        ),
                      ],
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
    final resolved = resolveWtrNavigationUrl(url);
    if (resolved == null) {
      _urlInputController.text = _activeTab?.url ?? _defaultUrl;
      _showSnackbar('Only wtr-lab.com is allowed in Wtr Read.', isError: true);
      return;
    }
    _activeTab?.controller?.loadUrl(urlRequest: URLRequest(url: WebUri(resolved)));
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
    final showBar = context.watch<ReaderController>().showBrowserBar;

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
        appBar: showBar
            ? PreferredSize(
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
                                          hintText: 'Enter wtr-lab.com URL...',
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
                                } else if (val == 'toggle_bar') {
                                  context.read<ReaderController>().setShowBrowserBar(false);
                                } else if (val == 'settings') {
                                  showServerSettingsDialog(context);
                                }
                              },
                              itemBuilder: (ctx) => const [
                                PopupMenuItem(
                                  value: 'search_copy',
                                  child: Row(
                                    children: [
                                      Icon(Icons.manage_search_rounded, color: Color(0xFF818CF8), size: 18),
                                      SizedBox(width: 10),
                                      Text('Copy Starting Text Phrase', style: TextStyle(color: Colors.white, fontSize: 13)),
                                    ],
                                  ),
                                ),
                                PopupMenuItem(
                                  value: 'copy_all',
                                  child: Row(
                                    children: [
                                      Icon(Icons.content_copy_rounded, color: Color(0xFF10B981), size: 18),
                                      SizedBox(width: 10),
                                      Text('Copy Entire Chapter', style: TextStyle(color: Colors.white, fontSize: 13)),
                                    ],
                                  ),
                                ),
                                PopupMenuItem(
                                  value: 'home',
                                  child: Row(
                                    children: [
                                      Icon(Icons.home_rounded, color: Color(0xFF94A3B8), size: 18),
                                      SizedBox(width: 10),
                                      Text('WTR-Lab Home', style: TextStyle(color: Colors.white, fontSize: 13)),
                                    ],
                                  ),
                                ),
                                PopupMenuItem(
                                  value: 'new_tab',
                                  child: Row(
                                    children: [
                                      Icon(Icons.add_rounded, color: Color(0xFF94A3B8), size: 18),
                                      SizedBox(width: 10),
                                      Text('Open New Tab', style: TextStyle(color: Colors.white, fontSize: 13)),
                                    ],
                                  ),
                                ),
                                PopupMenuItem(
                                  value: 'toggle_bar',
                                  child: Row(
                                    children: [
                                      Icon(Icons.visibility_off_rounded, color: Color(0xFF94A3B8), size: 18),
                                      SizedBox(width: 10),
                                      Text('Hide URL Bar', style: TextStyle(color: Colors.white, fontSize: 13)),
                                    ],
                                  ),
                                ),
                                PopupMenuItem(
                                  value: 'settings',
                                  child: Row(
                                    children: [
                                      Icon(Icons.settings_rounded, color: Color(0xFF818CF8), size: 18),
                                      SizedBox(width: 10),
                                      Text('Settings', style: TextStyle(color: Colors.white, fontSize: 13)),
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
              )
            : null,
        body: SafeArea(
          top: !showBar,
          bottom: false,
          child: Stack(
            children: [
              Column(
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
                            if (reqUrl != null && isAllowedWtrUrl(reqUrl.toString())) {
                              controller.loadUrl(urlRequest: createWindowAction.request);
                              return true;
                            }
                            if (reqUrl != null) {
                              _showSnackbar('Locked to wtr-lab.com only.', isError: true);
                            }
                            return false;
                          },
                          shouldOverrideUrlLoading: (controller, navigationAction) async {
                            if (!navigationAction.isForMainFrame) {
                              return NavigationActionPolicy.ALLOW;
                            }
                            final uri = navigationAction.request.url;
                            if (!isAllowedWtrUrl(uri?.toString())) {
                              _showSnackbar('Locked to wtr-lab.com only.', isError: true);
                              return NavigationActionPolicy.CANCEL;
                            }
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
                                  final idx = (map['paragraphIndex'] as num?)?.toInt() ?? 0;
                                  final text = map['text'] as String? ?? '';
                                  final total = (map['totalParagraphs'] as num?)?.toInt() ?? 0;
                                  final chapterNo = (map['chapterNo'] as num?)?.toInt();
                                  if (text.isNotEmpty && mounted) {
                                    _showParagraphActionSheet(
                                      idx,
                                      text,
                                      total,
                                      chapterNo: chapterNo,
                                    );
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
              if (!showBar)
                Positioned(
                  bottom: 12,
                  right: 12,
                  child: Container(
                    decoration: BoxDecoration(
                      color: const Color(0xD90F172A),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFF334155)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.visibility_rounded, size: 18, color: Color(0xFFF8FAFC)),
                          tooltip: 'Show URL Bar',
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                          onPressed: () => context.read<ReaderController>().setShowBrowserBar(true),
                        ),
                        Container(width: 1, height: 16, color: const Color(0xFF334155)),
                        IconButton(
                          icon: const Icon(Icons.settings_rounded, size: 17, color: Color(0xFF818CF8)),
                          tooltip: 'Settings',
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                          onPressed: () => showServerSettingsDialog(context),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}