/// Hasil GET /pendaftaran/periode.
class Periode {
  const Periode({
    required this.buka,
    required this.bukaBerikutnya,
    this.kuartal,
    this.tutup,
  });

  factory Periode.fromJson(Map<String, dynamic> json) => Periode(
    buka: json['buka'] as bool,
    bukaBerikutnya: DateTime.parse(json['buka_berikutnya'] as String),
    kuartal: json['kuartal'] as String?,
    tutup: json['tutup'] is String
        ? DateTime.tryParse(json['tutup'] as String)
        : null,
  );

  final bool buka;
  final DateTime bukaBerikutnya;
  final String? kuartal;
  final DateTime? tutup;
}
