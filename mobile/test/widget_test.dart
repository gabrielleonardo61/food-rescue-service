
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foodrescue/app.dart';
import 'package:foodrescue/auth/auth_repository.dart';
import 'package:foodrescue/auth/auth_state.dart';
import 'package:foodrescue/auth/session.dart';
import 'package:foodrescue/auth/session_storage.dart';
import 'package:foodrescue/core/api_client.dart';
import 'package:foodrescue/customer/beranda.dart';
import 'package:foodrescue/router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

AuthState newAuth([SessionStorage? storage]) {
  final api = ApiClient(
    baseUrl: 'http://tes',
    readToken: () async => null,
    client: MockClient((request) async {
      if (request.url.path == '/auth/login') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;

        if (body['email'] == 'merchant@demo.com' &&
            body['password'] == 'password123') {
          return http.Response(
            jsonEncode({
              'access_token': 'token-tes',
              'token_type': 'bearer',
              'user': {
                'id': 1,
                'nama': 'Merchant Demo',
                'email': 'merchant@demo.com',
                'role': 'merchant',
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }

        return http.Response(
          jsonEncode({'detail': 'Email atau password salah.'}),
          401,
          headers: {'content-type': 'application/json'},
        );
      }

      return http.Response('{}', 404);
    }),
  );

  return AuthState(
    repository: ApiAuthRepository(api),
    storage: storage ?? MemorySessionStorage(),
  );
}

void main() {
  test('role tidak bisa membuka halaman role lain', () {
    const status = AuthStatus.loggedIn;
    expect(redirectFor(status, UserRole.customer, '/merchant'), '/customer');
    expect(redirectFor(status, UserRole.merchant, '/merchant'), isNull);
    expect(redirectFor(status, UserRole.driver, '/driver/tugas'), isNull);
    expect(redirectFor(AuthStatus.loggedOut, null, '/driver'), '/');
    expect(redirectFor(AuthStatus.loading, null, '/'), '/memuat');
  });

  test('halaman daftar bisa dibuka tanpa login', () {
    expect(redirectFor(AuthStatus.loggedOut, null, '/daftar'), isNull);
  });

  test('listing dari server diurutkan menurut diskon', () {
    Map<String, dynamic> listing(int id, int khusus) => {
      'id': id,
      'nama_menu': 'Menu $id',
      'nama_merchant': 'Warung',
      'harga_normal': 10000,
      'harga_khusus': khusus,
      'stok': 1,
      'batas_waktu_pengambilan': '2026-12-05T20:00:00',
    };

    final semua = [
      dariListing(listing(1, 8000)),
      dariListing(listing(2, 4000)),
      dariListing(listing(3, 10000)),
    ];
    expect(diskonTerbesar(semua).map((l) => l.listingId), [2, 1]);
  });

  test('sesi yang ditolak server membuat aplikasi keluar', () async {
    final storage = MemorySessionStorage();
    final auth = newAuth(storage);
    await auth.login('merchant@demo.com', 'password123');

    await auth.sesiHabis('token-lain');
    expect(auth.status, AuthStatus.loggedIn);

    await auth.sesiHabis('token-tes');
    expect(auth.status, AuthStatus.loggedOut);
    expect(storage.session, isNull);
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

    final apiClient = ApiClient(
      baseUrl: 'http://tes',
      readToken: () async => null,
      client: MockClient((request) async {
        if (request.url.path == '/merchant/dashboard') {
          return http.Response(
            jsonEncode({
              'summary': {
                'menu_aktif': 1,
                'total_produksi': 20,
                'total_terjual': 15,
                'total_surplus': 5,
              },
              'chart': [
                {
                  'tanggal': '2026-12-03',
                  'produksi': 20,
                  'terjual': 15,
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }

        return http.Response('{}', 404);
      }),
    );

    await tester.pumpWidget(
      FoodRescueApp(
        auth: auth,
        apiClient: apiClient,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Masuk'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('email')),
      'merchant@demo.com',
    );
    await tester.enterText(
      find.byKey(const Key('password')),
      'password123',
    );
    await tester.tap(find.byKey(const Key('submit')));
    await tester.pumpAndSettle();

    expect(find.text('Dashboard Merchant'), findsOneWidget);
  });
}