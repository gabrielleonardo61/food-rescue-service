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

/// Data contoh sampai endpoint beranda dari Peran 2 tersedia.
Beranda berandaContoh() {
  Map<String, dynamic> listing(
    int id,
    String menu,
    int normal,
    int khusus,
    int jam,
    int jarak,
  ) => {
    'listing_id': id,
    'nama_menu': menu,
    'kategori': 'Makanan',
    'foto_url': null,
    'merchant_id': 1,
    'nama_merchant': 'Warung Contoh',
    'harga_normal': normal,
    'harga_khusus': khusus,
    'diskon_persen': (normal - khusus) * 100 ~/ normal,
    'stok': 5,
    'batas_waktu_pengambilan': DateTime.now()
        .add(Duration(hours: jam))
        .toIso8601String(),
    'jarak_meter': jarak,
  };

  final ayam = listing(1, 'Nasi Ayam', 20000, 12000, 3, 1500);
  final roti = listing(2, 'Roti Cokelat', 10000, 4000, 5, 600);

  return Beranda.fromJson({
    'diskon_terbesar': [roti, ayam],
    'segera_berakhir': [ayam, roti],
    'terdekat': [roti, ayam],
    'untukmu': [ayam],
  });
}
