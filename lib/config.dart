/// Build-time and runtime configuration.
class AppConfig {
  AppConfig._();

  static const String defaultApiBaseUrl = 'http://192.168.1.49:8000';

  /// Base URL of the TTS backend.
  static String apiBaseUrl = const String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: defaultApiBaseUrl,
  );

  /// Optional API key sent as Authorization: Bearer `<key>`.
  static const String apiKey = String.fromEnvironment('API_KEY');

  /// Optional Kokoro voice name; leave empty to use the server default.
  static const String ttsVoice = String.fromEnvironment('TTS_VOICE');

  static const int chunkPageSize = 200;
  static const int prefetchCount = 4;

  static String normalizeBaseUrl(String url) {
    var formatted = url.trim();
    if (formatted.endsWith('/')) {
      formatted = formatted.substring(0, formatted.length - 1);
    }
    if (!formatted.startsWith('http://') && !formatted.startsWith('https://')) {
      formatted = 'http://$formatted';
    }
    return formatted;
  }

  static void setBaseUrl(String url) {
    apiBaseUrl = normalizeBaseUrl(url);
  }

  static Uri websocketUri(String sessionId) {
    final base = Uri.parse(apiBaseUrl);
    final scheme = base.scheme == 'https' ? 'wss' : 'ws';
    final basePath = base.path.endsWith('/')
        ? base.path.substring(0, base.path.length - 1)
        : base.path;
    return base.replace(
      scheme: scheme,
      path: '$basePath/ws/$sessionId',
    );
  }
}