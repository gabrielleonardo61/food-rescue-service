import '../core/api_client.dart';
import '../customer/pesanan.dart' show daftarDari;

/// Satu menu dari GET /merchant/surplus (surplus_service dan recommendation_service).
class SurplusMenu {
  const SurplusMenu({
    required this.namaMenu,
    required this.totalSurplus,
    required this.rataRataSurplus,
    required this.jumlahHari,
    required this.pola,
    this.rekomendasiProduksi,
  });

  factory SurplusMenu.fromJson(Map<String, dynamic> json) => SurplusMenu(
    namaMenu: json['nama_menu'] as String,
    totalSurplus: json['total_surplus'] as int,
    rataRataSurplus: (json['rata_rata_surplus'] as num).toDouble(),
    jumlahHari: json['jumlah_hari_tercatat'] as int,
    rekomendasiProduksi: json['rekomendasi_produksi'] as int?,
    pola: [
      for (final hari in json['pola'] as List)
        (DateTime.parse(hari['tanggal'] as String), hari['surplus'] as int),
    ],
  );

  final String namaMenu;
  final int totalSurplus;
  final double rataRataSurplus;
  final int jumlahHari;

  /// Porsi yang sebaiknya diproduksi; null jika menu tercatat kurang dari 7 hari.
  final int? rekomendasiProduksi;

  /// (tanggal, surplus) per tanggal tercatat, 30 catatan terakhir, terlama dulu.
  final List<(DateTime, int)> pola;
}

/// Urut dari surplus terbesar.
Future<List<SurplusMenu>> ambilSurplus(ApiClient api) async =>
    daftarDari(await api.get('/merchant/surplus'))
        .map(SurplusMenu.fromJson)
        .toList();
