import 'package:flutter/foundation.dart';

import '../core/lokasi.dart';
import '../customer/pesanan.dart';

class ListingToko {
  const ListingToko({
    required this.namaMenu,
    required this.hargaKhusus,
    required this.stok,
    required this.batas,
  });

  final String namaMenu;
  final int hargaKhusus;
  final int stok;
  final DateTime batas;
}

/// Data contoh di memori sampai endpoint listing dan pesanan merchant tersedia.
class TokoContoh extends ChangeNotifier {
  final List<ListingToko> listing = [];
  Titik? lokasi;

  /// Kode contoh: ambil = PCK234, driver = DRV567.
  final List<Pesanan> pesanan = [
    const Pesanan(
      id: 11,
      namaMenu: 'Nasi Ayam',
      namaMerchant: 'Toko Saya',
      jumlah: 1,
      hargaKhusus: 12000,
      status: 'pending',
      metode: 'ambil',
    ),
    const Pesanan(
      id: 12,
      namaMenu: 'Roti Cokelat',
      namaMerchant: 'Toko Saya',
      jumlah: 2,
      hargaKhusus: 4000,
      status: 'dikonfirmasi',
      metode: 'ambil',
      pickupCode: 'PCK234',
    ),
    const Pesanan(
      id: 13,
      namaMenu: 'Nasi Goreng',
      namaMerchant: 'Toko Saya',
      jumlah: 1,
      hargaKhusus: 10000,
      status: 'ditugaskan',
      metode: 'antar',
      ongkir: 8000,
      alamatAntar: 'Asrama UI',
      pickupCode: 'DRV567',
    ),
  ];

  void tambahListing(ListingToko baru) {
    listing.insert(0, baru);
    notifyListeners();
  }

  void aturLokasi(Titik titik) {
    lokasi = titik;
    notifyListeners();
  }

  void konfirmasi(int id) => _ubah(id, 'dikonfirmasi');

  void tolak(int id) => _ubah(id, 'dibatalkan');

  /// Ambil sendiri menjadi selesai, antar menjadi diantar.
  bool verifikasi(String kode) {
    final bersih = kode.trim().toUpperCase();
    for (final p in pesanan) {
      final menunggu = p.diantar ? 'ditugaskan' : 'dikonfirmasi';
      if (p.pickupCode == bersih && p.status == menunggu) {
        _ubah(p.id, p.diantar ? 'diantar' : 'selesai');
        return true;
      }
    }
    return false;
  }

  void _ubah(int id, String status) {
    final i = pesanan.indexWhere((p) => p.id == id);
    if (i < 0) return;
    pesanan[i] = pesanan[i].denganStatus(status);
    notifyListeners();
  }
}
