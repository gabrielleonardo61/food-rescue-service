import 'package:flutter_test/flutter_test.dart';
import 'package:foodrescue/core/polyline.dart';
import 'package:foodrescue/driver/driver.dart';
import 'package:foodrescue/merchant/toko.dart';
import 'package:foodrescue/pendaftaran/periode.dart';

void main() {
  test('polyline terenkode terbaca', () {
    final titik = bacaPolyline('_p~iF~ps|U_ulLnnqC');
    expect(titik, hasLength(2));
    expect(titik.first[0], closeTo(38.5, 0.00001));
    expect(titik.first[1], closeTo(-120.2, 0.00001));
  });

  test('periode pendaftaran', () {
    expect(periodePendaftaran(DateTime(2027, 1, 14)).buka, isTrue);
    expect(periodePendaftaran(DateTime(2027, 1, 15)).buka, isFalse);
    expect(
      periodePendaftaran(DateTime(2026, 12, 3)).bukaBerikutnya,
      DateTime(2027, 1, 1),
    );
  });

  test('kode merchant hanya bisa dipakai sekali', () {
    final toko = TokoContoh();
    expect(toko.verifikasi('pck234'), isTrue);
    expect(toko.verifikasi('PCK234'), isFalse);
  });

  test('terkirim lebih dari 100 m dianggap gagal', () {
    final driver = DriverContoh()..aturOnline(true);
    addTearDown(driver.dispose);
    driver
      ..munculkanTawaran()
      ..terima()
      ..merchantMemverifikasi();
    expect(driver.tandaiTerkirim(150), isFalse);
    expect(driver.pendapatan, 0);
  });
}
