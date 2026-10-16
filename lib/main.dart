import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'config.dart';
import 'controllers/reader_controller.dart';
import 'screens/main_shell.dart';
import 'services/api_client.dart';
import 'services/audio_service.dart';
import 'services/session_store.dart';
import 'services/websocket_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
      systemNavigationBarColor: Color(0xFF0F172A),
      systemNavigationBarIconBrightness: Brightness.light,
      systemNavigationBarDividerColor: Colors.transparent,
    ),
  );
  final prefs = await SharedPreferences.getInstance();
  final savedUrl = prefs.getString('server_base_url');
  if (savedUrl != null && savedUrl.trim().isNotEmpty) {
    AppConfig.setBaseUrl(savedUrl);
  }

  final controller = ReaderController(
    api: ApiClient(
      baseUrl: AppConfig.apiBaseUrl,
      apiKey: AppConfig.apiKey,
    ),
    websocket: WebSocketService(apiKey: AppConfig.apiKey),
    audio: AudioService(),
    store: SessionStore(prefs),
  );
  await controller.init();
  runApp(
    ChangeNotifierProvider.value(
      value: controller,
      child: const TtsReaderApp(),
    ),
  );
}

class TtsReaderApp extends StatelessWidget {
  const TtsReaderApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'WTR Voice Reader',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0B0E14),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF6366F1),
          onPrimary: Color(0xFFFFFFFF),
          primaryContainer: Color(0xFF312E81),
          onPrimaryContainer: Color(0xFFEEF2FF),
          secondary: Color(0xFF818CF8),
          onSecondary: Color(0xFF0F172A),
          surface: Color(0xFF141824),
          onSurface: Color(0xFFF8FAFC),
          surfaceContainer: Color(0xFF1E2436),
          surfaceContainerHigh: Color(0xFF283046),
          outline: Color(0xFF334155),
          outlineVariant: Color(0xFF1E293B),
          error: Color(0xFFF87171),
          errorContainer: Color(0xFF451A1A),
          onErrorContainer: Color(0xFFFECACA),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF0B0E14),
          scrolledUnderElevation: 0,
          elevation: 0,
          centerTitle: false,
          systemOverlayStyle: SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: Brightness.light,
            statusBarBrightness: Brightness.dark,
          ),
          titleTextStyle: TextStyle(
            color: Color(0xFFF8FAFC),
            fontSize: 18,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.3,
          ),
        ),
        cardTheme: CardThemeData(
          color: const Color(0xFF141824),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: Color(0xFF1E293B), width: 1),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFF6366F1),
            foregroundColor: const Color(0xFFFFFFFF),
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            textStyle: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.1,
            ),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: const Color(0xFFF8FAFC),
            side: const BorderSide(color: Color(0xFF334155)),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
        dialogTheme: DialogThemeData(
          backgroundColor: const Color(0xFF141824),
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: Color(0xFF1E293B), width: 1),
          ),
        ),
      ),
      home: const MainShell(),
    );
  }
}
