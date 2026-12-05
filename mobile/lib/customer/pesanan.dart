import '../core/api_client.dart';

/// Pesanan dari API. Isi kunci tergantung siapa yang meminta
/// (lihat api/serialisasi.py).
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
    this.alamatMerchant,
    this.namaCustomer,
    this.namaDriver,
    this.latAntar,
    this.lngAntar,
  });

  factory Pesanan.fromJson(Map<String, dynamic> json) => Pesanan(
    id: json['id'] as int,
    namaMenu: json['nama_menu'] as String,
    namaMerchant: json['nama_merchant'] as String? ?? '',
    jumlah: json['jumlah'] as int,
    hargaKhusus: json['harga_khusus'] as int,
    status: json['status'] as String,
    metode: json['metode'] as String,
    ongkir: json['ongkir'] as int? ?? 0,
    pickupCode: json['pickup_code'] as String?,
    alamatAntar: json['alamat_antar'] as String?,
    alamatMerchant: json['alamat_merchant'] as String?,
    namaCustomer: json['nama_customer'] as String?,
    namaDriver: json['nama_driver'] as String?,
    latAntar: (json['lat_antar'] as num?)?.toDouble(),
    lngAntar: (json['lng_antar'] as num?)?.toDouble(),
  );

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
  final String? alamatMerchant;
  final String? namaCustomer;
  final String? namaDriver;
  final double? latAntar;
  final double? lngAntar;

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
}

List<Map<String, dynamic>> daftarDari(Object? data) {
  if (data is! List) {
    throw const ApiException('Data dari server tidak sesuai.');
  }
  return data.map((e) => Map<String, dynamic>.from(e as Map)).toList();
}

Future<List<Pesanan>> ambilPesanan(ApiClient api, String path) async =>
    daftarDari(await api.get(path)).map(Pesanan.fromJson).toList();
