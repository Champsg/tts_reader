import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tts_reader/controllers/reader_controller.dart';
import 'package:tts_reader/screens/browser_screen.dart';
import 'package:tts_reader/services/api_client.dart';
import 'package:tts_reader/services/session_store.dart';
import 'package:tts_reader/services/websocket_service.dart';
import 'package:tts_reader/widgets/progress_bar.dart';

import 'reader_controller_test.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('locks browser navigation strictly to wtr-lab.com', () {
    expect(isAllowedWtrUrl('https://wtr-lab.com/en'), isTrue);
    expect(isAllowedWtrUrl('https://img.wtr-lab.com/cover.png'), isTrue);
    expect(isAllowedWtrUrl('https://google.com'), isFalse);
    expect(isAllowedWtrUrl('https://evil-wtr-lab.com/en'), isFalse);
    expect(isAllowedWtrUrl('javascript:alert(1)'), isFalse);

    expect(resolveWtrNavigationUrl('/en/novel/123'), 'https://wtr-lab.com/en/novel/123');
    expect(resolveWtrNavigationUrl('wtr-lab.com/en'), 'https://wtr-lab.com/en');
    expect(resolveWtrNavigationUrl('https://example.com'), isNull);
    expect(resolveWtrNavigationUrl('some search query'), isNull);
  });

  testWidgets('ProgressBar hides bar and timers when disabled in settings', (tester) async {
    final prefs = await SharedPreferences.getInstance();
    final controller = ReaderController(
      api: ApiClient(baseUrl: 'http://fake'),
      websocket: WebSocketService(apiKey: null),
      audio: FakeAudioService(),
      store: SessionStore(prefs),
    );
    await controller.init();
    controller.totalWords = 150; // 60s -> 01:00

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ProgressBar(controller: controller)),
      ),
    );
    expect(find.byType(Slider), findsOneWidget);
    expect(find.text('00:00'), findsOneWidget);
    expect(find.text('01:00'), findsOneWidget);

    await controller.setShowEstimatedReadTime(false);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ProgressBar(controller: controller)),
      ),
    );
    expect(find.byType(Slider), findsNothing);
    expect(find.text('00:00'), findsNothing);
    expect(find.text('01:00'), findsNothing);

    controller.dispose();
  });

  test('ReaderController.restartServer handles process restart and waits for health', () async {
    var healthCalls = 0;
    final mockClient = MockClient((request) async {
      if (request.url.path == '/server/restart' && request.method == 'POST') {
        return http.Response(
          jsonEncode({'restarted': true, 'mode': 'process', 'clearedSessions': 2}),
          200,
        );
      }
      if (request.url.path == '/health') {
        healthCalls++;
        return http.Response(jsonEncode({'status': 'ok'}), 200);
      }
      return http.Response('Not found', 404);
    });

    final prefs = await SharedPreferences.getInstance();
    final controller = ReaderController(
      api: ApiClient(baseUrl: 'http://fake', client: mockClient),
      websocket: WebSocketService(apiKey: null),
      audio: FakeAudioService(),
      store: SessionStore(prefs),
    );
    await controller.init();

    final msg = await controller.restartServer(targetUrl: '127.0.0.1:8000');
    expect(msg, contains('back online'));
    expect(msg, contains('cleared 2'));
    expect(healthCalls, 1);

    controller.dispose();
  });
}
