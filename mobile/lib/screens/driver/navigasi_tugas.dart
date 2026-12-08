import 'dart:async';

import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/lokasi.dart';
import '../../driver/navigasi.dart';
import '../../widgets/peta.dart' show petaAktif;

/// Driver dianggap sampai di tujuan dalam jarak ini (kode tampil di merchant).
const _radiusSampaiMeter = 20.0;

/// Rute dari Google paling sering sekali per 20 detik.
const _jedaRute = Duration(seconds: 20);
const _jedaGps = Duration(seconds: 10);

/// Posisi berturut-turut di luar jalur sebelum rute dihitung ulang.
const _posisiKeluarJalur = 3;

/// Navigasi ke [tujuan] yang mengisi layar: petunjuk belokan di atas, peta, lalu
/// [panel] di bawah. Beri key per tugas dan status: satu State = satu tujuan.
///
/// Rute diminta saat posisi pertama terbaca, lalu hanya saat driver keluar jalur
/// (atau permintaan sebelumnya gagal), paling sering sekali per 20 detik.
class NavigasiTugas extends StatefulWidget {
  const NavigasiTugas({
    super.key,
    required this.tujuan,
    required this.ikutiPosisi,
    required this.panel,
    this.saatSampai,
  });

  final Titik tujuan;
  final Stream<Titik> Function() ikutiPosisi;

  /// Dipanggil dengan posisi pertama dalam 20 m dari tujuan sampai hasilnya true;
  /// gagal (false) dicoba lagi pada posisi berikutnya.
  final Future<bool> Function(Titik posisi)? saatSampai;

  /// [sampai]: driver pernah berada dalam 20 m dari tujuan sejak navigasi ini mulai.
  final Widget Function(bool sampai) panel;

  @override
  State<NavigasiTugas> createState() => _NavigasiTugasState();
}

class _NavigasiTugasState extends State<NavigasiTugas> {
  late final ApiClient _api = context.read<ApiClient>();
  StreamSubscription<Titik>? _gps;
  Timer? _ulangGps;
  Timer? _jeda; // selama berjalan, rute tidak diminta lagi
  GoogleMapController? _peta;
  bool _kameraDiarahkan = false;
  Titik? _posisi;
  List<LangkahNavigasi>? _rute;
  bool _meminta = false;
  int _keluarJalur = 0;
  bool _sampai = false;
  Titik? _titikSampai; // posisi pertama dalam 20 m dari tujuan
  bool _melapor = false;
  bool _dilaporkan = false;
  String? _errorGps;
  String? _errorRute;

  @override
  void initState() {
    super.initState();
    _dengarkanGps();
  }

  @override
  void dispose() {
    _gps?.cancel();
    _ulangGps?.cancel();
    _jeda?.cancel();
    super.dispose();
  }

  void _dengarkanGps() {
    _gps = widget.ikutiPosisi().listen(
      _posisiBaru,
      onError: (Object e) {
        // Aliran berhenti setelah error; tanpa posisi, kode di merchant tidak
        // pernah muncul, jadi pesannya harus terlihat dan GPS dicoba lagi.
        _gps?.cancel();
        if (!mounted) return;
        setState(
          () => _errorGps =
              '${e is LokasiException ? e.message : 'Posisi belum terbaca.'} '
              'Dicoba lagi...',
        );
        _ulangGps = Timer(_jedaGps, _dengarkanGps);
      },
    );
  }

  void _posisiBaru(Titik posisi) {
    if (!mounted) return;
    final rute = _rute;
    final arah = rute == null ? null : arahDari(rute, posisi);
    setState(() {
      _posisi = posisi;
      _errorGps = null;
      if (jarakMeter(posisi, widget.tujuan) <= _radiusSampaiMeter) {
        _sampai = true;
        _titikSampai ??= posisi;
      }
      _keluarJalur = arah != null && arah.jarakDariRute > batasKeluarJalurMeter
          ? _keluarJalur + 1
          : 0;
    });
    _arahkanKamera();
    _mintaRute();
    _laporSampai();
  }

  Future<void> _laporSampai() async {
    final lapor = widget.saatSampai;
    final titik = _titikSampai;
    if (lapor == null || titik == null || _dilaporkan || _melapor) return;
    _melapor = true;
    _dilaporkan = await lapor(titik);
    _melapor = false;
  }

  /// Sekali di awal kamera ke posisi driver; sesudahnya peta bebas digeser.
  void _arahkanKamera() {
    final posisi = _posisi;
    if (_kameraDiarahkan || posisi == null || _peta == null) return;
    _kameraDiarahkan = true;
    _peta!.moveCamera(
      CameraUpdate.newLatLngZoom(LatLng(posisi.lat, posisi.lng), 16),
    );
  }

  Future<void> _mintaRute() async {
    final posisi = _posisi;
    final perlu = _rute == null || _keluarJalur >= _posisiKeluarJalur;
    if (posisi == null || !perlu || _meminta || _jeda != null) return;
    _meminta = true;
    _jeda = Timer(_jedaRute, () {
      _jeda = null;
      _mintaRute(); // gagal atau masih di luar jalur: coba lagi
    });
    try {
      final rute = await ambilNavigasi(_api, posisi);
      if (!mounted) return;
      setState(() {
        _rute = rute;
        _keluarJalur = 0;
        _errorRute = null;
      });
    } catch (e) {
      debugPrint('Navigasi gagal: $e');
      if (mounted) {
        setState(
          () => _errorRute = 'Rute belum bisa dihitung. Dicoba lagi sebentar.',
        );
      }
    } finally {
      _meminta = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final rute = _rute;
    final posisi = _posisi;
    final arah = rute == null || posisi == null ? null : arahDari(rute, posisi);
    final skema = Theme.of(context).colorScheme;
    final gayaError = TextStyle(color: skema.error);

    return Column(
      children: [
        Material(
          color: skema.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: SizedBox(
              width: double.infinity,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    arah?.petunjuk ??
                        (posisi == null
                            ? 'Membaca posisi Anda...'
                            : 'Menghitung rute...'),
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: skema.onPrimaryContainer,
                    ),
                  ),
                  if (arah != null)
                    Text(
                      'Sisa ${jarakSingkat(arah.sisaMeter)} ke '
                      '${widget.tujuan.nama}',
                    ),
                  if (_errorRute case final pesan?)
                    Text(pesan, style: gayaError),
                  if (_errorGps case final pesan?)
                    Text(pesan, style: gayaError),
                ],
              ),
            ),
          ),
        ),
        Expanded(child: _petaNavigasi(rute)),
        widget.panel(_sampai),
      ],
    );
  }

  Widget _petaNavigasi(List<LangkahNavigasi>? rute) {
    final tujuan = LatLng(widget.tujuan.lat, widget.tujuan.lng);
    if (!petaAktif) {
      return Center(child: Text('Peta navigasi ke ${widget.tujuan.nama}'));
    }
    return GoogleMap(
      initialCameraPosition: CameraPosition(target: tujuan, zoom: 15),
      myLocationEnabled: true, // titik biru driver; izin sudah diminta GPS
      myLocationButtonEnabled: true,
      onMapCreated: (peta) {
        _peta = peta;
        _arahkanKamera();
      },
      markers: {
        Marker(
          markerId: const MarkerId('tujuan'),
          position: tujuan,
          infoWindow: InfoWindow(title: widget.tujuan.nama),
        ),
      },
      polylines: {
        if (rute != null)
          Polyline(
            polylineId: const PolylineId('rute'),
            width: 6,
            color: const Color(0xFF18845F),
            points: [
              for (final l in rute)
                for (final p in l.titik) LatLng(p[0], p[1]),
            ],
          ),
      },
    );
  }
}
