import '../core/api_client.dart';
import '../core/lokasi.dart';
import 'pesanan.dart';

/// Bentuk data mengikuti keluaran beranda_service.get_beranda di backend.
class ListingBeranda {
  const ListingBeranda({
    required this.listingId,
    required this.namaMenu,
    required this.kategori,
    required this.merchantId,
    required this.namaMerchant,
    required this.hargaNormal,
    required this.hargaKhusus,
    required this.diskonPersen,
    required this.stok,
    required this.batasPengambilan,
    this.fotoUrl,
    this.jarakMeter,
  });

  factory ListingBeranda.fromJson(Map<String, dynamic> json) => ListingBeranda(
    listingId: json['listing_id'] as int,
    namaMenu: json['nama_menu'] as String,
    kategori: json['kategori'] as String?,
    fotoUrl: json['foto_url'] as String?,
    merchantId: json['merchant_id'] as int,
    namaMerchant: json['nama_merchant'] as String,
    hargaNormal: json['harga_normal'] as int,
    hargaKhusus: json['harga_khusus'] as int,
    diskonPersen: json['diskon_persen'] as int,
    stok: json['stok'] as int,
    batasPengambilan: DateTime.parse(json['batas_waktu_pengambilan'] as String),
    jarakMeter: json['jarak_meter'] as int?,
  );

  final int listingId;
  final String namaMenu;
  final String? kategori;
  final String? fotoUrl;
  final int merchantId;
  final String namaMerchant;
  final int hargaNormal;
  final int hargaKhusus;
  final int diskonPersen;
  final int stok;
  final DateTime batasPengambilan;
  final int? jarakMeter;
}

class Beranda {
  const Beranda({
    required this.diskonTerbesar,
    required this.segeraBerakhir,
    required this.terdekat,
    required this.untukmu,
  });

  factory Beranda.fromJson(Map<String, dynamic> json) {
    List<ListingBeranda> daftar(String kunci) => (json[kunci] as List)
        .map(
          (item) =>
              ListingBeranda.fromJson(Map<String, dynamic>.from(item as Map)),
        )
        .toList();

    return Beranda(
      diskonTerbesar: daftar('diskon_terbesar'),
      segeraBerakhir: daftar('segera_berakhir'),
      terdekat: daftar('terdekat'),
      untukmu: daftar('untukmu'),
    );
  }

  final List<ListingBeranda> diskonTerbesar;
  final List<ListingBeranda> segeraBerakhir;
  final List<ListingBeranda> terdekat;
  final List<ListingBeranda> untukmu;
}

/// GET /beranda. Dengan [lokasi], daftar Terdekat ikut terisi; server hanya memakai
/// posisi itu untuk menghitung jarak.
Future<Beranda> ambilBeranda(ApiClient api, Titik? lokasi) async {
  final path = Uri(
    path: '/beranda',
    queryParameters: lokasi == null
        ? null
        : {'lat': '${lokasi.lat}', 'lng': '${lokasi.lng}'},
  ).toString();
  return Beranda.fromJson(
    Map<String, dynamic>.from(await api.get(path) as Map),
  );
}

/// Listing dari GET /listing; layar Pesan mencari listing yang dipesan di sini.
ListingBeranda dariListing(Map<String, dynamic> json) {
  final normal = json['harga_normal'] as int;
  final khusus = json['harga_khusus'] as int;
  // Dibulatkan ke bawah, sama dengan beranda_service.
  final diskon = normal > 0 ? (normal - khusus) * 100 ~/ normal : 0;
  return ListingBeranda(
    listingId: json['id'] as int,
    namaMenu: json['nama_menu'] as String,
    kategori: null,
    merchantId: 0,
    namaMerchant: json['nama_merchant'] as String,
    hargaNormal: normal,
    hargaKhusus: khusus,
    diskonPersen: diskon < 0 ? 0 : diskon,
    stok: json['stok'] as int,
    batasPengambilan: DateTime.parse(json['batas_waktu_pengambilan'] as String),
  );
}

Future<List<ListingBeranda>> ambilListing(ApiClient api) async =>
    daftarDari(await api.get('/listing')).map(dariListing).toList();
