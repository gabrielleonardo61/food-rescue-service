import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:foodrescue/auth/auth_repository.dart';
import 'package:foodrescue/auth/auth_state.dart';
import 'package:foodrescue/auth/session_storage.dart';
import 'package:foodrescue/core/api_client.dart';
import 'package:foodrescue/core/lokasi.dart';
import 'package:foodrescue/driver/driver.dart';
import 'package:foodrescue/driver/navigasi.dart';
import 'package:foodrescue/screens/customer/dampak_screen.dart';
import 'package:foodrescue/screens/customer/pesan_screen.dart';
import 'package:foodrescue/screens/driver/driver_home_screen.dart';
import 'package:foodrescue/screens/login_screen.dart';
import 'package:foodrescue/screens/merchant/merchant_location_screen.dart';
import 'package:foodrescue/widgets/peta.dart';
import 'package:geocoding/geocoding.dart' show Placemark;
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

http.Response balas(Object? isi, [int kode = 200]) => http.Response(
  jsonEncode(isi),
  kode,
  headers: {'content-type': 'application/json'},
);

ApiClient apiPalsu(Future<http.Response> Function(http.Request r) jawab) =>
    ApiClient(
      baseUrl: 'http://tes',
      readToken: () async => 'tok',
      client: MockClient(jawab),
    );

Future<void> pasang(
  WidgetTester tester,
  ApiClient api,
  Widget layar, {
  AuthState? auth,
}) async {
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => layar),
      GoRoute(
        path: '/customer/pesanan',
        builder: (_, _) => const Scaffold(body: Text('Daftar pesanan')),
      ),
      GoRoute(
        path: '/customer/dampak',
        builder: (_, _) => const DampakScreen(),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider<ApiClient>.value(value: api),
        ChangeNotifierProvider(
          create: (_) =>
              auth ??
              AuthState(
                repository: ApiAuthRepository(api),
                storage: MemorySessionStorage(),
              ),
        ),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
}

bool aktif(WidgetTester tester, String label) =>
    tester
        .widget<ButtonStyleButton>(
          find.ancestor(
            of: find.text(label),
            matching: find.bySubtype<ButtonStyleButton>(),
          ),
        )
        .onPressed !=
    null;

/// SnackBar bisa menutupi tombol; tunggu sampai hilang.
Future<void> tungguSnackBar(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpAndSettle();
}

Future<void> tunggu(WidgetTester tester, int detik) async {
  await tester.pump(Duration(seconds: detik));
  await tester.pumpAndSettle();
}

/// Server palsu layar driver tanpa tugas dan tawaran. Setiap tekan Online/Offline
/// dan kiriman posisi berkala dicatat berurutan di [kiriman]; seperti server asli,
/// tekan keenam mengunci tombol 300 detik. [online]: status saat layar dibuka.
ApiClient apiDriver(List<String> kiriman, {bool online = false}) {
  var tekan = 0;
  return apiPalsu((r) async {
    switch (r.url.path) {
      case '/driver/status':
        return balas({'online': online});
      case '/driver/online' || '/driver/offline':
        kiriman.add(r.url.pathSegments.last);
        tekan++;
        return balas({'terkunci_detik': tekan == 6 ? 300 : null});
      case '/driver/posisi':
        kiriman.add('posisi');
        return balas({'message': 'ok'});
    }
    return balas(null);
  });
}

void main() {
  test('posisi driver dikirim ke server', () async {
    late http.Request diterima;
    final api = apiPalsu((r) async {
      diterima = r;
      return balas({'message': 'Posisi disimpan.'});
    });
    await kirimPosisi(api, const Titik('Lokasi saya', -6.3488, 106.8296));

    expect(diterima.method, 'PUT');
    expect(diterima.url.path, '/driver/posisi');
    expect(jsonDecode(diterima.body), {'lat': -6.3488, 'lng': 106.8296});
  });

  test('rute tugas terbaca sesuai bentuk dari server', () async {
    final api = apiPalsu(
      (r) async => balas({
        'status': 'ke_customer',
        'legs': [
          {
            'jarak_meter': 2000,
            'durasi_detik': 480,
            'polyline': '_p~iF~ps|U_ulLnnqC',
          },
        ],
        'titik': {
          'merchant': {'lat': -6.36, 'lng': 106.83},
          'customer': {'lat': -6, 'lng': 106.82},
        },
        'tujuan': {'nama': 'Budi', 'alamat': 'Asrama UI'},
      }),
    );
    final rute = (await ambilRute(api))!;

    expect([rute.merchant.lat, rute.merchant.lng], [-6.36, 106.83]);
    expect([rute.customer.lat, rute.customer.lng], [-6.0, 106.82]);
    expect(await ambilRute(apiPalsu((r) async => balas(null))), isNull);
  });

  test('navigasi diminta dari posisi driver dan langkahnya terbaca', () async {
    late http.Request diterima;
    final api = apiPalsu((r) async {
      diterima = r;
      return balas({
        'status': 'ke_merchant',
        'jarak_meter': 2000,
        'durasi_detik': 480,
        'langkah': [
          {
            'instruksi': 'Belok kiri',
            'jarak_meter': 2000,
            'polyline': '_p~iF~ps|U_ulLnnqC',
          },
        ],
      });
    });
    final rute = (await ambilNavigasi(api, const Titik('', -6.36, 106.83)))!;

    expect(diterima.url.path, '/driver/navigasi');
    expect(diterima.url.queryParameters, {'lat': '-6.36', 'lng': '106.83'});
    expect(rute.single.instruksi, 'Belok kiri');
    expect(rute.single.jarakMeter, 2000);
    expect(rute.single.titik, [
      [38.5, -120.2],
      [40.7, -120.95],
    ]);
    final tanpaTugas = apiPalsu((r) async => balas(null));
    expect(await ambilNavigasi(tanpaTugas, const Titik('', 0, 0)), isNull);
  });

  test('petunjuk = belokan di ujung langkah tempat driver berada', () {
    // Tiga langkah lurus ke utara sepanjang bujur 106.8.
    LangkahNavigasi langkah(String instruksi, double dari, double ke, int m) =>
        LangkahNavigasi(
          instruksi: instruksi,
          jarakMeter: m,
          titik: [
            [dari, 106.8],
            [ke, 106.8],
          ],
        );
    final rute = [
      langkah('Ke arah utara', -6.2, -6.199, 111),
      langkah('Belok kanan ke Jl. A', -6.199, -6.197, 221),
      langkah('Belok kiri ke Jl. B', -6.197, -6.196, 111),
    ];
    Arah arah(double lat, [double lng = 106.8]) =>
        arahDari(rute, Titik('', lat, lng))!;

    expect(arah(-6.1995).petunjuk, 'Dalam 60 m: Belok kanan ke Jl. A');
    expect(arah(-6.1995).sisaMeter, closeTo(55.3 + 221 + 111, 0.5));
    expect(arah(-6.198).petunjuk, 'Dalam 110 m: Belok kiri ke Jl. B');
    expect(arah(-6.198).sisaMeter, closeTo(110.5 + 111, 0.5));
    expect(arah(-6.198).jarakDariRute, closeTo(0, 0.01));
    expect(arah(-6.1965).petunjuk, 'Tujuan dalam 60 m'); // langkah terakhir
    expect(arah(-6.1965).sisaMeter, closeTo(55.3, 0.5));

    // 0,001 derajat ke timur dari rute: keluar jalur.
    final keluar = arah(-6.198, 106.801);
    expect(keluar.jarakDariRute, closeTo(110.7, 0.5));
    expect(keluar.jarakDariRute, greaterThan(batasKeluarJalurMeter));

    expect(arahDari(const [], const Titik('', 0, 0)), isNull);
    expect(jarakSingkat(1234), '1,2 km');
  });

  testWidgets(
    'pesan antar memakai titik yang sama dengan saat ongkir dihitung',
    (tester) async {
      final ongkirDiminta = <Map<String, String>>[];
      final pesanan = <Object?>[];
      final api = apiPalsu((r) async {
        switch (r.url.path) {
          case '/listing':
            return balas([
              {
                'id': 1,
                'nama_menu': 'Nasi Ayam',
                'nama_merchant': 'Warung',
                'harga_normal': 20000,
                'harga_khusus': 10000,
                'stok': 3,
                'batas_waktu_pengambilan': '2099-01-01T20:00:00',
              },
            ]);
          case '/ongkir':
            ongkirDiminta.add(r.url.queryParameters);
            return balas({
              'jarak_meter': 3000,
              'ongkir': ongkirDiminta.length == 1 ? 8000 : 10500,
            });
          case '/pesanan':
            pesanan.add(jsonDecode(r.body));
            return pesanan.length == 1
                ? balas({
                    'detail': 'Lokasi toko baru saja berubah, cek ongkir lagi.',
                  }, 400)
                : balas({'message': 'Pesanan dibuat.', 'id': 5}, 201);
        }
        return balas({'detail': 'Tidak ada.'}, 404);
      });
      await pasang(tester, api, const PesanScreen(listingId: 1));

      await tester.tap(find.text('Diantar'));
      await tester.pumpAndSettle();
      expect(aktif(tester, 'Konfirmasi Pesanan'), isFalse);
      expect(find.byType(TextField), findsNothing); // muncul setelah ada titik

      await tester.tap(find.text('Pilih lokasi antar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Asrama UI'));
      await tester.pumpAndSettle();
      // Alamat terisi dari titik, jadi tanpa mengetik pun bisa dikonfirmasi.
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Asrama UI',
      );
      expect(find.text('Ganti titik di peta'), findsOneWidget);
      expect(find.text('Ongkir: Rp8.000'), findsOneWidget);
      expect(find.text('Total dengan ongkir: Rp18.000'), findsOneWidget);
      expect(aktif(tester, 'Konfirmasi Pesanan'), isTrue);
      await tester.enterText(find.byType(TextField), '   ');
      await tester.pump();
      expect(aktif(tester, 'Konfirmasi Pesanan'), isFalse); // alamat kosong
      expect(find.text('Alamat tidak boleh kosong.'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '  Jl. Melati 5  ');
      await tester.pump();
      await tester.tap(find.text('Konfirmasi Pesanan'));
      await tester.pumpAndSettle();

      // Ditolak: pesan server tampil dan ongkir dihitung ulang.
      expect(
        find.text('Lokasi toko baru saja berubah, cek ongkir lagi.'),
        findsOneWidget,
      );
      expect(find.text('Ongkir: Rp10.500'), findsOneWidget);
      await tungguSnackBar(tester);

      await tester.tap(find.text('Konfirmasi Pesanan'));
      await tester.pumpAndSettle();
      expect(find.text('Daftar pesanan'), findsOneWidget);

      expect(ongkirDiminta, hasLength(2));
      for (final q in ongkirDiminta) {
        expect(q['listing_id'], '1');
        expect(double.parse(q['lat']!), -6.3488);
        expect(double.parse(q['lng']!), 106.8296);
      }
      expect(pesanan, hasLength(2));
      expect(
        pesanan,
        everyElement({
          'listing_id': 1,
          'jumlah': 1,
          'metode': 'antar',
          'alamat_antar': 'Jl. Melati 5',
          'lat': -6.3488,
          'lng': 106.8296,
        }),
      );
    },
  );

  testWidgets('ongkir gagal karena Google dicoba lagi sendiri', (tester) async {
    var diminta = 0;
    var gagalSampai = 2; // permintaan ke berapa yang masih gagal
    var kodeGagal = 503; // 503 = Google gagal
    final api = apiPalsu((r) async {
      switch (r.url.path) {
        case '/listing':
          return balas([
            {
              'id': 1,
              'nama_menu': 'Nasi Ayam',
              'nama_merchant': 'Warung',
              'harga_normal': 20000,
              'harga_khusus': 10000,
              'stok': 3,
              'batas_waktu_pengambilan': '2099-01-01T20:00:00',
            },
          ]);
        case '/ongkir':
          diminta++;
          return diminta <= gagalSampai
              ? balas({'detail': 'Ditolak server.'}, kodeGagal)
              : balas({'jarak_meter': 3000, 'ongkir': 8000});
      }
      return balas({'detail': 'Tidak ada.'}, 404);
    });
    await pasang(tester, api, const PesanScreen(listingId: 1));
    await tester.tap(find.text('Diantar'));
    await tester.pumpAndSettle();

    Future<void> pilihTitik(String tombol) async {
      await tester.tap(find.text(tombol));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Asrama UI'));
      await tester.pumpAndSettle();
    }

    // Gagal dua kali lalu berhasil: customer cukup menunggu.
    await pilihTitik('Pilih lokasi antar');
    expect(find.text('Menghitung ongkir...'), findsOneWidget);
    await tunggu(tester, 3);
    expect(find.text('Menghitung ongkir...'), findsOneWidget);
    await tunggu(tester, 3);
    expect(find.text('Ongkir: Rp8.000'), findsOneWidget);
    expect(diminta, 3);
    expect(find.text('Coba Lagi'), findsNothing);

    // Selalu gagal: berhenti setelah 3 percobaan ulang, pesan tanpa tombol.
    diminta = 0;
    gagalSampai = 99;
    await pilihTitik('Ganti titik di peta');
    for (var i = 0; i < 3; i++) {
      await tunggu(tester, 3);
    }
    expect(diminta, 4);
    expect(
      find.text(
        'Ongkir belum bisa dihitung. Pilih titik lagi beberapa saat kemudian.',
      ),
      findsOneWidget,
    );
    expect(find.text('Coba Lagi'), findsNothing);
    expect(aktif(tester, 'Konfirmasi Pesanan'), isFalse);
    await tunggu(tester, 30);
    expect(diminta, 4); // tidak mencoba terus-menerus

    // Bukan karena Google (misalnya jatah habis): tidak dicoba lagi.
    diminta = 0;
    kodeGagal = 429;
    await pilihTitik('Ganti titik di peta');
    await tunggu(tester, 30);
    expect(diminta, 1);
    expect(find.text('Ditolak server.'), findsOneWidget);
  });

  testWidgets('server terputus dicek tiap 3 detik sampai tersambung lagi', (
    tester,
  ) async {
    var putus = true;
    final diminta = <String>[];
    final api = apiPalsu((r) async {
      diminta.add(r.url.path);
      if (putus) throw http.ClientException('koneksi putus');
      // Balasan error pun berarti server tersambung.
      return balas({'detail': 'Tidak ada.'}, 404);
    });
    await expectLater(
      api.get('/x'),
      throwsA(
        isA<ApiException>()
            .having((e) => e.message, 'message', pesanTerputus)
            .having((e) => e.terputus, 'terputus', isTrue),
      ),
    );
    expect(api.terputus.value, isTrue);
    var tersambung = false;
    api.tungguTersambung().then((_) => tersambung = true);

    await tester.pump(const Duration(seconds: 3));
    expect(diminta, ['/x', '/']); // masih putus: dicek lagi 3 detik kemudian
    putus = false;
    await tester.pump(const Duration(seconds: 3));
    expect(diminta, ['/x', '/', '/']);
    expect(api.terputus.value, isFalse);
    expect(tersambung, isTrue);
    await tester.pump(const Duration(seconds: 30));
    expect(diminta, hasLength(3)); // sudah tersambung: berhenti mengecek
  });

  testWidgets('alamat tersimpan dipilih, disimpan, dan dihapus', (
    tester,
  ) async {
    Map<String, Object> alamat(int id, String nama, double lat) => {
      'id': id,
      'nama': nama,
      'alamat': 'Jl. $nama',
      'lat': lat,
      'lng': 106.8,
    };
    final tersimpan = [alamat(1, 'Rumah', -6.2)];
    final ongkirDiminta = <String>[];
    final dikirim = <String>[];
    final api = apiPalsu((r) async {
      switch ((r.method, r.url.path)) {
        case (_, '/listing'):
          return balas([
            {
              'id': 1,
              'nama_menu': 'Nasi Ayam',
              'nama_merchant': 'Warung',
              'harga_normal': 20000,
              'harga_khusus': 10000,
              'stok': 3,
              'batas_waktu_pengambilan': '2099-01-01T20:00:00',
            },
          ]);
        case (_, '/ongkir'):
          ongkirDiminta.add(r.url.queryParameters['lat']!);
          return balas({'jarak_meter': 3000, 'ongkir': 8000});
        case ('GET', '/customer/alamat'):
          return balas(tersimpan.reversed.toList());
        case ('POST', '/customer/alamat'):
          dikirim.add(r.body);
          if (tersimpan.length >= 5) {
            return balas({
              'detail': 'Alamat tersimpan sudah 5. Hapus salah satu dulu.',
            }, 400);
          }
          final isi = jsonDecode(r.body) as Map<String, dynamic>;
          final baru = {...alamat(tersimpan.length + 1, '', 0), ...isi};
          tersimpan.add(baru.cast<String, Object>());
          return balas(baru);
        case ('DELETE', final path):
          dikirim.add('hapus ${r.url.pathSegments.last}');
          tersimpan.removeWhere((a) => path.endsWith('/${a['id']}'));
          return balas({'message': 'Alamat dihapus.'});
      }
      return balas({'detail': 'Tidak ada.'}, 404);
    });
    await pasang(tester, api, const PesanScreen(listingId: 1));
    await tester.tap(find.text('Diantar'));
    await tester.pumpAndSettle();

    Future<void> tekan(Finder f) async {
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    // Alamat tersimpan dipilih: ongkir dihitung dari titiknya, tanpa tombol simpan.
    expect(find.text('Jl. Rumah'), findsOneWidget);
    await tekan(find.text('Rumah'));
    expect(ongkirDiminta, ['-6.2']);
    expect(find.text('Ongkir: Rp8.000'), findsOneWidget);
    expect(find.text('Simpan alamat ini'), findsNothing);

    // Titik dari peta disimpan dengan nama; alamatnya = isi kolom alamat.
    await tekan(find.text('Ganti titik di peta'));
    await tekan(find.text('Asrama UI'));
    expect(ongkirDiminta, ['-6.2', '-6.3488']);
    await tester.enterText(
      find.widgetWithText(TextField, 'Alamat antar'),
      'Asrama UI Gedung C',
    );
    await tekan(find.text('Simpan alamat ini'));
    await tester.enterText(
      find.widgetWithText(TextField, 'Nama alamat'),
      ' Kos ',
    );
    await tekan(find.text('Simpan'));
    expect(jsonDecode(dikirim.single), {
      'nama': 'Kos',
      'alamat': 'Asrama UI Gedung C',
      'lat': -6.3488,
      'lng': 106.8296,
    });
    expect(find.text('Kos'), findsOneWidget);
    expect(find.text('Simpan alamat ini'), findsNothing); // sudah tersimpan
    expect(ongkirDiminta, hasLength(2)); // menyimpan tidak menghitung ulang
    await tungguSnackBar(tester);

    // Sudah 5: ditolak dengan pesan server, daftar tidak berubah.
    tersimpan.addAll([for (var i = 3; i <= 5; i++) alamat(i, 'Lain $i', -6.1)]);
    await tekan(find.text('Ganti titik di peta'));
    await tekan(find.text('Stasiun UI'));
    await tekan(find.text('Simpan alamat ini'));
    await tester.enterText(
      find.widgetWithText(TextField, 'Nama alamat'),
      'Kantor',
    );
    await tekan(find.text('Simpan'));
    expect(
      find.text('Alamat tersimpan sudah 5. Hapus salah satu dulu.'),
      findsOneWidget,
    );
    expect(tersimpan, hasLength(5));
    await tungguSnackBar(tester);

    // Hapus: hilang dari daftar, titik antar yang sedang dipilih tetap.
    await tekan(find.byTooltip('Hapus Rumah'));
    expect(dikirim.last, 'hapus 1');
    expect(find.text('Rumah'), findsNothing);
    expect(find.text('Ongkir: Rp8.000'), findsOneWidget);
  });

  testWidgets('layar menunggu server lalu memuat ulang sendiri', (
    tester,
  ) async {
    var putus = true;
    var listingDiminta = 0;
    var ongkirDiminta = 0;
    final api = apiPalsu((r) async {
      if (putus) throw http.ClientException('koneksi putus');
      switch (r.url.path) {
        case '/listing':
          listingDiminta++;
          return balas([
            {
              'id': 1,
              'nama_menu': 'Nasi Ayam',
              'nama_merchant': 'Warung',
              'harga_normal': 20000,
              'harga_khusus': 10000,
              'stok': 3,
              'batas_waktu_pengambilan': '2099-01-01T20:00:00',
            },
          ]);
        case '/ongkir':
          ongkirDiminta++;
          return balas({'jarak_meter': 3000, 'ongkir': 8000});
      }
      return balas({'detail': 'Tidak ada.'}, 404);
    });

    // Gagal memuat: pesan tanpa tombol, lalu termuat sendiri begitu tersambung.
    await pasang(tester, api, const PesanScreen(listingId: 1));
    expect(find.text(pesanTerputus), findsOneWidget);
    expect(find.text('Coba Lagi'), findsNothing);
    putus = false;
    await tunggu(tester, 3);
    expect(find.text('Nasi Ayam'), findsOneWidget);
    expect(find.text(pesanTerputus), findsNothing);
    expect(listingDiminta, 1);

    // Ongkir saat terputus: menunggu, lalu dihitung sendiri; layar ikut dimuat
    // ulang supaya hasil aksi yang gagal dikirim terlihat.
    await tester.tap(find.text('Diantar'));
    await tester.pumpAndSettle();
    putus = true;
    await tester.tap(find.text('Pilih lokasi antar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Asrama UI'));
    await tester.pumpAndSettle();
    // Pesannya cukup sekali, di bagian ongkir (di bawah tombol titik).
    expect(find.text(pesanTerputus), findsOneWidget);
    expect(
      tester.getTopLeft(find.text(pesanTerputus)).dy,
      greaterThan(tester.getTopLeft(find.text('Ganti titik di peta')).dy),
    );
    expect(aktif(tester, 'Konfirmasi Pesanan'), isFalse);
    putus = false;
    await tunggu(tester, 3);
    expect(find.text('Ongkir: Rp8.000'), findsOneWidget);
    expect(find.text(pesanTerputus), findsNothing);
    expect(ongkirDiminta, 1);
    expect(listingDiminta, 2);
  });

  testWidgets('pesan terputus di login hilang begitu tersambung lagi', (
    tester,
  ) async {
    var putus = true;
    final api = apiPalsu((r) async {
      if (putus) throw http.ClientException('koneksi putus');
      return balas({'detail': 'Tidak ada.'}, 404);
    });
    await pasang(tester, api, const LoginScreen());
    await tester.enterText(find.byKey(const Key('email')), 'a@demo.com');
    await tester.enterText(find.byKey(const Key('password')), 'password123');
    await tester.tap(find.byKey(const Key('submit')));
    await tester.pumpAndSettle();
    expect(find.text(pesanTerputus), findsOneWidget);
    putus = false;
    await tunggu(tester, 3);
    expect(find.text(pesanTerputus), findsNothing); // boleh menekan Masuk lagi
  });

  testWidgets('lokasi toko dimuat dari server dan dipindah bersama alamat', (
    tester,
  ) async {
    var alamat = 'Jl. Lama 1';
    String? mulai; // null: toko sekarang boleh pindah
    final dikirim = <Object?>[];
    final api = apiPalsu((r) async {
      if (r.url.path != '/merchant/lokasi') {
        return balas({'detail': 'Tidak ada.'}, 404);
      }
      if (r.method == 'GET') {
        return balas({
          'alamat': alamat,
          'lat': -6.2,
          'lng': 106.8,
          'bisa_pindah_mulai': mulai,
        });
      }
      dikirim.add(jsonDecode(r.body));
      if (dikirim.length == 1) {
        return balas({
          'detail': 'Lokasi baru harus minimal 1 km dari lokasi toko sekarang.',
        }, 400);
      }
      alamat = 'Jl. Baru 2';
      mulai = '2027-06-03';
      return balas({'message': 'Lokasi toko dipindahkan.'});
    });
    await pasang(tester, api, const MerchantLocationScreen());

    expect(find.text('Jl. Lama 1'), findsOneWidget);
    expect(find.text('-6.20000, 106.80000'), findsOneWidget);
    expect(find.textContaining('bisa dipindah lagi mulai'), findsNothing);
    expect(aktif(tester, 'Simpan lokasi baru'), isFalse);

    await tester.tap(find.text('Pilih titik baru'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Stasiun UI'));
    await tester.pumpAndSettle();
    expect(aktif(tester, 'Simpan lokasi baru'), isFalse); // alamat kosong

    await tester.enterText(find.byType(TextField), ' Jl. Baru 2 ');
    await tester.pump();
    await tester.tap(find.text('Simpan lokasi baru'));
    await tester.pumpAndSettle();
    expect(
      find.text('Lokasi baru harus minimal 1 km dari lokasi toko sekarang.'),
      findsOneWidget,
    );
    expect(find.text('Jl. Lama 1'), findsOneWidget);
    await tungguSnackBar(tester);

    await tester.tap(find.text('Simpan lokasi baru'));
    await tester.pumpAndSettle();
    expect(find.text('Jl. Baru 2'), findsOneWidget);
    expect(find.text('Pilih titik baru'), findsOneWidget); // isian dikosongkan
    expect(aktif(tester, 'Simpan lokasi baru'), isFalse);

    // Sesudah pindah: tanggal tampil, tombol tetap mati walau isian lengkap.
    expect(
      find.text('Lokasi toko baru bisa dipindah lagi mulai 2027-06-03.'),
      findsOneWidget,
    );
    await tungguSnackBar(tester);
    await tester.tap(find.text('Pilih titik baru'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fasilkom UI'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Jl. Lagi 3');
    await tester.pump();
    expect(aktif(tester, 'Simpan lokasi baru'), isFalse);
    expect(
      dikirim,
      everyElement({'lat': -6.3611, 'lng': 106.8317, 'alamat': 'Jl. Baru 2'}),
    );
    expect(dikirim, hasLength(2));
  });

  testWidgets('navigasi layar penuh selama tugas; kode tampil di merchant', (
    tester,
  ) async {
    Map<String, dynamic>? tugas(int id, String status) => {
      'id': id,
      'nama_menu': 'Nasi Ayam',
      'nama_merchant': 'Warung',
      'jumlah': 1,
      'harga_khusus': 10000,
      'status': status,
      'metode': 'antar',
      'pickup_code': 'ABC123',
    };
    var tugasSekarang = tugas(7, 'ditugaskan');
    var ruteDiminta = 0;
    final navigasiDiminta = <String>[]; // lat posisi driver tiap permintaan
    final batal = <String>[];
    final tiba = <String>[]; // lat yang dilaporkan ke /driver/tiba
    var tibaGagal = false;
    var putus = false;
    final api = apiPalsu((r) async {
      if (putus) throw http.ClientException('koneksi putus');
      switch (r.url.path) {
        case '/driver/status':
          return balas({'online': true});
        case '/driver/tiba':
          tiba.add('${jsonDecode(r.body)['lat']}');
          return tibaGagal
              ? balas({'detail': 'Anda belum sampai di merchant.'}, 400)
              : balas({'message': 'Merchant sudah dikabari.'});
        case '/driver/tugas':
          return balas(tugasSekarang);
        case '/driver/tugas/8/batal':
          batal.add(r.method);
          tugasSekarang = null;
          return balas({'message': 'Tugas dibatalkan.'});
        case '/driver/rute':
          ruteDiminta++;
          return balas({
            'legs': <Object>[],
            'titik': {
              'merchant': {'lat': 40.7, 'lng': -120.95},
              'customer': {'lat': 38.5, 'lng': -120.2},
            },
          });
        case '/driver/navigasi':
          navigasiDiminta.add(r.url.queryParameters['lat']!);
          return balas({
            'langkah': [
              // Garis (38.5, -120.2) ke (40.7, -120.95).
              {
                'instruksi': 'Ke arah utara',
                'jarak_meter': 250000,
                'polyline': '_p~iF~ps|U_ulLnnqC',
              },
              {
                'instruksi': 'Belok kanan ke Jl. Mawar',
                'jarak_meter': 0,
                'polyline': '',
              },
            ],
          });
      }
      return balas({'detail': 'Tidak ada.'}, 404);
    });
    final gps = StreamController<Titik>.broadcast();
    addTearDown(gps.close);
    var gpsGagal = true;
    var gpsDidengar = 0;
    final latar = <bool>[];
    await pasang(
      tester,
      api,
      DriverHomeScreen(
        bacaPosisi: () async => const Titik('Lokasi saya', 38.5, -120.2),
        kirimPosisiLatar: (aktif) async => latar.add(aktif),
        ikutiPosisi: () {
          gpsDidengar++;
          return gpsGagal
              ? Stream<Titik>.error(
                  const LokasiException('GPS mati. Nyalakan lokasi di HP.'),
                )
              : gps.stream;
        },
      ),
    );

    Future<void> posisi(double lat, double lng) async {
      gps.add(Titik('Lokasi saya', lat, lng));
      await tester.pumpAndSettle();
    }

    Future<void> putaranPolling() => tunggu(tester, 5);
    const kode = 'Tunjukkan kode ke merchant: ABC123';
    const tanpaKode = 'Kode muncul saat Anda sampai di merchant.';
    const ujiCoba = 'Uji coba: anggap saya di merchant';

    // Langsung layar penuh tanpa beranda; GPS gagal tampil lalu dicoba lagi.
    // Status Online dibaca dari server: posisi dikirim di latar belakang.
    expect(latar, [true]);
    expect(find.text('Peta navigasi ke Merchant'), findsOneWidget);
    expect(find.text('Beranda Driver'), findsNothing);
    final tombolBatal = find.descendant(
      of: find.byType(BottomAppBar),
      matching: find.text('Batalkan tugas'),
    );
    expect(tombolBatal, findsOneWidget);
    expect(
      find.text('GPS mati. Nyalakan lokasi di HP. Dicoba lagi...'),
      findsOneWidget,
    );
    expect(find.text(tanpaKode), findsOneWidget);
    expect(find.textContaining('ABC123'), findsNothing);
    expect(navigasiDiminta, isEmpty);
    gpsGagal = false;
    await tunggu(tester, 10);
    expect(gpsDidengar, 2);

    // Posisi pertama: rute diminta sekali, belokan berikutnya tampil.
    await posisi(38.5, -120.2);
    expect(navigasiDiminta, ['38.5']);
    expect(find.textContaining('GPS mati'), findsNothing);
    expect(find.textContaining(': Belok kanan ke Jl. Mawar'), findsOneWidget);

    // Polling, juga yang gagal, tidak membuat navigasi ulang (rute Google berbayar).
    final elemenPeta = tester.element(find.text('Peta navigasi ke Merchant'));
    putus = true;
    await putaranPolling();
    expect(find.text(pesanTerputus), findsOneWidget);
    putus = false;
    await putaranPolling();
    expect(find.text(pesanTerputus), findsNothing);
    expect(
      tester.element(find.text('Peta navigasi ke Merchant')),
      same(elemenPeta),
    );
    expect(navigasiDiminta, hasLength(1));
    expect(ruteDiminta, 1);

    // Keluar jalur 3 posisi berturut-turut: rute dihitung ulang, paling sering
    // sekali per 20 detik.
    await tunggu(tester, 10); // lebih dari 20 detik sejak permintaan pertama
    await posisi(38.5, -119.0);
    await posisi(38.5, -119.0);
    expect(navigasiDiminta, hasLength(1));
    await posisi(38.5, -119.0);
    expect(navigasiDiminta, hasLength(2));
    for (var i = 0; i < 3; i++) {
      await posisi(38.5, -119.0);
    }
    expect(navigasiDiminta, hasLength(2)); // masih dalam jeda
    await tunggu(tester, 20);
    expect(navigasiDiminta, hasLength(3));

    // Uji coba (debug saja): kode bisa dilihat tanpa ke merchant, dan merchant
    // dikabari dengan titik toko.
    await tester.ensureVisible(find.text(ujiCoba));
    await tester.tap(find.text(ujiCoba));
    await tester.pumpAndSettle();
    expect(find.text(kode), findsOneWidget);
    expect(tiba, ['40.7']);
    await tester.ensureVisible(find.text(ujiCoba));
    await tester.tap(find.text(ujiCoba));
    await tester.pumpAndSettle();
    expect(find.text(tanpaKode), findsOneWidget);

    // Kode tampil dalam 20 m dari merchant, lalu tetap walau menjauh lagi.
    // Merchant dikabari dengan posisi pertama dalam 20 m; gagal dicoba lagi pada
    // posisi berikutnya, berhasil tidak dikirim lagi.
    tibaGagal = true;
    await posisi(40.70025, -120.95); // sekitar 28 m
    expect(find.text(tanpaKode), findsOneWidget);
    expect(tiba, ['40.7']);
    await posisi(40.7001, -120.95); // sekitar 11 m
    expect(find.text(kode), findsOneWidget);
    expect(find.text(ujiCoba), findsNothing);
    expect(tiba, ['40.7', '40.7001']);
    await posisi(40.70005, -120.95); // masih gagal: tetap posisi pertama
    expect(tiba, ['40.7', '40.7001', '40.7001']);
    tibaGagal = false;
    await posisi(40.71, -120.95);
    expect(find.text(kode), findsOneWidget);
    expect(tiba, ['40.7', '40.7001', '40.7001', '40.7001']);
    await posisi(40.7001, -120.95);
    expect(tiba, hasLength(4));

    // Tugas baru dengan status sama: navigasi baru, kode tersembunyi lagi.
    tugasSekarang = tugas(8, 'ditugaskan');
    await putaranPolling();
    expect(ruteDiminta, 2);
    expect(find.text(tanpaKode), findsOneWidget);
    await posisi(38.6, -120.2);
    expect(navigasiDiminta, hasLength(4));

    // Merchant memverifikasi kode: tujuan berganti ke customer.
    tugasSekarang = tugas(8, 'diantar');
    await putaranPolling();
    expect(ruteDiminta, 3);
    expect(find.text('Peta navigasi ke Customer'), findsOneWidget);
    expect(find.textContaining('ABC123'), findsNothing);
    expect(find.text('Tandai terkirim'), findsOneWidget);
    await posisi(38.6, -120.2);
    expect(navigasiDiminta, hasLength(5));
    await posisi(38.5, -120.2); // di titik antar: bukan kedatangan di merchant
    expect(tiba, hasLength(4));

    // Dibatalkan lewat bar bawah, tanpa menggulir: dua kali konfirmasi, lalu
    // kembali ke beranda dan GPS navigasi berhenti.
    expect(tombolBatal, findsOneWidget);
    await tester.tap(tombolBatal);
    await tester.pumpAndSettle();
    expect(find.text('Batalkan tugas?'), findsOneWidget);
    await tester.tap(find.text('Batalkan'));
    await tester.pumpAndSettle();
    expect(find.text('Yakin batalkan tugas?'), findsOneWidget);
    await tester.tap(find.text('Batalkan'));
    await tester.pumpAndSettle();
    expect(batal, ['POST']);
    expect(find.text('Beranda Driver'), findsOneWidget);
    expect(find.textContaining('Peta navigasi'), findsNothing);
    expect(gps.hasListener, isFalse);
    expect(ruteDiminta, 3);
    expect(latar, [true]); // tugas selesai tidak mengubah status Online
  });

  testWidgets('peta tawaran tetap sama saat satu polling gagal', (
    tester,
  ) async {
    var putus = false;
    final api = apiPalsu((r) async {
      if (putus) throw http.ClientException('koneksi putus');
      return switch (r.url.path) {
        '/driver/status' => balas({'online': false}),
        '/driver/online' => balas({'terkunci_detik': null}),
        _ => balas(null), // tanpa tugas dan tanpa tawaran dari server
      };
    });
    await pasang(
      tester,
      api,
      DriverHomeScreen(
        bacaPosisi: () async => const Titik('Lokasi saya', -6.36, 106.83),
        kirimPosisiLatar: (_) async {},
      ),
    );
    await tester.tap(find.byType(SwitchListTile)); // Online: polling berjalan
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lihat contoh tawaran (uji coba)'));
    await tester.pumpAndSettle();
    final elemenPeta = tester.element(find.byType(PetaRute));

    putus = true;
    await tunggu(tester, 5);
    expect(find.text(pesanTerputus), findsOneWidget);
    expect(tester.element(find.byType(PetaRute)), same(elemenPeta));
    putus = false;
    await tunggu(tester, 5);
    expect(find.text(pesanTerputus), findsNothing);
    expect(tester.element(find.byType(PetaRute)), same(elemenPeta));
  });

  testWidgets('Online/Offline langsung dikirim; tekan keenam mengunci 5 menit', (
    tester,
  ) async {
    final kiriman = <String>[];
    final latar = <bool>[];
    var gpsMati = true;
    await pasang(
      tester,
      apiDriver(kiriman),
      DriverHomeScreen(
        bacaPosisi: () async => gpsMati
            ? throw const LokasiException('GPS mati. Nyalakan lokasi di HP.')
            : const Titik('Lokasi saya', -6.36, 106.83),
        kirimPosisiLatar: (aktif) async => latar.add(aktif),
      ),
    );
    Future<void> geser() async {
      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();
    }

    bool bisaDitekan() =>
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).onChanged !=
        null;

    await geser(); // GPS mati: tetap Offline dan tidak ada yang dikirim
    expect(find.text('Offline'), findsOneWidget);
    expect(kiriman, isEmpty);

    gpsMati = false;
    await geser(); // langsung dikirim, tanpa jeda
    expect(find.text('Online'), findsOneWidget);
    expect(kiriman, ['online']);
    for (var i = 0; i < 5; i++) {
      await geser();
    }
    expect(kiriman, [
      'online',
      'offline',
      'online',
      'offline',
      'online',
      'offline',
    ]);
    expect(find.text('Offline'), findsOneWidget); // tekan keenam tetap berlaku
    expect(latar, [true, false, true, false, true, false]);
    expect(find.textContaining('bisa diubah lagi pukul'), findsOneWidget);
    expect(bisaDitekan(), isFalse);
    await geser(); // terkunci: tidak ada yang dikirim
    expect(kiriman, hasLength(6));

    // Tiap tap + pumpAndSettle ikut memajukan waktu sekitar 1 detik (animasi),
    // jadi batas 300 detik diperiksa dengan jarak aman.
    await tunggu(tester, 290);
    expect(bisaDitekan(), isFalse);
    await tunggu(tester, 15);
    expect(bisaDitekan(), isTrue);
    expect(find.textContaining('Status bisa diubah lagi'), findsNothing);
    await geser();
    expect(kiriman, hasLength(7));
    expect(kiriman.last, 'online');
  });

  test('jam buka kunci dibulatkan ke menit berikutnya', () {
    expect(jamBuka(DateTime(2026, 12, 5, 9, 5)), '09:05');
    expect(jamBuka(DateTime(2026, 12, 5, 14, 35, 1)), '14:36');
    expect(jamBuka(DateTime(2026, 12, 5, 23, 59, 30)), '00:00');
  });

  test('alamat dari geocoder; kosong berarti tidak terbaca', () {
    expect(
      alamatDari(const [
        Placemark(street: '  Jl. Margonda Raya No. 21, Depok  '),
        Placemark(street: 'Jl. Lain'),
      ]),
      'Jl. Margonda Raya No. 21, Depok',
    );
    expect(alamatDari(const []), isNull);
    expect(alamatDari(const [Placemark()]), isNull);
    expect(alamatDari(const [Placemark(street: '   ')]), isNull);
  });

  testWidgets('posisi dikirim di latar belakang; Offline gagal tetap Online', (
    tester,
  ) async {
    final kiriman = <String>[];
    final latar = <bool>[];
    var offlineGagal = true;
    final api = apiPalsu((r) async {
      switch (r.url.path) {
        case '/driver/status':
          return balas({'online': false});
        case '/driver/online':
          kiriman.add('online');
          return balas({'terkunci_detik': null});
        case '/driver/offline':
          if (offlineGagal) return balas({'detail': 'Server sibuk.'}, 500);
          kiriman.add('offline');
          return balas({'terkunci_detik': null});
        case '/driver/posisi':
          kiriman.add('posisi');
          return balas({'message': 'ok'});
      }
      return balas(null);
    });
    await pasang(
      tester,
      api,
      DriverHomeScreen(
        bacaPosisi: () async => const Titik('Lokasi saya', -6.36, 106.83),
        kirimPosisiLatar: (aktif) async => latar.add(aktif),
      ),
    );
    expect(find.text('Offline'), findsOneWidget);
    expect(latar, isEmpty);

    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    expect(find.text('Online'), findsOneWidget);
    expect(latar, [true]);
    await tunggu(tester, 65); // layar sendiri tidak mengirim posisi
    expect(kiriman, ['online']);

    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    expect(find.text('Server sibuk.'), findsOneWidget);
    expect(find.text('Online'), findsOneWidget);
    expect(latar, [true]);
    await tungguSnackBar(tester);

    offlineGagal = false;
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    expect(find.text('Offline'), findsOneWidget);
    expect(kiriman, ['online', 'offline']);
    expect(latar, [true, false]);
  });

  testWidgets('status Online dari server dipakai saat layar dibuka', (
    tester,
  ) async {
    final kiriman = <String>[];
    final latar = <bool>[];
    await pasang(
      tester,
      apiDriver(kiriman, online: true),
      DriverHomeScreen(
        bacaPosisi: () async => const Titik('Lokasi saya', -6.36, 106.83),
        kirimPosisiLatar: (aktif) async => latar.add(aktif),
      ),
    );
    // Tanpa menekan Online lagi (tidak dihitung sebagai tekan tombol).
    expect(find.text('Online'), findsOneWidget);
    expect(kiriman, isEmpty);
    expect(latar, [true]);

    // Layar ditutup (keluar akun, aplikasi diusap): status dan layanan tetap.
    await tester.pumpWidget(const SizedBox());
    expect(latar, [true]);
    expect(kiriman, isEmpty);
  });
}
