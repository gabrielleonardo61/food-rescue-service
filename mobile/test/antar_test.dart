import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:foodrescue/auth/auth_repository.dart';
import 'package:foodrescue/auth/auth_state.dart';
import 'package:foodrescue/auth/session_storage.dart';
import 'package:foodrescue/core/api_client.dart';
import 'package:foodrescue/core/lokasi.dart';
import 'package:foodrescue/driver/driver.dart';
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
/// tekan keenam mengunci tombol 300 detik.
ApiClient apiDriver(List<String> kiriman) {
  var tekan = 0;
  return apiPalsu((r) async {
    switch (r.url.path) {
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

    expect(rute.polylines, ['_p~iF~ps|U_ulLnnqC']);
    expect([rute.merchant.lat, rute.merchant.lng], [-6.36, 106.83]);
    expect([rute.customer.lat, rute.customer.lng], [-6.0, 106.82]);
    expect(await ambilRute(apiPalsu((r) async => balas(null))), isNull);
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

  testWidgets('rute dimuat ulang saat tugas atau statusnya berganti', (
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
    };
    var tugasSekarang = tugas(7, 'ditugaskan');
    var ruteDiminta = 0;
    var putus = false;
    final api = apiPalsu((r) async {
      if (putus) throw http.ClientException('koneksi putus');
      switch (r.url.path) {
        case '/driver/tugas':
          return balas(tugasSekarang);
        case '/driver/rute':
          ruteDiminta++;
          return balas({
            'legs': [
              {'jarak_meter': 1, 'durasi_detik': 1, 'polyline': ''},
            ],
            'titik': {
              'merchant': {'lat': -6.36, 'lng': 106.83},
              'customer': {'lat': -6.35, 'lng': 106.82},
            },
          });
      }
      return balas({'detail': 'Tidak ada.'}, 404);
    });
    await pasang(tester, api, const DriverHomeScreen());
    final peta = find.text('Peta rute: Merchant > Customer');
    expect(peta, findsOneWidget);
    expect(ruteDiminta, 1);

    Future<void> putaranPolling() async {
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    }

    await putaranPolling(); // tugas sama: rute tidak diminta lagi
    expect(ruteDiminta, 1);

    // Satu putaran gagal: pesan error muncul lalu hilang di atas kartu tugas,
    // tetapi peta tetap yang sama (tidak dibuat ulang).
    final elemenPeta = tester.element(peta);
    putus = true;
    await putaranPolling();
    expect(find.text(pesanTerputus), findsOneWidget);
    expect(tester.element(peta), same(elemenPeta));
    putus = false;
    await putaranPolling();
    expect(find.text(pesanTerputus), findsNothing);
    expect(tester.element(peta), same(elemenPeta));
    expect(ruteDiminta, 1);

    tugasSekarang = tugas(8, 'ditugaskan'); // tugas baru, status sama
    await putaranPolling();
    expect(ruteDiminta, 2);

    tugasSekarang = tugas(8, 'diantar');
    await putaranPolling();
    expect(ruteDiminta, 3);

    tugasSekarang = null;
    await putaranPolling();
    expect(peta, findsNothing);
    expect(ruteDiminta, 3);
  });

  testWidgets('peta tawaran tetap sama saat satu polling gagal', (
    tester,
  ) async {
    var putus = false;
    final api = apiPalsu((r) async {
      if (putus) throw http.ClientException('koneksi putus');
      return switch (r.url.path) {
        '/driver/online' => balas({'terkunci_detik': null}),
        _ => balas(null), // tanpa tugas dan tanpa tawaran dari server
      };
    });
    await pasang(
      tester,
      api,
      DriverHomeScreen(
        bacaPosisi: () async => const Titik('Lokasi saya', -6.36, 106.83),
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
    var gpsMati = true;
    await pasang(
      tester,
      apiDriver(kiriman),
      DriverHomeScreen(
        bacaPosisi: () async => gpsMati
            ? throw const LokasiException('GPS mati. Nyalakan lokasi di HP.')
            : const Titik('Lokasi saya', -6.36, 106.83),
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

  testWidgets('Offline dikirim setelah kiriman posisi yang sedang berjalan', (
    tester,
  ) async {
    final kiriman = <String>[];
    await pasang(
      tester,
      apiDriver(kiriman),
      DriverHomeScreen(
        // GPS lambat: kiriman posisi berkala masih membaca GPS saat Offline ditekan.
        bacaPosisi: () => Future.delayed(
          const Duration(seconds: 5),
          () => const Titik('Lokasi saya', -6.36, 106.83),
        ),
      ),
    );

    await tester.tap(find.byType(SwitchListTile));
    await tunggu(tester, 6); // membaca GPS 5 detik, lalu langsung dikirim
    expect(kiriman, ['online']);
    await tunggu(tester, 31); // kiriman berkala detik ke-35 sedang membaca GPS
    await tester.tap(find.byType(SwitchListTile)); // Offline
    await tunggu(tester, 1);
    await tester.tap(find.byType(SwitchListTile)); // terkunci selama dikirim
    await tunggu(tester, 4);
    expect(kiriman, ['online', 'posisi', 'offline']);
    expect(find.text('Offline'), findsOneWidget);
    await tunggu(tester, 60);
    expect(kiriman, ['online', 'posisi', 'offline']);
  });
}
