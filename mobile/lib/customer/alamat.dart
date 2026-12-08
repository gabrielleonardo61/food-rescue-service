import '../core/api_client.dart';
import '../core/lokasi.dart';
import 'pesanan.dart' show daftarDari;

/// Alamat tersimpan customer (GET /customer/alamat). [titik] berisi teks alamat
/// sebagai nama, lat, dan lng, jadi dipakai sama persis seperti titik dari peta.
class AlamatTersimpan {
  const AlamatTersimpan({
    required this.id,
    required this.nama,
    required this.titik,
  });

  factory AlamatTersimpan.fromJson(Map<String, dynamic> json) =>
      AlamatTersimpan(
        id: json['id'] as int,
        nama: json['nama'] as String,
        titik: Titik(
          json['alamat'] as String,
          (json['lat'] as num).toDouble(),
          (json['lng'] as num).toDouble(),
        ),
      );

  final int id;
  final String nama; // Rumah, Kos, ...
  final Titik titik;
}

/// Terbaru dulu.
Future<List<AlamatTersimpan>> ambilAlamat(ApiClient api) async =>
    daftarDari(await api.get('/customer/alamat'))
        .map(AlamatTersimpan.fromJson)
        .toList();

/// Id alamat yang baru disimpan.
Future<int> simpanAlamat(ApiClient api, String nama, Titik titik) async {
  final data = await api.post('/customer/alamat', {
    'nama': nama,
    'alamat': titik.nama,
    'lat': titik.lat,
    'lng': titik.lng,
  });
  return (data as Map)['id'] as int;
}

Future<void> hapusAlamat(ApiClient api, int id) =>
    api.delete('/customer/alamat/$id');
