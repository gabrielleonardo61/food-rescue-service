import 'package:flutter/foundation.dart';

import '../core/api_client.dart';
import '../core/lokasi.dart';
import '../customer/pesanan.dart';

class ListingToko {
  const ListingToko({
    required this.id,
    required this.namaMenu,
    required this.hargaKhusus,
    required this.stok,
    required this.batas,
    required this.status,
  });

  factory ListingToko.fromJson(Map<String, dynamic> json) => ListingToko(
    id: json['id'] as int,
    namaMenu: json['nama_menu'] as String,
    hargaKhusus: json['harga_khusus'] as int,
    stok: json['stok'] as int,
    batas: DateTime.parse(json['batas_waktu_pengambilan'] as String),
    status: json['status'] as String,
  );

  final int id;
  final String namaMenu;
  final int hargaKhusus;
  final int stok;
  final DateTime batas;
  final String status;
}

Future<List<ListingToko>> ambilListingToko(ApiClient api) async => daftarDari(
  await api.get('/merchant/listing'),
).map(ListingToko.fromJson).toList();

/// Lokasi toko di memori sampai endpoint lokasi tersedia.
class TokoContoh extends ChangeNotifier {
  Titik? lokasi;

  void aturLokasi(Titik titik) {
    lokasi = titik;
    notifyListeners();
  }
}
