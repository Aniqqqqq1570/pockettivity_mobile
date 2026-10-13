import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pockettivity_mobile/api_service.dart';
import 'package:pockettivity_mobile/auth_token_store.dart';

class _MemoryTokenStore implements AuthTokenStore {
  String? token;

  @override
  Future<String?> read() async => token;

  @override
  Future<void> write(String value) async => token = value;

  @override
  Future<void> delete() async => token = null;
}

void main() {
  const baseUrl = 'https://pockettivity.test/api';

  test(
    'registration matches the Laravel request and saves its token',
    () async {
      final tokenStore = _MemoryTokenStore();
      final client = MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.toString(), '$baseUrl/register');
        expect(jsonDecode(request.body), {
          'name': 'Ayu',
          'email': 'ayu@example.test',
          'password': 'secret123',
          'password_confirmation': 'secret123',
        });
        return http.Response(
          jsonEncode({
            'data': {'id': 7, 'name': 'Ayu', 'email': 'ayu@example.test'},
            'token': 'sanctum-token',
          }),
          201,
        );
      });

      final api = ApiService(
        client: client,
        tokenStore: tokenStore,
        baseUrl: baseUrl,
      );
      final session = await api.register(
        name: 'Ayu',
        email: 'ayu@example.test',
        password: 'secret123',
        passwordConfirmation: 'secret123',
      );

      expect(session.user.id, 7);
      expect(tokenStore.token, 'sanctum-token');
    },
  );

  test('login sends the Laravel credentials and saves the token', () async {
    final tokenStore = _MemoryTokenStore();
    final client = MockClient((request) async {
      expect(request.method, 'POST');
      expect(request.url.toString(), '$baseUrl/login');
      expect(jsonDecode(request.body), {
        'email': 'ayu@example.test',
        'password': 'secret123',
      });
      return http.Response(
        jsonEncode({
          'data': {'id': 7, 'name': 'Ayu', 'email': 'ayu@example.test'},
          'token': 'login-token',
        }),
        200,
      );
    });
    final api = ApiService(
      client: client,
      tokenStore: tokenStore,
      baseUrl: baseUrl,
    );

    final session = await api.login(
      email: 'ayu@example.test',
      password: 'secret123',
    );

    expect(session.user.email, 'ayu@example.test');
    expect(tokenStore.token, 'login-token');
  });

  test('transaction writes use supported fields and map API types', () async {
    final tokenStore = _MemoryTokenStore()..token = 'sanctum-token';
    final client = MockClient((request) async {
      expect(request.method, 'POST');
      expect(request.url.toString(), '$baseUrl/transactions');
      expect(request.headers['Authorization'], 'Bearer sanctum-token');
      expect(jsonDecode(request.body), {
        'client_id': 'local-record-1',
        'type': 'pemasukan',
        'amount': 30000.0,
        'description': 'Gaji',
        'date': '2026-10-11',
      });
      return http.Response(
        jsonEncode({
          'data': {
            'id': 42,
            'client_id': 'local-record-1',
            'type': 'pemasukan',
            'amount': '30000.00',
            'description': 'Gaji',
            'date': '2026-10-11',
          },
        }),
        201,
      );
    });

    final api = ApiService(
      client: client,
      tokenStore: tokenStore,
      baseUrl: baseUrl,
    );
    final result = await api.createTransaction(
      clientId: 'local-record-1',
      type: 'Pendapatan',
      amount: 30000,
      description: 'Gaji',
      date: DateTime(2026, 10, 11),
    );

    expect(result.id, 42);
    expect(result.type, 'pemasukan');
    expect(result.amount, 30000);
  });

  test('logout revokes the token and removes it from local storage', () async {
    final tokenStore = _MemoryTokenStore()..token = 'sanctum-token';
    final client = MockClient((request) async {
      expect(request.method, 'POST');
      expect(request.url.toString(), '$baseUrl/logout');
      expect(request.headers['Authorization'], 'Bearer sanctum-token');
      return http.Response(jsonEncode({'message': 'Logged out.'}), 200);
    });

    final api = ApiService(
      client: client,
      tokenStore: tokenStore,
      baseUrl: baseUrl,
    );
    await api.logout();

    expect(tokenStore.token, isNull);
  });

  test(
    'unauthorized responses clear the token and report expired auth',
    () async {
      final tokenStore = _MemoryTokenStore()..token = 'expired-token';
      final client = MockClient(
        (_) async =>
            http.Response(jsonEncode({'message': 'Unauthenticated.'}), 401),
      );
      final api = ApiService(
        client: client,
        tokenStore: tokenStore,
        baseUrl: baseUrl,
      );

      await expectLater(
        api.listTransactions(),
        throwsA(
          isA<ApiException>()
              .having((error) => error.unauthorized, 'unauthorized', isTrue)
              .having((error) => error.statusCode, 'statusCode', 401),
        ),
      );
      expect(tokenStore.token, isNull);
    },
  );

  test('Laravel validation errors are surfaced to the caller', () async {
    final client = MockClient(
      (_) async => http.Response(
        jsonEncode({
          'message': 'The given data was invalid.',
          'errors': {
            'email': ['The provided credentials are incorrect.'],
          },
        }),
        422,
      ),
    );
    final api = ApiService(
      client: client,
      tokenStore: _MemoryTokenStore(),
      baseUrl: baseUrl,
    );

    await expectLater(
      api.login(email: 'ayu@example.test', password: 'wrong'),
      throwsA(
        isA<ApiException>().having(
          (error) => error.message,
          'message',
          'The provided credentials are incorrect.',
        ),
      ),
    );
  });

  test('network failure leaves the token intact for retry', () async {
    final tokenStore = _MemoryTokenStore()..token = 'still-valid-token';
    final client = MockClient((_) async {
      throw http.ClientException('offline');
    });
    final api = ApiService(
      client: client,
      tokenStore: tokenStore,
      baseUrl: baseUrl,
    );

    await expectLater(
      api.listTransactions(),
      throwsA(
        isA<ApiException>().having(
          (error) => error.message,
          'message',
          contains('Local data is safe'),
        ),
      ),
    );
    expect(tokenStore.token, 'still-valid-token');
  });
}
