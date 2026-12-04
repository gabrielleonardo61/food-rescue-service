import 'package:flutter/foundation.dart';

/// Kunci mengikuti hasil order_service.get_customer_orders di backend.
class Pesanan {
  const Pesanan({
    required this.id,
    required this.namaMenu,
    required this.namaMerchant,
    required this.jumlah,
    required this.hargaKhusus,
    required this.status,
    required this.metode,
    this.ongkir = 0,
    this.pickupCode,
    this.alamatAntar,
  });

  final int id;
  final String namaMenu;
  final String namaMerchant;
  final int jumlah;
  final int hargaKhusus;
  final String status;
  final String metode;
  final int ongkir;
  final String? pickupCode;
  final String? alamatAntar;

  bool get diantar => metode == 'antar';

  int get total => hargaKhusus * jumlah + ongkir;

  /// Kode hanya untuk pesanan ambil yang sudah dikonfirmasi.
  String? get kodeYangTampil =>
      !diantar && status == 'dikonfirmasi' ? pickupCode : null;

  bool get bisaDibatalkan => const {
    'pending',
    'dikonfirmasi',
    'menunggu_customer',
    'ditugaskan',
    'diantar',
  }.contains(status);

  String get labelStatus => switch (status) {
    'pending' => 'Menunggu konfirmasi merchant',
    'dikonfirmasi' => diantar ? 'Mencari driver' : 'Siap diambil',
    'menunggu_customer' => 'Driver membatalkan pesanan',
    'ditugaskan' => 'Driver menuju merchant',
    'diantar' => 'Sedang diantar',
    'selesai' => 'Selesai',
    'dibatalkan' => 'Dibatalkan',
    'kedaluwarsa' => 'Kedaluwarsa',
    'gagal_terkirim' => 'Pesanan gagal terkirim',
    _ => status,
  };

  Pesanan denganStatus(String statusBaru) => Pesanan(
    id: id,
    namaMenu: namaMenu,
    namaMerchant: namaMerchant,
    jumlah: jumlah,
    hargaKhusus: hargaKhusus,
    status: statusBaru,
    metode: metode,
    ongkir: ongkir,
    pickupCode: pickupCode,
    alamatAntar: alamatAntar,
  );
}

/// Data contoh di memori sampai endpoint pesanan dari Peran 3 tersedia.
class PesananContoh extends ChangeNotifier {
  final List<Pesanan> _daftar = [
    const Pesanan(
      id: 3,
      namaMenu: 'Nasi Ayam',
      namaMerchant: 'Warung Contoh',
      jumlah: 1,
      hargaKhusus: 12000,
      status: 'menunggu_customer',
      metode: 'antar',
      ongkir: 8000,
      alamatAntar: 'Asrama UI',
    ),
    const Pesanan(
      id: 2,
      namaMenu: 'Roti Cokelat',
      namaMerchant: 'Warung Contoh',
      jumlah: 2,
      hargaKhusus: 4000,
      status: 'dikonfirmasi',
      metode: 'ambil',
      pickupCode: 'ABC234',
    ),
  ];

  List<Pesanan> get daftar => List.unmodifiable(_daftar);

  /// Nilai contoh. Ongkir asli selalu dari backend, tidak dihitung aplikasi.
  int ongkirContoh() => 8000;

  void pesan({
    required String namaMenu,
    required String namaMerchant,
    required int jumlah,
    required int hargaKhusus,
    String? alamatAntar,
  }) {
    final idBaru = _daftar.fold(0, (a, p) => p.id > a ? p.id : a) + 1;
    _daftar.insert(
      0,
      Pesanan(
        id: idBaru,
        namaMenu: namaMenu,
        namaMerchant: namaMerchant,
        jumlah: jumlah,
        hargaKhusus: hargaKhusus,
        status: 'pending',
        metode: alamatAntar == null ? 'ambil' : 'antar',
        ongkir: alamatAntar == null ? 0 : ongkirContoh(),
        alamatAntar: alamatAntar,
      ),
    );
    notifyListeners();
  }

  void batalkan(int id) => _ubah(id, 'dibatalkan');

  void lanjutkanPencarian(int id) => _ubah(id, 'dikonfirmasi');

  void _ubah(int id, String status) {
    final i = _daftar.indexWhere((p) => p.id == id);
    if (i < 0) return;
    _daftar[i] = _daftar[i].denganStatus(status);
    notifyListeners();
  }
}
