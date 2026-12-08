import 'package:flutter_test/flutter_test.dart';
import 'package:foodrescue/auth/auth_state.dart';
import 'package:foodrescue/auth/session.dart';
import 'package:foodrescue/core/notifikasi.dart';
import 'package:foodrescue/core/polyline.dart';
import 'package:foodrescue/driver/driver.dart';
import 'package:foodrescue/pendaftaran/periode.dart';
import 'package:foodrescue/router.dart';

void main() {
  test('polyline terenkode terbaca', () {
    final titik = bacaPolyline('_p~iF~ps|U_ulLnnqC');
    expect(titik, hasLength(2));
    expect(titik.first[0], closeTo(38.5, 0.00001));
    expect(titik.first[1], closeTo(-120.2, 0.00001));
  });

  test('periode pendaftaran dari server terbaca', () {
    final periode = Periode.fromJson({
      'buka': false,
      'kuartal': '2026-Q4',
      'tutup': '2026-10-14',
      'buka_berikutnya': '2027-01-01',
    });
    expect(periode.buka, isFalse);
    expect(periode.bukaBerikutnya, DateTime(2027, 1, 1));
  });

  test('merchant yang belum diterima hanya melihat status', () {
    String? tujuan(String lokasi) => redirectFor(
      AuthStatus.loggedIn,
      UserRole.merchant,
      lokasi,
      statusAkun: 'ditolak',
    );
    expect(tujuan('/merchant'), '/merchant/pendaftaran');
    expect(tujuan('/merchant/menu'), '/merchant/pendaftaran');
    expect(tujuan('/merchant/pendaftaran'), isNull);
  });

  test('notifikasi driver batal membuka halaman pilihan', () {
    final isi = isiNotifikasi({'jenis': 'driver_batal', 'order_id': '7'});
    expect(tujuanNotifikasi(isi), '/customer/pesanan/7/driver-batal');
    expect(tujuanNotifikasi('tanpa_jawaban:7'), '/customer/pesanan');
    expect(tujuanNotifikasi('tawaran_baru:7'), '/driver');
  });

  test('notifikasi merchant dan driver membuka halamannya', () {
    for (final jenis in ['pesanan_masuk', 'driver_tiba', 'pesanan_selesai']) {
      expect(tujuanNotifikasi('$jenis:7'), '/merchant/pesanan', reason: jenis);
    }
    for (final jenis in ['kode_terverifikasi', 'antar_selesai']) {
      expect(tujuanNotifikasi('$jenis:7'), '/driver', reason: jenis);
    }
  });

  test('tawaran terbaca sesuai bentuk dari server', () {
    final tawaran = tawaranContoh();
    expect(tawaran.ruas.first, 'Ke merchant: 1,2 km, 5 menit');
    expect(tawaran.pendapatan, 7200);
  });
}
