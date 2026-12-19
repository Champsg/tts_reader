// HTTP client for the TTS backend.

import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../models/reading_session.dart';
import '../models/tts_chunk.dart';

class ApiException implements Exception {
  const ApiException(this.statusCode, this.message);

  final int statusCode;
  final String message;

  @override
  String toString() => 'ApiException($statusCode): $message';
}

class ApiClient {
  ApiClient({
    required this.baseUrl,
    this.apiKey,
    http.Client? client,
  }) : _client = client ?? http.Client();

  String baseUrl;
  final String? apiKey;
  final http.Client _client;

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (apiKey != null && apiKey!.isNotEmpty)
          'Authorization': 'Bearer $apiKey',
      };

  Future<ReadingSession> createSession(
    String text, {
    String? voice,
    int startAtWord = 0,
  }) async {
    final response = await _client.post(
      Uri.parse('$baseUrl/session'),
      headers: _headers,
      body: jsonEncode({
        'text': text,
        if (voice != null && voice.isNotEmpty) 'voice': voice,
        'startAtWord': startAtWord,
      }),
    );
    return ReadingSession.fromJson(_decode(response));
  }

  Future<ChunkPage> fetchChunkPage(
    String sessionId, {
    int offset = 0,
    int limit = 200,
  }) async {
    final uri = Uri.parse('$baseUrl/session/$sessionId/chunks')
        .replace(queryParameters: {'offset': '$offset', 'limit': '$limit'});
    final response = await _requestWithRetry(
      () => _client.get(uri, headers: _headers),
    );
    return ChunkPage.fromJson(_decode(response));
  }

  Future<TTSChunkMetadata> fetchChunkMetadata(String chunkId) async {
    final response = await _requestWithRetry(
      () => _client.get(
        Uri.parse('$baseUrl/tts/chunk/$chunkId'),
        headers: _headers,
      ),
    );
    return TTSChunkMetadata.fromJson(_decode(response));
  }

  Future<Uint8List> downloadAudio(String chunkId) async {
    final response = await _requestWithRetry(
      () => _client.get(
        Uri.parse('$baseUrl/tts/chunk/$chunkId/audio'),
        headers: {
          if (apiKey != null && apiKey!.isNotEmpty)
            'Authorization': 'Bearer $apiKey',
        },
      ),
    );
    if (response.statusCode == 202) {
      throw const ApiException(202, 'Audio is not ready yet');
    }
    if (response.statusCode != 200) {
      throw ApiException(response.statusCode, response.body);
    }
    return response.bodyBytes;
  }

  Future<SessionStatus> fetchSessionStatus(String sessionId) async {
    final response = await _requestWithRetry(
      () => _client.get(
        Uri.parse('$baseUrl/session/$sessionId'),
        headers: _headers,
      ),
    );
    return SessionStatus.fromJson(_decode(response));
  }

  Future<void> cancelSession(String sessionId) async {
    await _client.post(
      Uri.parse('$baseUrl/session/$sessionId/cancel'),
      headers: _headers,
    );
  }

  Future<void> pruneAudio(String sessionId, int beforeSequence) async {
    final uri = Uri.parse('$baseUrl/session/$sessionId/audio')
        .replace(queryParameters: {'before': '$beforeSequence'});
    await _client.delete(uri, headers: _headers);
  }

  Future<Map<String, dynamic>> restartServer({String? overrideBaseUrl}) async {
    final target = overrideBaseUrl ?? baseUrl;
    final response = await _client
        .post(Uri.parse('$target/server/restart'), headers: _headers)
        .timeout(const Duration(seconds: 5));
    return Map<String, dynamic>.from(_decode(response) as Map);
  }

  Future<bool> waitForHealth({
    String? overrideBaseUrl,
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final target = overrideBaseUrl ?? baseUrl;
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      try {
        final response = await _client
            .get(Uri.parse('$target/health'), headers: _headers)
            .timeout(const Duration(seconds: 2));
        if (response.statusCode == 200) return true;
      } catch (_) {}
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    return false;
  }

  Future<http.Response> _requestWithRetry(
    Future<http.Response> Function() send, {
    int attempts = 3,
  }) async {
    var delay = const Duration(milliseconds: 500);
    for (var attempt = 0; attempt < attempts; attempt++) {
      try {
        final response = await send();
        if (response.statusCode < 500 || attempt == attempts - 1) {
          return response;
        }
      } on Exception {
        // Transient network errors (e.g. "connection closed before full
        // header") are retried with exponential backoff.
        if (attempt == attempts - 1) rethrow;
      }
      if (attempt < attempts - 1) {
        await Future<void>.delayed(delay);
        delay *= 2;
      }
    }
    throw const ApiException(0, 'Request failed after retries');
  }

  dynamic _decode(http.Response response) {
    if (response.statusCode >= 400) {
      String message = 'HTTP ${response.statusCode}';
      try {
        final body = jsonDecode(response.body);
        if (body is Map && body['detail'] != null) {
          final detail = body['detail'];
          message = detail is String ? detail : jsonEncode(detail);
        }
      } catch (_) {
        message = response.body.isEmpty ? message : response.body;
      }
      throw ApiException(response.statusCode, message);
    }
    return jsonDecode(utf8.decode(response.bodyBytes));
  }
}
