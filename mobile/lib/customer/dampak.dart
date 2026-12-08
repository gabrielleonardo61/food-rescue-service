import '../core/api_client.dart';

/// Satu hari di tren 30 hari GET /customer/dampak.
class DampakHarian {
  const DampakHarian({
    required this.tanggal,
    required this.porsi,
    required this.gram,
  });

  factory DampakHarian.fromJson(Map<String, dynamic> json) => DampakHarian(
    tanggal: DateTime.parse(json['tanggal'] as String),
    porsi: json['porsi'] as int,
    gram: json['gram'] as int,
  );

  final DateTime tanggal;
  final int porsi;
  final int gram;
}

/// Food Impact Tracker customer: makanan dari pesanan selesai
/// (dampak_service.get_dampak_customer). Tanpa poin.
class Dampak {
  const Dampak({
    required this.totalPorsi,
    required this.totalGram,
    required this.adaTanpaBerat,
    required this.tren,
  });

  factory Dampak.fromJson(Map<String, dynamic> json) => Dampak(
    totalPorsi: json['total_porsi'] as int,
    totalGram: json['total_gram'] as int,
    adaTanpaBerat: json['ada_tanpa_berat'] as bool,
    tren: (json['tren'] as List)
        .map((e) => DampakHarian.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
  );

  final int totalPorsi;
  final int totalGram;

  /// Ada pesanan selesai dari menu tanpa berat: porsinya dihitung, beratnya tidak.
  final bool adaTanpaBerat;

  /// 30 hari terakhir sampai hari ini, terlama dulu; hari kosong bernilai 0.
  final List<DampakHarian> tren;
}

Future<Dampak> ambilDampak(ApiClient api) async => Dampak.fromJson(
  Map<String, dynamic>.from(await api.get('/customer/dampak') as Map),
);
