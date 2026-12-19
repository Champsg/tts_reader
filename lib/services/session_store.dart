// Lightweight local persistence of the reading position.

import 'package:shared_preferences/shared_preferences.dart';

class SavedSession {
  const SavedSession({
    required this.text,
    required this.sessionId,
    required this.sequence,
    required this.localMs,
    required this.wordIndex,
    required this.speed,
    required this.savedAt,
  });

  final String text;
  final String sessionId;
  final int sequence;
  final int localMs;
  final int wordIndex;
  final double speed;
  final DateTime savedAt;
}

class SessionStore {
  SessionStore(this._prefs);

  final SharedPreferences _prefs;

  static const _kText = 'reader.saved_text';
  static const _kSession = 'reader.saved_session_id';
  static const _kSequence = 'reader.saved_sequence';
  static const _kLocalMs = 'reader.saved_local_ms';
  static const _kWord = 'reader.saved_word_index';
  static const _kSpeed = 'reader.saved_speed';
  static const _kSavedAt = 'reader.saved_at';
  static const _kShowEstimatedReadTime = 'settings.show_estimated_read_time';
  static const _kShowBrowserBar = 'settings.show_browser_bar';

  bool get showEstimatedReadTime => _prefs.getBool(_kShowEstimatedReadTime) ?? true;
  bool get showBrowserBar => _prefs.getBool(_kShowBrowserBar) ?? true;

  Future<void> setShowEstimatedReadTime(bool value) =>
      _prefs.setBool(_kShowEstimatedReadTime, value);

  Future<void> setShowBrowserBar(bool value) =>
      _prefs.setBool(_kShowBrowserBar, value);

  Future<void> save({
    required String text,
    required String sessionId,
    required int sequence,
    required int localMs,
    required int wordIndex,
    required double speed,
  }) async {
    await _prefs.setString(_kText, text);
    await _prefs.setString(_kSession, sessionId);
    await _prefs.setInt(_kSequence, sequence);
    await _prefs.setInt(_kLocalMs, localMs);
    await _prefs.setInt(_kWord, wordIndex);
    await _prefs.setDouble(_kSpeed, speed);
    await _prefs.setString(_kSavedAt, DateTime.now().toIso8601String());
  }

  Future<SavedSession?> load() async {
    final text = _prefs.getString(_kText);
    final sessionId = _prefs.getString(_kSession);
    if (text == null || sessionId == null || text.trim().isEmpty) return null;
    return SavedSession(
      text: text,
      sessionId: sessionId,
      sequence: _prefs.getInt(_kSequence) ?? 0,
      localMs: _prefs.getInt(_kLocalMs) ?? 0,
      wordIndex: _prefs.getInt(_kWord) ?? 0,
      speed: _prefs.getDouble(_kSpeed) ?? 1.0,
      savedAt: DateTime.tryParse(
            _prefs.getString(_kSavedAt) ?? '',
          ) ??
          DateTime.now(),
    );
  }

  Future<void> clear() async {
    await _prefs.remove(_kText);
    await _prefs.remove(_kSession);
    await _prefs.remove(_kSequence);
    await _prefs.remove(_kLocalMs);
    await _prefs.remove(_kWord);
    await _prefs.remove(_kSpeed);
    await _prefs.remove(_kSavedAt);
  }
}
