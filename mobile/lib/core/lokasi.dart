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
    throw const LokasiException('Posisi belum terbaca. Coba lagi.');
  }
}

double jarakMeter(Titik a, Titik b) =>
    Geolocator.distanceBetween(a.lat, a.lng, b.lat, b.lng);
