import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:foodrescue/auth/auth_repository.dart';
import 'package:foodrescue/auth/auth_state.dart';
import 'package:foodrescue/auth/session_storage.dart';
import 'package:foodrescue/core/api_client.dart';
import 'package:foodrescue/core/tema.dart';
import 'package:foodrescue/pendaftaran/periode.dart';
import 'package:foodrescue/screens/home_screens.dart';
import 'package:foodrescue/screens/pendaftaran_screen.dart';
import 'package:foodrescue/screens/register_screen.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'antar_test.dart' show apiPalsu, balas;

Future<(AuthState, GoRouter)> _pasangRute(
  WidgetTester tester,
  ApiClient api, {
  String awal = '/',
}) async {
  final auth = AuthState(
    repository: ApiAuthRepository(api),
    storage: MemorySessionStorage(),
  );
  await auth.restore();

  final router = GoRouter(
    initialLocation: awal,
    routes: [
      GoRoute(path: '/', builder: (_, _) => const PublicHomeScreen()),
      GoRoute(
        path: '/login',
        builder: (_, _) => const Scaffold(body: Text('Halaman Masuk')),
      ),
      GoRoute(path: '/daftar', builder: (_, _) => const RegisterScreen()),
      GoRoute(path: '/mitra', builder: (_, _) => const PilihMitraScreen()),
    ],
  );
  addTearDown(router.dispose);

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthState>.value(value: auth),
        Provider<ApiClient>.value(value: api),
      ],
      child: MaterialApp.router(
        theme: buatTema(),
        locale: const Locale('id'),
        supportedLocales: const [Locale('id')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        routerConfig: router,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (auth, router);
}

Future<void> _pasangForm(
  WidgetTester tester,
  ApiClient api,
  Widget layar,
) async {
  final auth = AuthState(
    repository: ApiAuthRepository(api),
    storage: MemorySessionStorage(),
  );
  await auth.restore();

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthState>.value(value: auth),
        Provider<ApiClient>.value(value: api),
      ],
      child: MaterialApp(
        theme: buatTema(),
        locale: const Locale('id'),
        supportedLocales: const [Locale('id')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: layar,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('daftar customer memvalidasi isian dan mengirim ke server', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final diminta = <String>[];
    final api = apiPalsu((r) async {
      diminta.add(r.url.path);
      if (r.url.path == '/auth/register') {
        final body = jsonDecode(r.body) as Map<String, dynamic>;
        expect(body['nama'], 'Budi Santoso');
        expect(body['email'], 'budi@contoh.id');
        expect(body['role'], 'customer');
        return balas({'id': 10}, 201);
      }
      if (r.url.path == '/auth/login') {
        return balas({
          'access_token': 'tok-cust',
          'token_type': 'bearer',
          'user': {
            'id': 10,
            'nama': 'Budi Santoso',
            'email': 'budi@contoh.id',
            'role': 'customer',
          },
        });
      }
      return balas({}, 404);
    });

    final (auth, _) = await _pasangRute(tester, api);
    await tester.tap(find.text('Daftar sebagai customer'));
    await tester.pumpAndSettle();

    expect(find.text('Buat akun customer'), findsOneWidget);
    expect(find.text('Akun langsung aktif'), findsOneWidget);

    await tester.tap(find.byKey(const Key('submit')));
    await tester.pumpAndSettle();
    expect(find.text('Nama wajib diisi.'), findsOneWidget);
    expect(find.text('Email wajib diisi.'), findsOneWidget);
    expect(find.text('Password minimal 8 karakter.'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('nama')), 'Budi Santoso');
    await tester.enterText(find.byKey(const Key('email')), 'bukan-email');
    await tester.enterText(find.byKey(const Key('password')), 'rahasia123');
    await tester.tap(find.byKey(const Key('submit')));
    await tester.pumpAndSettle();
    expect(find.text('Format email tidak valid.'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('email')),
      ' Budi@contoh.id ',
    );
    await tester.tap(find.byKey(const Key('submit')));
    await tester.pumpAndSettle();

    expect(diminta, ['/auth/register', '/auth/login']);
    expect(auth.status, AuthStatus.loggedIn);
    expect(auth.user?.nama, 'Budi Santoso');
  });

  testWidgets('daftar customer menampilkan pesan error server dengan jelas', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final api = apiPalsu(
      (r) async => http.Response('{"detail":"Email sudah terdaftar."}', 400),
    );
    await _pasangRute(tester, api, awal: '/daftar');

    await tester.enterText(find.byKey(const Key('nama')), 'Budi');
    await tester.enterText(find.byKey(const Key('email')), 'budi@contoh.id');
    await tester.enterText(find.byKey(const Key('password')), 'rahasia123');
    await tester.tap(find.byKey(const Key('submit')));
    await tester.pumpAndSettle();

    expect(find.text('Email sudah terdaftar.'), findsOneWidget);
  });

  testWidgets('pilih mitra menampilkan status periode buka dan tutup', (
    tester,
  ) async {
    var buka = true;
    final api = apiPalsu((r) async {
      expect(r.url.path, '/pendaftaran/periode');
      return balas({
        'buka': buka,
        'kuartal': '2027-Q1',
        'tutup': '2027-01-14',
        'buka_berikutnya': '2027-04-01',
      });
    });

    await _pasangRute(tester, api, awal: '/mitra');
    expect(find.text('Pendaftaran 2027-Q1 sedang dibuka'), findsOneWidget);
    expect(find.text('Daftar sebagai Merchant'), findsOneWidget);
    expect(find.text('Daftar sebagai Driver'), findsOneWidget);
    expect(find.text('Usia minimal 17 tahun'), findsOneWidget);

    buka = false;
    await tester.fling(find.byType(ListView), const Offset(0, 300), 1000);
    await tester.pumpAndSettle();
    expect(find.text('Pendaftaran sedang ditutup'), findsOneWidget);
    expect(find.textContaining('1 April 2027'), findsOneWidget);
  });

  testWidgets('form merchant: pilih peta mengisi alamat dan ringkasan tampil sebelum kirim', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    Map<String, dynamic>? terkirim;
    final api = apiPalsu((r) async {
      if (r.url.path == '/auth/daftar-mitra') {
        terkirim = jsonDecode(r.body) as Map<String, dynamic>;
        return balas({
          'access_token': 'tok-m',
          'token_type': 'bearer',
          'user': {
            'id': 20,
            'nama': 'Sari',
            'email': 'sari@warung.id',
            'role': 'merchant',
            'status_akun': 'aktif',
          },
          'pendaftaran': {'status': 'diterima', 'alasan': <String>[]},
        }, 201);
      }
      return balas({}, 404);
    });

    final periode = Periode(
      buka: true,
      bukaBerikutnya: DateTime(2027, 4, 1),
      kuartal: '2027-Q1',
      tutup: DateTime(2027, 1, 14),
    );
    await _pasangForm(
      tester,
      api,
      FormMitraScreen(role: 'merchant', periodeAwal: periode),
    );

    await tester.enterText(find.byKey(const Key('nama')), 'Sari');
    await tester.enterText(find.byKey(const Key('email')), 'sari@warung.id');
    await tester.enterText(find.byKey(const Key('password')), 'rahasia123');
    await tester.enterText(find.byKey(const Key('nama_usaha')), 'Warung Sari');
    await tester.enterText(find.byKey(const Key('no_hp')), '08123');
    await tester.enterText(find.byKey(const Key('nib')), '123');

    await tester.tap(find.byKey(const Key('kirim_pendaftaran')));
    await tester.pumpAndSettle();
    expect(
      find.text('Gunakan nomor HP Indonesia (08... atau +628..., 10–13 digit).'),
      findsOneWidget,
    );
    expect(find.text('NIB harus terdiri dari 13 angka.'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('no_hp')), '081234567890');
    await tester.enterText(find.byKey(const Key('nib')), '');

    // Pilih lokasi dari peta contoh (mode PETA=false): alamat otomatis terisi.
    await tester.tap(find.byKey(const Key('pilih_lokasi')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Asrama UI'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextFormField>(find.byKey(const Key('alamat'))).controller?.text,
      'Asrama UI',
    );

    // Pilih jam buka & jam tutup.
    await tester.tap(find.byKey(const Key('jam_buka')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OKE'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('jam_tutup')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OKE'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('keamanan_pangan')));
    await tester.tap(find.byKey(const Key('setuju_sk')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('kirim_pendaftaran')));
    await tester.pumpAndSettle();

    expect(find.text('Kirim pendaftaran?'), findsOneWidget);
    expect(find.text('Warung Sari'), findsWidgets);
    await tester.tap(find.text('Kirim'));
    await tester.pumpAndSettle();

    expect(terkirim?['role'], 'merchant');
    expect(terkirim?['form']['alamat'], 'Asrama UI');
    expect(find.text('Pendaftaran diterima.'), findsOneWidget);
  });

  testWidgets('form driver memperingatkan motor tua dan format dokumen salah', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final api = apiPalsu((r) async => balas({}, 404));
    final periode = Periode(
      buka: true,
      bukaBerikutnya: DateTime(2027, 4, 1),
      kuartal: '2027-Q1',
      tutup: DateTime(2027, 1, 14),
    );
    await _pasangForm(
      tester,
      api,
      FormMitraScreen(role: 'driver', periodeAwal: periode),
    );

    await tester.enterText(find.byKey(const Key('no_sim')), '123');
    await tester.enterText(find.byKey(const Key('plat_nomor')), '1234');
    await tester.enterText(find.byKey(const Key('tahun_motor')), '2005');
    await tester.tap(find.byKey(const Key('kirim_pendaftaran')));
    await tester.pumpAndSettle();

    expect(find.text('Nomor SIM C harus 12–16 angka.'), findsOneWidget);
    expect(
      find.text('Format plat tidak valid (contoh: B 1234 KJA).'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Usia motor lebih dari 15 tahun'),
      findsOneWidget,
    );
  });

  testWidgets('layar daftar dan form muat di HP sempit tanpa overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final api = apiPalsu(
      (r) async => balas({
        'buka': true,
        'kuartal': '2027-Q1',
        'tutup': '2027-01-14',
        'buka_berikutnya': '2027-04-01',
      }),
    );

    await _pasangRute(tester, api, awal: '/daftar');
    expect(tester.takeException(), isNull);

    await _pasangRute(tester, api, awal: '/mitra');
    expect(tester.takeException(), isNull);
  });
}
