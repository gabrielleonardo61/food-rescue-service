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
      merchant: _titik(json, 'merchant', 'Merchant'),
      customer: _titik(json, 'customer', 'Customer'),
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

/// Titik `json['titik'][kunci]` dari server ({lat, lng}).
Titik _titik(Map<String, dynamic> json, String kunci, String nama) {
  final t = (json['titik'] as Map)[kunci] as Map;
  return Titik(
    nama,
    (t['lat'] as num).toDouble(),
    (t['lng'] as num).toDouble(),
  );
}

/// Isi poin_service.get_rute_tugas: titik tujuan tugas yang sedang dibawa. Garis
/// rutenya diminta terpisah (navigasi.dart) dari posisi driver saat itu.
class RuteTugas {
  const RuteTugas({required this.merchant, required this.customer});

  factory RuteTugas.fromJson(Map<String, dynamic> json) => RuteTugas(
    merchant: _titik(json, 'merchant', 'Merchant'),
    customer: _titik(json, 'customer', 'Customer'),
  );

  final Titik merchant;
  final Titik customer;
}

Future<RuteTugas?> ambilRute(ApiClient api) async {
  final data = await api.get('/driver/rute');
  return data == null
      ? null
      : RuteTugas.fromJson(Map<String, dynamic>.from(data as Map));
}

/// Posisi terbaru selama Online. Ditolak (400) jika driver sudah Offline.
Future<void> kirimPosisi(ApiClient api, Titik titik) async {
  await api.put('/driver/posisi', {'lat': titik.lat, 'lng': titik.lng});
}

/// Status Online di server: tetap sampai driver menekan Offline, walau aplikasi
/// ditutup atau driver keluar akun.
Future<bool> ambilStatusOnline(ApiClient api) async {
  final data = await api.get('/driver/status');
  return (data as Map)['online'] as bool;
}

/// Kabari merchant bahwa driver sudah sampai (server mengecek jaraknya).
Future<void> laporTiba(ApiClient api, Titik titik) async {
  await api.post('/driver/tiba', {'lat': titik.lat, 'lng': titik.lng});
}

/// Tombol Online dan Offline. Hasilnya lama tombol terkunci (detik) jika tekan ini
/// yang keenam dalam 10 menit, selain itu null.
Future<int?> kirimOnline(ApiClient api, Titik titik) async {
  final data = await api.post('/driver/online', {
    'lat': titik.lat,
    'lng': titik.lng,
  });
  return (data as Map)['terkunci_detik'] as int?;
}

Future<int?> kirimOffline(ApiClient api) async {
  final data = await api.post('/driver/offline');
  return (data as Map)['terkunci_detik'] as int?;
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

/// Isi statistik_service.get_statistik_driver (GET /driver/statistik). Tanpa poin.
class StatistikDriver {
  const StatistikDriver({
    required this.pendapatanHariIni,
    required this.pendapatanMingguIni,
    required this.pendapatanBulanIni,
    required this.jumlahPengantaran,
    required this.totalKm,
    required this.dampakKg,
    required this.riwayat,
  });

  factory StatistikDriver.fromJson(Map<String, dynamic> json) {
    final pendapatan = Map<String, dynamic>.from(json['pendapatan'] as Map);
    return StatistikDriver(
      pendapatanHariIni: pendapatan['hari_ini'] as int,
      pendapatanMingguIni: pendapatan['minggu_ini'] as int,
      pendapatanBulanIni: pendapatan['bulan_ini'] as int,
      jumlahPengantaran: json['jumlah_pengantaran'] as int,
      totalKm: (json['total_km'] as num).toDouble(),
      dampakKg: (json['dampak_kg'] as num).toDouble(),
      riwayat: daftarDari(json['riwayat']).map(RiwayatAntar.fromJson).toList(),
    );
  }

  final int pendapatanHariIni;
  final int pendapatanMingguIni;
  final int pendapatanBulanIni;
  final int jumlahPengantaran;
  final double totalKm;
  final double dampakKg;
  final List<RiwayatAntar> riwayat;
}

class RiwayatAntar {
  const RiwayatAntar({
    required this.status,
    required this.namaMenu,
    required this.jumlah,
    required this.namaMerchant,
    required this.pendapatan,
    this.waktu,
  });

  factory RiwayatAntar.fromJson(Map<String, dynamic> json) => RiwayatAntar(
    status: json['status'] as String,
    waktu: switch (json['waktu']) {
      final String waktu => DateTime.parse(waktu),
      _ => null,
    },
    namaMenu: json['nama_menu'] as String,
    jumlah: json['jumlah'] as int,
    namaMerchant: json['nama_merchant'] as String,
    pendapatan: json['pendapatan'] as int,
  );

  final String status;
  final DateTime? waktu;
  final String namaMenu;
  final int jumlah;
  final String namaMerchant;
  final int pendapatan; // 0 jika gagal terkirim atau batal

  String get labelStatus => switch (status) {
    'selesai' => 'Selesai',
    'gagal_terkirim' => 'Gagal terkirim',
    'dibatalkan' => 'Dibatalkan',
    _ => status,
  };
}

Future<StatistikDriver> ambilStatistik(ApiClient api) async =>
    StatistikDriver.fromJson(
      Map<String, dynamic>.from(await api.get('/driver/statistik') as Map),
    );
