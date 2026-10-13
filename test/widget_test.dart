import 'package:intl/date_symbol_data_local.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:pockettivity_mobile/api_service.dart';
import 'package:pockettivity_mobile/auth_token_store.dart';
import 'package:pockettivity_mobile/main.dart';
import 'package:pockettivity_mobile/pockettivity_experience.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeTokenStore implements AuthTokenStore {
  @override
  Future<String?> read() async => null;

  @override
  Future<void> write(String token) async {}

  @override
  Future<void> delete() async {}
}

class _FakeApiService extends ApiService {
  _FakeApiService()
    : super(
        client: MockClient((_) async => throw UnimplementedError()),
        tokenStore: _FakeTokenStore(),
        baseUrl: 'https://pockettivity.test/api',
      );

  bool loginCalled = false;

  @override
  Future<ApiUser?> restoreSession() async => null;

  @override
  Future<ApiSession> login({
    required String email,
    required String password,
  }) async {
    loginCalled = true;
    return const ApiSession(
      user: ApiUser(id: 1, name: 'Ayu', email: 'ayu@example.test'),
      token: 'test-token',
    );
  }

  @override
  Future<List<ApiTransaction>> listTransactions() async => [
    ApiTransaction(
      id: 9,
      clientId: 'server-record-9',
      type: 'pemasukan',
      amount: 500000,
      description: 'Cloud income',
      date: DateTime.now(),
    ),
  ];
}

void main() {
  testWidgets('Pockettivity app starts', (WidgetTester tester) async {
    await initializeDateFormatting('id_ID', null);
    await tester.pumpWidget(const PockettivityApp());
    expect(find.text('Pockettivity'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 900));
    await tester.pump();

    expect(
      find.text('Manage your money\nwith pockettivity !!'),
      findsOneWidget,
    );
  });

  testWidgets('user can add a transaction in offline mode', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await initializeDateFormatting('id_ID', null);
    await tester.pumpWidget(const PockettivityApp());
    await tester.pump(const Duration(milliseconds: 900));
    await tester.pump();

    await tester.tap(find.text('Lanjutkan tanpa akun'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Belanja');
    await tester.enterText(fields.at(1), '30000');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(find.text('Belanja'), findsOneWidget);
    expect(find.textContaining('Rp'), findsWidgets);
  });

  testWidgets('login syncs server transactions into the existing dashboard', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await initializeDateFormatting('id_ID', null);
    final api = _FakeApiService();
    await tester.pumpWidget(
      MaterialApp(home: PockettivityExperience(api: api)),
    );
    await tester.pump(const Duration(milliseconds: 900));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Login').first);
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'ayu@example.test');
    await tester.enterText(fields.at(1), 'secret123');
    await tester.tap(find.widgetWithText(FilledButton, 'Login'));
    await tester.pumpAndSettle();

    expect(api.loginCalled, isTrue);
    expect(find.text('Cloud income'), findsOneWidget);
  });
}
