import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foodrescue/app.dart';
import 'package:foodrescue/auth/auth_repository.dart';
import 'package:foodrescue/auth/auth_state.dart';
import 'package:foodrescue/auth/session.dart';
import 'package:foodrescue/auth/session_storage.dart';
import 'package:foodrescue/core/api_client.dart';
import 'package:foodrescue/router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

AuthState newAuth([SessionStorage? storage]) => AuthState(
  repository: FakeAuthRepository(),
  storage: storage ?? MemorySessionStorage(),
);

void main() {
  test('role tidak bisa membuka halaman role lain', () {
    const status = AuthStatus.loggedIn;
    expect(redirectFor(status, UserRole.customer, '/merchant'), '/customer');
    expect(redirectFor(status, UserRole.merchant, '/merchant'), isNull);
    expect(redirectFor(status, UserRole.driver, '/driver/tugas'), isNull);
    expect(redirectFor(AuthStatus.loggedOut, null, '/driver'), '/');
    expect(redirectFor(AuthStatus.loading, null, '/'), '/memuat');
  });

  test('sesi tersimpan dipulihkan lalu hilang setelah logout', () async {
    final storage = MemorySessionStorage();
    final auth = newAuth(storage);
    await auth.login(' Merchant@demo.com ', 'password123');

    final reopened = newAuth(storage);
    await reopened.restore();
    expect(reopened.user?.role, UserRole.merchant);

    await reopened.logout();
    expect(reopened.status, AuthStatus.loggedOut);
    expect(storage.session, isNull);
  });

  test('pesan error backend diteruskan beserta token', () async {
    final api = ApiClient(
      baseUrl: 'http://tes',
      readToken: () async => 'abc',
      client: MockClient((request) async {
        expect(request.headers['Authorization'], 'Bearer abc');
        return http.Response('{"detail":"Stok habis."}', 400);
      }),
    );

    await expectLater(
      api.get('/x'),
      throwsA(
        isA<ApiException>().having((e) => e.message, 'message', 'Stok habis.'),
      ),
    );
  });

  testWidgets('login merchant membuka beranda merchant', (tester) async {
    final auth = newAuth();
    await auth.restore();
    await tester.pumpWidget(FoodRescueApp(auth: auth));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Masuk'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('email')), 'merchant@demo.com');
    await tester.enterText(find.byKey(const Key('password')), 'password123');
    await tester.tap(find.byKey(const Key('submit')));
    await tester.pumpAndSettle();

    expect(find.text('Dashboard Merchant'), findsOneWidget);
  });
}
