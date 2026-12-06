import 'package:flutter_test/flutter_test.dart';
import 'package:foodrescue/auth/auth_repository.dart';
import 'package:foodrescue/auth/auth_state.dart';
import 'package:foodrescue/auth/session.dart';
import 'package:foodrescue/auth/session_storage.dart';
import 'package:foodrescue/core/lokasi.dart';
import 'package:foodrescue/screens/customer/customer_home_screen.dart';
import 'package:foodrescue/screens/driver/driver_stats_screen.dart';
import 'package:foodrescue/screens/merchant/merchant_surplus_screen.dart';
import 'package:foodrescue/screens/pendaftaran_screen.dart';
import 'package:material_ui/material_ui.dart';

// Server palsu dan pemasang layar yang sama dengan test antar.
import 'antar_test.dart' show apiPalsu, balas, pasang;

/// Layar tinggi supaya seluruh isi daftar ikut dibangun dan bisa dicari.
void layarTinggi(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('statistik driver dibaca dari server', (tester) async {
    layarTinggi(tester);
    final diminta = <String>[];
    final api = apiPalsu((r) async {
      diminta.add(r.url.path);
      return balas({
        'pendapatan': {
          'hari_ini': 7200,
          'minggu_ini': 21600,
          'bulan_ini': 64800,
        },
        'jumlah_pengantaran': 3,
        'total_km': 28.8,
        'dampak_kg': 6, // angka bulat dari server tetap terbaca
        'riwayat': [
          {
            'order_id': 9,
            'status': 'gagal_terkirim',
            'waktu': '2026-12-06T19:05:00',
            'nama_menu': 'Nasi Ayam',
            'jumlah': 2,
            'nama_merchant': 'Warung',
            'alamat_antar': 'Asrama UI',
            'jarak_meter': null,
            'pendapatan': 0,
          },
        ],
      });
    });

    await pasang(tester, api, const DriverStatsScreen());

    expect(diminta, ['/driver/statistik']);
    expect(find.text('Rp7.200'), findsOneWidget);
    expect(find.text('Rp21.600'), findsOneWidget);
    expect(find.text('Rp64.800'), findsOneWidget);
    expect(find.text('28,8 km'), findsOneWidget);
    expect(find.text('6,0 kg'), findsOneWidget);
    expect(find.text('Nasi Ayam x2'), findsOneWidget);
    expect(
      find.text('Warung - Gagal terkirim - 2026-12-06 19.05'),
      findsOneWidget,
    );
    expect(find.text('Rp0'), findsOneWidget);
    expect(find.textContaining('contoh'), findsNothing);
  });

  testWidgets('beranda dari server; Terdekat muncul setelah lokasi diizinkan', (
    tester,
  ) async {
    layarTinggi(tester);
    Map<String, dynamic> listing(int id, String nama, int? jarak) => {
      'listing_id': id,
      'nama_menu': nama,
      'kategori': 'Snack',
      'foto_url': null,
      'merchant_id': 1,
      'nama_merchant': 'Warung',
      'harga_normal': 10000,
      'harga_khusus': 5000,
      'diskon_persen': 50,
      'stok': 3,
      'batas_waktu_pengambilan': '2099-01-01T20:00:00',
      'jarak_meter': jarak,
    };
    final diminta = <Uri>[];
    final api = apiPalsu((r) async {
      diminta.add(r.url);
      final lokasi = r.url.queryParameters.containsKey('lat');
      return balas({
        'diskon_terbesar': [listing(1, 'Roti Diskon', lokasi ? 900 : null)],
        'segera_berakhir': [listing(2, 'Nasi Segera', lokasi ? 1500 : null)],
        'terdekat': [if (lokasi) listing(3, 'Bakso Dekat', 400)],
        'untukmu': [listing(4, 'Kopi Favorit', lokasi ? 2000 : null)],
      });
    });

    await pasang(
      tester,
      api,
      CustomerHomeScreen(
        bacaPosisi: () async => const Titik('Lokasi saya', -6.25, 106.82),
      ),
    );

    expect(diminta.single.path, '/beranda');
    expect(diminta.single.queryParameters, isEmpty);
    for (final nama in ['Roti Diskon', 'Nasi Segera', 'Kopi Favorit']) {
      expect(find.text(nama), findsOneWidget);
    }
    expect(find.text('Terdekat'), findsNothing);

    await tester.tap(find.text('Izinkan lokasi untuk melihat Terdekat'));
    await tester.pumpAndSettle();

    expect(diminta, hasLength(2));
    expect(diminta.last.queryParameters, {'lat': '-6.25', 'lng': '106.82'});
    expect(find.text('Terdekat'), findsOneWidget);
    expect(find.text('Bakso Dekat'), findsOneWidget);
    expect(find.text('Warung - 0.4 km\nStok 3, ambil sebelum 20.00'), findsOne);
    expect(find.text('Izinkan lokasi untuk melihat Terdekat'), findsNothing);
  });

  testWidgets('analisis surplus dibaca dari server', (tester) async {
    layarTinggi(tester);
    final api = apiPalsu(
      (r) async => balas([
        {
          'food_item_id': 1,
          'nama_menu': 'Roti',
          'total_surplus': 17,
          'rata_rata_surplus': 2.4,
          'jumlah_hari_tercatat': 7,
          'rekomendasi_produksi': 8,
        },
        {
          'food_item_id': 2,
          'nama_menu': 'Kopi',
          'total_surplus': 3,
          'rata_rata_surplus': 1,
          'jumlah_hari_tercatat': 3,
          'rekomendasi_produksi': null,
        },
      ]),
    );

    await pasang(tester, api, const MerchantSurplusScreen());

    expect(find.text('20'), findsOneWidget); // total surplus semua menu
    expect(
      find.text('Surplus 17 porsi dalam 7 hari\nRata-rata 2,4 porsi/hari'),
      findsOneWidget,
    );
    expect(find.text('8 porsi'), findsOneWidget);
    expect(
      find.text('Surplus 3 porsi dalam 3 hari\nRata-rata 1,0 porsi/hari'),
      findsOneWidget,
    );
    expect(find.text('Belum cukup data'), findsOneWidget);
    expect(find.textContaining('simulasi'), findsNothing);
  });

  testWidgets('analisis surplus tanpa catatan produksi', (tester) async {
    await pasang(
      tester,
      apiPalsu((r) async => balas(<Object>[])),
      const MerchantSurplusScreen(),
    );

    expect(find.textContaining('Belum ada catatan produksi'), findsOneWidget);
  });

  testWidgets('alasan penolakan dibaca dari server dan sesi usang diperbarui', (
    tester,
  ) async {
    final api = apiPalsu(
      (r) async => switch (r.url.path) {
        '/pendaftaran/periode' => balas({
          'buka': false,
          'kuartal': '2026-Q4',
          'tutup': '2026-10-14',
          'buka_berikutnya': '2027-01-01',
        }),
        '/pendaftaran/status' => balas({
          'status_akun': 'ditolak',
          'kuartal': '2026-Q4',
          'alasan': ['SIM sudah tidak berlaku.', 'Tahun motor terlalu tua.'],
        }),
        _ => balas({'detail': 'Tidak ada.'}, 404),
      },
    );
    // Sesi tersimpan dari sebelum pengajuan dikirim.
    final auth = AuthState(
      repository: ApiAuthRepository(api),
      storage: MemorySessionStorage(),
    );
    await auth.pakaiSesi(
      const Session(
        token: 'tok',
        user: User(
          id: 4,
          nama: 'Calon',
          email: 'calon@t.id',
          role: UserRole.driver,
          statusAkun: 'belum_mendaftar',
        ),
      ),
    );

    await pasang(
      tester,
      api,
      const StatusPendaftaranScreen(role: 'driver'),
      auth: auth,
    );

    expect(auth.user!.statusAkun, 'ditolak');
    expect(find.text('Pendaftaran ditolak.'), findsOneWidget);
    expect(find.text('Pengajuan 2026-Q4 ditolak karena:'), findsOneWidget);
    expect(find.text('- SIM sudah tidak berlaku.'), findsOneWidget);
    expect(find.text('- Tahun motor terlalu tua.'), findsOneWidget);
  });
}
