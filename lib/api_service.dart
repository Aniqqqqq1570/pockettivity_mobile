import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import 'api_config.dart';
import 'auth_token_store.dart';

class ApiException implements Exception {
  const ApiException(
    this.message, {
    this.statusCode,
    this.unauthorized = false,
  });

  final String message;
  final int? statusCode;
  final bool unauthorized;

  @override
  String toString() => message;
}

class ApiUser {
  const ApiUser({required this.id, required this.name, required this.email});

  final int id;
  final String name;
  final String email;

  factory ApiUser.fromJson(Object? value) {
    if (value is! Map<String, dynamic> ||
        value['id'] is! num ||
        value['name'] is! String ||
        value['email'] is! String) {
      throw const ApiException('Server returned an invalid user response.');
    }
    return ApiUser(
      id: (value['id'] as num).toInt(),
      name: value['name'] as String,
      email: value['email'] as String,
    );
  }
}

class ApiSession {
  const ApiSession({required this.user, required this.token});

  final ApiUser user;
  final String token;
}

class ApiTransaction {
  const ApiTransaction({
    required this.id,
    required this.type,
    required this.amount,
    required this.description,
    required this.date,
    this.clientId,
  });

  final int id;
  final String? clientId;
  final String type;
  final double amount;
  final String description;
  final DateTime date;

  factory ApiTransaction.fromJson(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const ApiException('Server returned an invalid transaction.');
    }
    final id = value['id'];
    final type = value['type'];
    final amount = _parseNumber(value['amount']);
    final description = value['description'];
    final date = value['date'];
    final clientId = value['client_id'];
    if (id is! num ||
        (type != 'pemasukan' && type != 'pengeluaran') ||
        amount == null ||
        !amount.isFinite ||
        amount <= 0 ||
        description is! String ||
        date is! String ||
        (clientId != null && clientId is! String)) {
      throw const ApiException('Server returned an invalid transaction.');
    }
    try {
      return ApiTransaction(
        id: id.toInt(),
        clientId: clientId as String?,
        type: type as String,
        amount: amount,
        description: description,
        date: DateTime.parse(date),
      );
    } on FormatException {
      throw const ApiException('Server returned an invalid transaction date.');
    }
  }
}

double? _parseNumber(Object? value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}

class ApiService {
  ApiService({
    http.Client? client,
    AuthTokenStore? tokenStore,
    String? baseUrl,
    this.timeout = const Duration(seconds: 12),
  }) : _client = client ?? http.Client(),
       _tokenStore = tokenStore ?? SecureAuthTokenStore(),
       _baseUrl = _normalizeBaseUrl(baseUrl ?? ApiConfig.baseUrl);

  final http.Client _client;
  final AuthTokenStore _tokenStore;
  final String _baseUrl;
  final Duration timeout;

  static String _normalizeBaseUrl(String value) =>
      value.replaceFirst(RegExp(r'/+$'), '');

  Future<ApiSession> register({
    required String name,
    required String email,
    required String password,
    required String passwordConfirmation,
  }) async {
    final response = await _request(
      'POST',
      '/register',
      authenticated: false,
      body: {
        'name': name,
        'email': email,
        'password': password,
        'password_confirmation': passwordConfirmation,
      },
    );
    return _saveSession(response);
  }

  Future<ApiSession> login({
    required String email,
    required String password,
  }) async {
    final response = await _request(
      'POST',
      '/login',
      authenticated: false,
      body: {'email': email, 'password': password},
    );
    return _saveSession(response);
  }

  Future<ApiSession> _saveSession(Map<String, dynamic> response) async {
    final token = response['token'];
    if (token is! String || token.isEmpty) {
      throw const ApiException('Server returned an invalid login response.');
    }
    final user = ApiUser.fromJson(response['data']);
    await _tokenStore.write(token);
    return ApiSession(user: user, token: token);
  }

  Future<ApiUser?> restoreSession() async {
    final token = await _tokenStore.read();
    if (token == null || token.isEmpty) return null;
    final response = await _request('GET', '/user');
    return ApiUser.fromJson(response['data']);
  }

  Future<void> logout() async {
    try {
      if ((await _tokenStore.read())?.isNotEmpty ?? false) {
        await _request('POST', '/logout');
      }
    } finally {
      await _tokenStore.delete();
    }
  }

  Future<List<ApiTransaction>> listTransactions() async {
    final response = await _request('GET', '/transactions');
    final data = response['data'];
    if (data is! List) {
      throw const ApiException('Server returned an invalid transaction list.');
    }
    return data.map(ApiTransaction.fromJson).toList();
  }

  Future<ApiTransaction> createTransaction({
    required String clientId,
    required String type,
    required double amount,
    required String description,
    required DateTime date,
  }) async {
    final response = await _request(
      'POST',
      '/transactions',
      body: {
        'client_id': clientId,
        ..._transactionPayload(
          type: type,
          amount: amount,
          description: description,
          date: date,
        ),
      },
    );
    return ApiTransaction.fromJson(response['data']);
  }

  Future<ApiTransaction> updateTransaction({
    required int id,
    required String type,
    required double amount,
    required String description,
    required DateTime date,
  }) async {
    final response = await _request(
      'PUT',
      '/transactions/$id',
      body: _transactionPayload(
        type: type,
        amount: amount,
        description: description,
        date: date,
      ),
    );
    return ApiTransaction.fromJson(response['data']);
  }

  Future<void> deleteTransaction(int id) async {
    await _request('DELETE', '/transactions/$id');
  }

  Map<String, Object> _transactionPayload({
    required String type,
    required double amount,
    required String description,
    required DateTime date,
  }) => {
    'type': switch (type) {
      'Pendapatan' => 'pemasukan',
      'Pengeluaran' => 'pengeluaran',
      _ => throw ArgumentError.value(type, 'type', 'Unsupported API type'),
    },
    'amount': amount,
    'description': description,
    'date': DateFormat('yyyy-MM-dd').format(date),
  };

  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    bool authenticated = true,
    Map<String, Object?>? body,
  }) async {
    final token = authenticated ? await _tokenStore.read() : null;
    if (authenticated && (token == null || token.isEmpty)) {
      throw const ApiException(
        'Please sign in to continue.',
        statusCode: 401,
        unauthorized: true,
      );
    }

    final request = http.Request(method, Uri.parse('$_baseUrl$path'))
      ..headers['Accept'] = 'application/json';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    if (token != null && token.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer $token';
    }

    late final http.Response response;
    try {
      final streamed = await _client.send(request).timeout(timeout);
      response = await http.Response.fromStream(streamed).timeout(timeout);
    } on TimeoutException {
      throw const ApiException('The server took too long to respond.');
    } on http.ClientException {
      throw const ApiException(
        'Unable to reach the server. Local data is safe.',
      );
    }

    final decoded = _decodeObject(response.body);
    if (response.statusCode == 401 && authenticated) {
      await _tokenStore.delete();
      throw ApiException(
        _responseMessage(decoded, fallback: 'Your session has expired.'),
        statusCode: 401,
        unauthorized: true,
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        _responseMessage(decoded, fallback: 'Request failed.'),
        statusCode: response.statusCode,
      );
    }
    return decoded;
  }

  Map<String, dynamic> _decodeObject(String body) {
    try {
      final value = jsonDecode(body);
      if (value is Map<String, dynamic>) return value;
    } on FormatException {
      throw const ApiException('Server returned invalid JSON.');
    }
    throw const ApiException('Server returned an invalid response.');
  }

  String _responseMessage(
    Map<String, dynamic> response, {
    required String fallback,
  }) {
    final errors = response['errors'];
    if (errors is Map) {
      for (final value in errors.values) {
        if (value is List && value.isNotEmpty) return value.first.toString();
      }
    }
    final message = response['message'];
    return message is String && message.isNotEmpty ? message : fallback;
  }
}
