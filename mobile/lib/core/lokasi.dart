import 'package:geocoding/geocoding.dart' show Geocoding, Placemark;
import 'package:geolocator/geolocator.dart';

class Titik {
  const Titik(this.nama, this.lat, this.lng);

  final String nama;
  final double lat;
  final double lng;
}

const titikContoh = [
  Titik('Asrama UI', -6.3488, 106.8296),
  Titik('Stasiun UI', -6.3611, 106.8317),
  Titik('Fasilkom UI', -6.3646, 106.8286),
];

class LokasiException implements Exception {
  const LokasiException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Posisi perangkat, sekaligus meminta izin lokasi bila perlu.
Future<Titik> posisiSaya() async {
  if (!await Geolocator.isLocationServiceEnabled()) {
    throw const LokasiException('GPS mati. Nyalakan lokasi di HP.');
  }
  var izin = await Geolocator.checkPermission();
  if (izin == LocationPermission.denied) {
    izin = await Geolocator.requestPermission();
  }
  if (izin == LocationPermission.denied ||
      izin == LocationPermission.deniedForever) {
    throw const LokasiException('Izin lokasi ditolak.');
  }
  try {
    final p = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 15),
      ),
    );
    return Titik('Lokasi saya', p.latitude, p.longitude);
  } catch (_) {
    throw const LokasiException('Posisi belum terbaca.');
  }
}

/// Posisi perangkat terus-menerus: posisi sekarang dulu (izin dan GPS dicek
/// [posisiSaya]), lalu setiap kali berpindah 5 m. Berhenti saat langganan dibatalkan.
Stream<Titik> aliranPosisi() async* {
  yield await posisiSaya();
  yield* Geolocator.getPositionStream(
    locationSettings: const LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 5,
    ),
  ).map((p) => Titik('Lokasi saya', p.latitude, p.longitude));
}

/// Alamat tulisan sebuah titik dari geocoder bawaan HP, atau null jika tidak
/// terbaca (tanpa internet, titik di tengah laut, dan sebagainya).
Future<String?> alamatTitik(double lat, double lng) async {
  try {
    return alamatDari(
      await Geocoding()
          .placemarkFromCoordinates(lat, lng)
          // geocoding_android 5.1 tidak pernah selesai jika geocoder Android 13+
          // gagal, jadi tanpa batas waktu layar menunggu selamanya.
          .timeout(const Duration(seconds: 10)),
    );
  } catch (_) {
    return null;
  }
}

/// Di Android `street` berisi alamat lengkap (Address.getAddressLine(0)).
String? alamatDari(List<Placemark> hasil) {
  final alamat = hasil.isEmpty ? '' : (hasil.first.street ?? '').trim();
  return alamat.isEmpty ? null : alamat;
}

double jarakMeter(Titik a, Titik b) =>
    Geolocator.distanceBetween(a.lat, a.lng, b.lat, b.lng);
