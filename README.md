# TTS Reader (Flutter Android app)

Android client for the Speechify-style reader. See the repository
[README](../README.md) for setup, or [docs/](../docs/) for architecture, API
and deployment details.

Quick start:

```bash
flutter pub get
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000
flutter build apk --release --dart-define=API_BASE_URL=https://tts.example.com
```

Build-time variables: `API_BASE_URL`, `API_KEY`, `TTS_VOICE`.
