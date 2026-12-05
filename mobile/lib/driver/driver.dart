import '../core/api_client.dart';
import '../core/lokasi.dart';
import '../customer/pesanan.dart';

/// Isi poin_service.get_tawaran.
class Tawaran {
  const Tawaran({
    required this.id,
    required this.sisaDetik,
    required this.batasDetik,
    required this.namaMenu,
    required this.jumlah,
    required this.namaMerchant,
    required this.alamatMerchant,
    required this.alamatAntar,
    required this.pendapatan,
    required this.beratTotalGram,
    required this.ruas,
    required this.polylines,
    required this.merchant,
    required this.customer,
  });

  factory Tawaran.fromJson(Map<String, dynamic> json) {
    final legs = daftarDari(json['legs']);
    final titik = json['titik'] as Map;
    Titik baca(String kunci, String nama) {
      final t = titik[kunci] as Map;
      return Titik(
        nama,
        (t['lat'] as num).toDouble(),
        (t['lng'] as num).toDouble(),
      );
    }

    return Tawaran(
      id: json['id'] as int,
      sisaDetik: json['sisa_detik'] as int,
      batasDetik: json['batas_detik'] as int,
      namaMenu: json['nama_menu'] as String,
      jumlah: json['jumlah'] as int,
      namaMerchant: json['nama_merchant'] as String,
      alamatMerchant: json['alamat_merchant'] as String? ?? '-',
      alamatAntar: json['alamat_antar'] as String,
      pendapatan: json['pendapatan'] as int,
      beratTotalGram: json['berat_total_gram'] as int?,
      ruas: [
        for (var i = 0; i < legs.length; i++)
          '${i == 0 ? 'Ke merchant' : 'Ke customer'}: '
              '${kilometer(legs[i]['jarak_meter'] as int)}, '
              '${menit(legs[i]['durasi_detik'] as int)}',
      ],
      polylines: [for (final l in legs) l['polyline'] as String? ?? ''],
      merchant: baca('merchant', 'Merchant'),
      customer: baca('customer', 'Customer'),
    );
  }

  final int id;
  final int sisaDetik;
  final int batasDetik;
  final String namaMenu;
  final int jumlah;
  final String namaMerchant;
  final String alamatMerchant;
  final String alamatAntar;
  final int pendapatan;
  final int? beratTotalGram;
  final List<String> ruas;
  final List<String> polylines;
  final Titik merchant;
  final Titik customer;
}

String kilometer(int meter) =>
    '${(meter / 1000).toStringAsFixed(1).replaceAll('.', ',')} km';

String menit(int detik) => '${(detik / 60).ceil()} menit';

/// Hanya untuk melihat tampilan kartu tawaran saat pengembangan.
Tawaran tawaranContoh() => Tawaran.fromJson({
  'id': 0,
  'sisa_detik': 30,
  'batas_detik': 30,
  'nama_menu': 'Nasi Ayam',
  'jumlah': 2,
  'nama_merchant': 'Warung Contoh',
  'alamat_merchant': 'Stasiun UI',
  'alamat_antar': 'Asrama UI',
  'pendapatan': 7200,
  'berat_total_gram': 700,
  'legs': [
    {'jarak_meter': 1200, 'durasi_detik': 300, 'polyline': ''},
    {'jarak_meter': 2000, 'durasi_detik': 480, 'polyline': ''},
  ],
  'titik': {
    'merchant': {'lat': -6.3611, 'lng': 106.8317},
    'customer': {'lat': -6.3488, 'lng': 106.8296},
  },
});

Future<Pesanan?> ambilTugas(ApiClient api) async {
  final data = await api.get('/driver/tugas');
  return data == null
      ? null
      : Pesanan.fromJson(Map<String, dynamic>.from(data as Map));
}
