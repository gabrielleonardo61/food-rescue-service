/// Hasil GET /pendaftaran/periode.
class Periode {
  const Periode({required this.buka, required this.bukaBerikutnya});

  factory Periode.fromJson(Map<String, dynamic> json) => Periode(
    buka: json['buka'] as bool,
    bukaBerikutnya: DateTime.parse(json['buka_berikutnya'] as String),
  );

  final bool buka;
  final DateTime bukaBerikutnya;
}
