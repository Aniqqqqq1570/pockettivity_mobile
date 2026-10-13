import 'package:flutter/foundation.dart';

class ApiConfig {
  const ApiConfig._();

  static String get baseUrl {
    const configured = String.fromEnvironment('POCKETTIVITY_API_BASE_URL');
    if (configured.trim().isNotEmpty) return _normalize(configured);

    final defaultHost = kIsWeb
        ? 'http://localhost:8000'
        : switch (defaultTargetPlatform) {
            TargetPlatform.android => 'http://192.168.1.15:8000',
            TargetPlatform.iOS => 'http://127.0.0.1:8000',
            _ => 'http://localhost:8000',
          };
    return '$defaultHost/api';
  }

  static String _normalize(String value) {
    final trimmed = value.trim().replaceFirst(RegExp(r'/+$'), '');
    return trimmed.endsWith('/api') ? trimmed : '$trimmed/api';
  }
}
