import 'package:flutter_test/flutter_test.dart';
import 'package:foodrescue/customer/pesanan.dart';

void main() {
  test('kode pickup hanya untuk pesanan ambil yang dikonfirmasi', () {
    final store = PesananContoh();
    final ambil = store.daftar.firstWhere((p) => p.metode == 'ambil');
    expect(ambil.kodeYangTampil, 'ABC234');
    expect(ambil.denganStatus('pending').kodeYangTampil, isNull);

    final antar = store.daftar.firstWhere((p) => p.metode == 'antar');
    expect(antar.denganStatus('dikonfirmasi').kodeYangTampil, isNull);
    expect(antar.denganStatus('dikonfirmasi').labelStatus, 'Mencari driver');
  });

  test('pesanan antar memakai ongkir dan bisa dibatalkan', () {
    final store = PesananContoh();
    store.pesan(
      namaMenu: 'Nasi',
      namaMerchant: 'Warung',
      jumlah: 2,
      hargaKhusus: 5000,
      alamatAntar: 'Asrama UI',
    );
    final baru = store.daftar.first;
    expect(baru.total, 18000);

    store.batalkan(baru.id);
    expect(store.daftar.first.status, 'dibatalkan');
    expect(store.daftar.first.bisaDibatalkan, isFalse);
  });
}
