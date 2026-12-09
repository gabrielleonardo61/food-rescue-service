import 'package:flutter_test/flutter_test.dart';
import 'package:foodrescue/customer/beranda.dart';
import 'package:foodrescue/screens/customer/customer_home_screen.dart';
import 'package:foodrescue/screens/customer/pesanan_screen.dart';
import 'package:foodrescue/widgets/kartu_makanan.dart';
import 'package:foodrescue/widgets/keadaan_kosong.dart';
import 'package:foodrescue/widgets/lencana.dart';
import 'package:material_ui/material_ui.dart';

import 'antar_test.dart' show apiPalsu, balas, pasang;

final _sekarang = DateTime(2026, 12, 9, 18);

ListingBeranda _listing({
  int normal = 20000,
  int khusus = 12000,
  int diskon = 40,
  String? foto,
  int? jarak = 1200,
}) => ListingBeranda(
  listingId: 1,
  namaMenu: 'Nasi Ayam Bakar dengan nama yang sangat panjang sekali',
  kategori: 'Makanan',
  merchantId: 1,
  namaMerchant: 'Warung Bu Sari',
  hargaNormal: normal,
  hargaKhusus: khusus,
  diskonPersen: diskon,
  stok: 3,
  batasPengambilan: DateTime(2026, 12, 9, 21),
  fotoUrl: foto,
  jarakMeter: jarak,
);

Future<void> _tampil(WidgetTester tester, Widget isi) => tester.pumpWidget(
  MaterialApp(
    home: Scaffold(body: ListView(children: [isi])),
  ),
);

void main() {
  test('batas ambil mendesak hanya di bawah 60 menit', () {
    ({bool mendesak, String teks}) pada(Duration sisa) =>
        batasAmbil(_sekarang.add(sisa), _sekarang);

    expect(pada(const Duration(minutes: 60)).mendesak, isFalse);
    expect(pada(const Duration(minutes: 60)).teks, 'Ambil s.d. 19.00');
    expect(pada(const Duration(minutes: 59)).mendesak, isTrue);
    expect(
      pada(const Duration(minutes: 24, seconds: 1)).teks,
      'Berakhir 25 menit lagi',
    );
    expect(pada(const Duration(minutes: 59, seconds: 30)).mendesak, isFalse);
    expect(pada(Duration.zero).mendesak, isFalse);
  });

  test('ikon kategori mengenali ejaan dari database dan form menu', () {
    expect(ikonKategori('makanan berat'), Icons.lunch_dining_rounded);
    expect(ikonKategori('Makanan'), Icons.lunch_dining_rounded);
    expect(ikonKategori('minuman'), Icons.local_cafe_rounded);
    expect(ikonKategori('Snack'), Icons.bakery_dining_rounded);
    expect(ikonKategori(null), Icons.restaurant_rounded);
  });

  test('setiap status pesanan punya ikon dan warna sesuai artinya', () {
    const harapan = {
      'pending': JenisLencana.netral,
      'dikonfirmasi': JenisLencana.brand,
      'menunggu_customer': JenisLencana.peringatan,
      'ditugaskan': JenisLencana.brand,
      'diantar': JenisLencana.jalan,
      'selesai': JenisLencana.sukses,
      'dibatalkan': JenisLencana.galat,
      'kedaluwarsa': JenisLencana.galat,
      'gagal_terkirim': JenisLencana.galat,
    };
    for (final MapEntry(key: status, value: jenis) in harapan.entries) {
      final (warna, ikon) = gayaStatus(status);
      expect(warna, jenis, reason: status);
      expect(ikon, isNot(Icons.info_rounded), reason: status);
    }
  });

  testWidgets('kartu makanan: harga, hemat, jarak, dan satu area ketuk', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var diketuk = 0;
    final semantik = tester.ensureSemantics();

    await _tampil(
      tester,
      KartuMakanan(
        item: _listing(),
        sekarang: _sekarang,
        onTap: () => diketuk++,
      ),
    );

    expect(find.text('Rp12.000'), findsOneWidget);
    expect(find.text('Rp20.000'), findsOneWidget);
    expect(find.text('Hemat 40%'), findsOneWidget);
    expect(find.text('Warung Bu Sari · 1,2 km'), findsOneWidget);
    expect(find.byIcon(Icons.lunch_dining_rounded), findsOneWidget);
    // Pembaca layar: satu tombol berisi nama menu, toko, dan harga.
    expect(
      find.bySemanticsLabel(
        RegExp(r'Nasi Ayam.*Warung Bu Sari.*Rp12\.000', dotAll: true),
      ),
      findsOneWidget,
    );
    semantik.dispose();
    await tester.tap(find.text('Sisa 3 porsi'));
    expect(diketuk, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('kartu tanpa diskon dan foto rusak', (tester) async {
    await _tampil(
      tester,
      KartuMakanan(
        item: _listing(
          khusus: 20000,
          diskon: 0,
          foto: 'bukan alamat foto',
          jarak: null,
        ),
        sekarang: _sekarang,
        onTap: () {},
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Hemat'), findsNothing);
    expect(find.text('Rp20.000'), findsOneWidget); // tidak dicoret dua kali
    expect(find.text('Warung Bu Sari'), findsOneWidget);
    expect(find.byIcon(Icons.lunch_dining_rounded), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('kartu dan lencana muat di layar sempit dengan huruf besar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 1000);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await _tampil(
      tester,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          KartuMakanan(item: _listing(), sekarang: _sekarang, onTap: () {}),
          const LencanaStatus(
            status: 'pending',
            label: 'Menunggu konfirmasi merchant',
          ),
        ],
      ),
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('beranda memuat ulang tiap menit', (tester) async {
    var diminta = 0;
    await pasang(
      tester,
      apiPalsu((r) async {
        diminta++;
        return balas({
          'diskon_terbesar': <Object>[],
          'segera_berakhir': <Object>[],
          'terdekat': <Object>[],
          'untukmu': <Object>[],
        });
      }),
      const CustomerHomeScreen(),
    );
    expect(diminta, 1);

    await tester.pump(const Duration(minutes: 1));
    await tester.pumpAndSettle();

    expect(diminta, 2);
  });

  testWidgets('pesanan kosong menawarkan mencari makanan', (tester) async {
    await pasang(
      tester,
      apiPalsu((r) async => balas(<Object>[])),
      const PesananScreen(),
    );

    expect(find.byType(KeadaanKosong), findsOneWidget);
    expect(find.text('Belum ada pesanan.'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Cari makanan'), findsOneWidget);
    await tester.pumpWidget(const SizedBox()); // hentikan muat ulang berkala
  });
}
