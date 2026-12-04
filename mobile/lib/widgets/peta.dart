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
  Titik? _dipilih;
  String? _error;
  bool _mencari = false;

  Future<void> _pakaiGps() async {
    setState(() {
      _mencari = true;
      _error = null;
    });
    try {
      final titik = await posisiSaya();
      if (mounted) Navigator.of(context).pop(titik);
    } on LokasiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _mencari = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final dipilih = _dipilih;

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
                ? GoogleMap(
                    initialCameraPosition: CameraPosition(
                      target: LatLng(titikContoh.first.lat, titikContoh.first.lng),
                      zoom: 15,
                    ),
                    onTap: (p) => setState(
                      () => _dipilih = Titik(
                        'Titik di peta',
                        p.latitude,
                        p.longitude,
                      ),
                    ),
                    markers: {
                      if (dipilih != null)
                        Marker(
                          markerId: const MarkerId('pilihan'),
                          position: LatLng(dipilih.lat, dipilih.lng),
                        ),
                    },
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
              child: FilledButton(
                onPressed: dipilih == null
                    ? null
                    : () => Navigator.of(context).pop(dipilih),
                child: const Text('Pakai titik ini'),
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
