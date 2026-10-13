# Pockettivity Mobile

Pockettivity is an offline-first Flutter finance tracker. Income and expense
transactions can sync to the Laravel API; transfers and assets remain local.

## Getting Started

## API Configuration

The API URL is centralized in `lib/api_config.dart`. By default, Flutter web
uses `http://localhost:8000/api`, Android emulators use
`http://192.168.1.15:8000/api`, and iOS simulators use `http://127.0.0.1:8000/api`.
For a physical device or hosted backend, pass the backend origin (the app adds
`/api` when it is omitted):

```sh
flutter run -d chrome --dart-define=POCKETTIVITY_API_BASE_URL=https://your-api.example.com
flutter run -d android --dart-define=POCKETTIVITY_API_BASE_URL=http://192.168.1.20:8000
```

Use HTTPS outside local development. Laravel must have its API routes,
Sanctum, and database migrations installed. The API currently syncs only
income/expense transaction fields supported by the backend; assets, transfers,
categories, and full backup remain on-device.

Authentication tokens are stored with `flutter_secure_storage`. If the API is
unavailable, transactions and assets remain available locally and queued sync
operations are retried after signing in again.

## Verification

```sh
flutter pub get
flutter analyze
flutter test
```

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
