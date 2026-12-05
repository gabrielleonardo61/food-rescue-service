import 'package:flutter_test/flutter_test.dart';
import 'package:foodrescue/customer/pesanan.dart';

Pesanan pesanan(String metode, String status) => Pesanan.fromJson({
  'id': 1,
  'nama_menu': 'Nasi',
  'nama_merchant': 'Warung',
  'jumlah': 2,
  'harga_khusus': 5000,
  'status': status,
  'metode': metode,
  'ongkir': metode == 'antar' ? 8000 : 0,
  'pickup_code': 'ABC234',
});

void main() {
  test('kode pickup hanya untuk pesanan ambil yang dikonfirmasi', () {
    expect(pesanan('ambil', 'dikonfirmasi').kodeYangTampil, 'ABC234');
    expect(pesanan('ambil', 'pending').kodeYangTampil, isNull);
    expect(pesanan('antar', 'dikonfirmasi').kodeYangTampil, isNull);
    expect(pesanan('antar', 'dikonfirmasi').labelStatus, 'Mencari driver');
  });

  test('total memakai ongkir dan status akhir tidak bisa dibatalkan', () {
    expect(pesanan('antar', 'diantar').total, 18000);
    expect(pesanan('antar', 'diantar').bisaDibatalkan, isTrue);
    expect(pesanan('antar', 'gagal_terkirim').bisaDibatalkan, isFalse);
  });
}
