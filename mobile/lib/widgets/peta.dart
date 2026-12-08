import 'package:flutter/foundation.dart' show Factory;
import 'package:flutter/gestures.dart'
    show EagerGestureRecognizer, OneSequenceGestureRecognizer;
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../core/lokasi.dart';
import '../core/polyline.dart';

/// Peta asli hanya dipakai bila dijalankan dengan --dart-define=PETA=true
/// (setelah MAPS_API_KEY terpasang). Tanpa itu dipakai pilihan contoh.
const petaAktif = bool.fromEnvironment('PETA');

Future<Titik?> pilihLokasi(BuildContext context) => Navigator.of(
  context,
).push<Titik>(MaterialPageRoute(builder: (_) => const _PilihLokasiScreen()));

class _PilihLokasiScreen extends StatefulWidget {
  const _PilihLokasiScreen();

  @override
  State<_PilihLokasiScreen> createState() => _PilihLokasiScreenState();
}

class _PilihLokasiScreenState extends State<_PilihLokasiScreen> {
  GoogleMapController? _peta;
  // Titik di bawah pin; ikut berubah selama peta digeser.
  var _tengah = LatLng(titikContoh.first.lat, titikContoh.first.lng);
  LatLng? _diminta; // titik terakhir yang alamatnya diminta
  ({LatLng titik, String? alamat})? _hasil; // alamat null = tidak terbaca
  bool _bergerak = false;
  String? _error;
  bool _mencari = false;

  Future<void> _bacaAlamat() async {
    final titik = _tengah;
    // Peta baru dibuat dan kamera berhenti bisa meminta titik yang sama.
    if (titik == _diminta) return;
    _diminta = titik;
    final alamat = await alamatTitik(titik.latitude, titik.longitude);
    // Hasil titik lama dibuang jika peta sudah digeser lagi.
    if (mounted && titik == _tengah) {
      setState(() => _hasil = (titik: titik, alamat: alamat));
    }
  }

  Future<void> _pakaiGps() async {
    setState(() {
      _mencari = true;
      _error = null;
    });
    try {
      final titik = await posisiSaya();
      if (petaAktif) {
        // Alamat dibaca saat kamera berhenti, sama seperti peta digeser.
        await _peta?.animateCamera(
          CameraUpdate.newLatLngZoom(LatLng(titik.lat, titik.lng), 17),
        );
      } else {
        final alamat = await alamatTitik(titik.lat, titik.lng);
        if (!mounted) return;
        if (alamat != null) {
          Navigator.of(context).pop(Titik(alamat, titik.lat, titik.lng));
          return;
        }
        _error = 'Alamat lokasi Anda tidak terbaca.';
      }
    } on LokasiException catch (e) {
      _error = e.message;
    }
    if (mounted) setState(() => _mencari = false);
  }

  @override
  Widget build(BuildContext context) {
    final hasil = _hasil;
    final terbaca = !_bergerak && hasil != null && hasil.titik == _tengah
        ? hasil
        : null;
    final alamat = terbaca?.alamat;

    return Scaffold(
      appBar: AppBar(title: const Text('Pilih Lokasi')),
      body: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.my_location),
            title: Text(_mencari ? 'Mencari posisi...' : 'Pakai lokasi saya'),
            subtitle: _error == null ? null : Text(_error!),
            onTap: _mencari ? null : _pakaiGps,
          ),
          Expanded(
            child: petaAktif
                ? Stack(
                    fit: StackFit.expand,
                    children: [
                      GoogleMap(
                        initialCameraPosition: CameraPosition(
                          target: _tengah,
                          zoom: 15,
                        ),
                        zoomControlsEnabled: false, // geser dan cubit saja
                        onMapCreated: (peta) {
                          _peta = peta;
                          _bacaAlamat(); // onCameraIdle belum tentu terpanggil
                        },
                        onCameraMoveStarted: () =>
                            setState(() => _bergerak = true),
                        onCameraMove: (posisi) => _tengah = posisi.target,
                        onCameraIdle: () {
                          setState(() => _bergerak = false);
                          _bacaAlamat();
                        },
                      ),
                      // Ujung pin (bukan tengah ikonnya) tepat di tengah peta.
                      IgnorePointer(
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 40),
                            child: Icon(
                              Icons.location_on,
                              size: 48,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                          ),
                        ),
                      ),
                    ],
                  )
                : ListView(
                    children: [
                      const ListTile(title: Text('Lokasi contoh')),
                      ...titikContoh.map(
                        (t) => ListTile(
                          leading: const Icon(Icons.place),
                          title: Text(t.nama),
                          onTap: () => Navigator.of(context).pop(t),
                        ),
                      ),
                    ],
                  ),
          ),
          if (petaAktif)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    terbaca == null
                        ? 'Membaca alamat...'
                        : alamat ??
                              'Alamat titik ini tidak terbaca. '
                                  'Geser sedikit titiknya.',
                    style: terbaca != null && alamat == null
                        ? TextStyle(color: Theme.of(context).colorScheme.error)
                        : null,
                  ),
                  const SizedBox(height: 12),
                  // Tanpa alamat titik tidak bisa dipakai, jadi ongkir pun
                  // tidak dicek (jatah cek ongkir customer tidak berkurang).
                  FilledButton(
                    onPressed: terbaca == null || alamat == null
                        ? null
                        : () => Navigator.of(context).pop(
                            Titik(
                              alamat,
                              terbaca.titik.latitude,
                              terbaca.titik.longitude,
                            ),
                          ),
                    child: const Text('Pakai titik ini'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Peta rute dari polyline terenkode (legs[].polyline).
class PetaRute extends StatelessWidget {
  const PetaRute({super.key, required this.polylines, required this.titik});

  final List<String> polylines;
  final List<Titik> titik;

  @override
  Widget build(BuildContext context) {
    if (!petaAktif || titik.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text('Peta rute: ${titik.map((t) => t.nama).join(' > ')}'),
        ),
      );
    }
    return SizedBox(
      height: 220,
      child: GoogleMap(
        initialCameraPosition: CameraPosition(
          target: LatLng(titik.first.lat, titik.first.lng),
          zoom: 14,
        ),
        // Peta ada di dalam daftar: tanpa ini geseran diambil daftar, bukan peta.
        gestureRecognizers: {
          Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
        },
        markers: {
          for (final t in titik)
            Marker(
              markerId: MarkerId(t.nama),
              position: LatLng(t.lat, t.lng),
              infoWindow: InfoWindow(title: t.nama),
            ),
        },
        polylines: {
          for (var i = 0; i < polylines.length; i++)
            Polyline(
              polylineId: PolylineId('ruas$i'),
              width: 5,
              color: const Color(0xFF18845F),
              points: bacaPolyline(
                polylines[i],
              ).map((p) => LatLng(p[0], p[1])).toList(),
            ),
        },
      ),
    );
  }
}
