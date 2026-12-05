import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../auth/auth_state.dart';
import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/lokasi.dart';
import '../../customer/pesanan.dart';
import '../../driver/driver.dart';
import '../../widgets/muat_data.dart';
import '../../widgets/peta.dart';

class DriverHomeScreen extends StatefulWidget {
  const DriverHomeScreen({super.key});

  @override
  State<DriverHomeScreen> createState() => _DriverHomeScreenState();
}

class _DriverHomeScreenState extends State<DriverHomeScreen> {
  late final ApiClient _api = context.read<ApiClient>();

  Timer? _polling;
  Timer? _gps;
  Timer? _hitungMundur;
  Pesanan? _tugas;
  Tawaran? _tawaran;
  int _sisaDetik = 0;
  Titik? _posisi;
  bool _online = false;
  bool _sibuk = false;
  bool _memuat = false;
  // Menjadi false jika server belum punya endpoint tawaran.
  bool _tawaranTersedia = true;
  bool _anggapDiTitik = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _muat();
    _polling = Timer.periodic(const Duration(seconds: 5), (_) {
      if (_online || _tugas != null) _muat();
    });
  }

  @override
  void dispose() {
    _polling?.cancel();
    _gps?.cancel();
    _hitungMundur?.cancel();
    super.dispose();
  }

  Future<void> _muat() async {
    if (_memuat) return;
    _memuat = true;
    try {
      final tugas = await ambilTugas(_api);
      if (!mounted) return;
      setState(() {
        _tugas = tugas;
        _error = null;
      });
      if (tugas != null) {
        _tutupTawaran();
      } else if (_online && _tawaran == null && _tawaranTersedia) {
        await _muatTawaran();
      }
    } catch (e) {
      if (mounted) setState(() => _error = pesanError(e));
    } finally {
      _memuat = false;
    }
  }

  Future<void> _muatTawaran() async {
    try {
      final data = await _api.get('/driver/tawaran');
      if (!mounted || !_online || data == null) return;
      _tampilkanTawaran(
        Tawaran.fromJson(Map<String, dynamic>.from(data as Map)),
      );
    } on ApiException catch (e) {
      if (e.statusCode != 404) rethrow;
      if (mounted) setState(() => _tawaranTersedia = false);
    }
  }

  void _tampilkanTawaran(Tawaran tawaran) {
    if (tawaran.sisaDetik <= 0) return;
    _hitungMundur?.cancel();
    setState(() {
      _tawaran = tawaran;
      _sisaDetik = tawaran.sisaDetik;
    });
    _hitungMundur = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_sisaDetik <= 1) {
        _tutupTawaran();
      } else {
        setState(() => _sisaDetik--);
      }
    });
  }

  void _tutupTawaran() {
    _hitungMundur?.cancel();
    _hitungMundur = null;
    if (mounted && _tawaran != null) setState(() => _tawaran = null);
  }

  Future<void> _jawabTawaran(Tawaran t, String aksi) async {
    if (t.id == 0) {
      _tutupTawaran(); // contoh, tidak dikirim ke server
      return;
    }
    await jalankanAksi(
      context,
      () => _api.post('/driver/tawaran/${t.id}/$aksi'),
    );
    _tutupTawaran();
    await _muat();
  }

  Future<Titik?> _bacaPosisi() async {
    final pesan = ScaffoldMessenger.of(context);
    try {
      final titik = await posisiSaya();
      if (mounted) setState(() => _posisi = titik);
      return titik;
    } on LokasiException catch (e) {
      pesan.showSnackBar(SnackBar(content: Text(e.message)));
      return null;
    }
  }

  Future<void> _aturOnline(bool nilai) async {
    _gps?.cancel();
    if (!nilai) {
      setState(() => _online = false);
      _tutupTawaran();
      return;
    }
    setState(() => _sibuk = true);
    final titik = await _bacaPosisi();
    if (!mounted) return;
    setState(() {
      _sibuk = false;
      _online = titik != null;
    });
    if (titik == null) return;
    // Posisi dikirim ke server di sini setelah endpoint lokasi tersedia.
    _gps = Timer.periodic(const Duration(seconds: 30), (_) => _bacaPosisi());
    await _muat();
  }

  Future<void> _tandaiTerkirim(Pesanan tugas) async {
    final lat = tugas.latAntar;
    final lng = tugas.lngAntar;
    final Titik? posisi = kDebugMode && _anggapDiTitik && lat != null
        ? Titik('Titik antar', lat, lng ?? 0)
        : await _bacaPosisi();
    if (posisi == null || !mounted) return;
    var status = '';
    final berhasil = await jalankanAksi(context, () async {
      final data = await _api.post('/driver/tugas/${tugas.id}/selesai', {
        'lat': posisi.lat,
        'lng': posisi.lng,
      });
      status = (data as Map)['status'] as String;
    });
    if (!mounted) return;
    if (berhasil) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            status == 'selesai'
                ? 'Pengantaran selesai.'
                : 'Pesanan gagal terkirim',
          ),
        ),
      );
    }
    await _muat();
  }

  Future<void> _batalkan(Pesanan tugas) async {
    for (final judul in ['Batalkan tugas?', 'Yakin batalkan tugas?']) {
      final ya = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(judul),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Kembali'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Batalkan'),
            ),
          ],
        ),
      );
      if (ya != true || !mounted) return;
    }
    await jalankanAksi(
      context,
      () => _api.post('/driver/tugas/${tugas.id}/batal'),
      sukses: 'Tugas dibatalkan.',
    );
    await _muat();
  }

  @override
  Widget build(BuildContext context) {
    final nama = context.watch<AuthState>().user?.nama ?? '';
    final posisi = _posisi;
    final tugas = _tugas;
    final tawaran = _tawaran;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Beranda Driver'),
        actions: [
          IconButton(
            tooltip: 'Status pendaftaran',
            icon: const Icon(Icons.badge),
            onPressed: () => context.push('/driver/pendaftaran'),
          ),
          IconButton(
            tooltip: 'Statistik',
            icon: const Icon(Icons.bar_chart),
            onPressed: () => context.push('/driver/statistik'),
          ),
          IconButton(
            tooltip: 'Keluar',
            icon: const Icon(Icons.logout),
            onPressed: () => context.read<AuthState>().logout(),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _muat,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            Text('Halo, $nama'),
            SwitchListTile(
              title: Text(_online ? 'Online' : 'Offline'),
              subtitle: posisi == null
                  ? null
                  : Text(
                      'Posisi ${posisi.lat.toStringAsFixed(5)}, '
                      '${posisi.lng.toStringAsFixed(5)}',
                    ),
              value: _online,
              onChanged: _sibuk ? null : _aturOnline,
            ),
            if (_error case final pesan?) ...[
              Text(
                pesan,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              TextButton(onPressed: _muat, child: const Text('Coba Lagi')),
            ],
            if (!_tawaranTersedia)
              const Text('Tawaran order menunggu endpoint di server.'),
            if (tugas == null && tawaran == null) ...[
              const Text('Belum ada tugas aktif.'),
              if (kDebugMode)
                OutlinedButton(
                  onPressed: () => _tampilkanTawaran(tawaranContoh()),
                  child: const Text('Lihat contoh tawaran (uji coba)'),
                ),
            ],
            if (tawaran != null) ..._kartuTawaran(tawaran),
            if (tugas != null) ..._kartuTugas(tugas),
          ],
        ),
      ),
    );
  }

  List<Widget> _kartuTawaran(Tawaran t) => [
    const SizedBox(height: 12),
    Text('Tawaran berakhir dalam $_sisaDetik detik'),
    LinearProgressIndicator(
      value: t.batasDetik > 0 ? _sisaDetik / t.batasDetik : 0,
    ),
    Text(
      '${t.namaMenu} x${t.jumlah}',
      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
    ),
    Text('Berat: ${t.beratTotalGram ?? '-'} gram'),
    Text('Merchant: ${t.namaMerchant}, ${t.alamatMerchant}'),
    Text('Antar ke: ${t.alamatAntar}'),
    Text('Pendapatan: ${rupiah(t.pendapatan)}'),
    ...t.ruas.map(Text.new),
    PetaRute(polylines: t.polylines, titik: [t.merchant, t.customer]),
    TombolAksi(label: 'Terima', aksi: () => _jawabTawaran(t, 'terima')),
    TombolAksi(
      label: 'Lewati',
      utama: false,
      aksi: () => _jawabTawaran(t, 'lewati'),
    ),
  ];

  List<Widget> _kartuTugas(Pesanan t) {
    final keMerchant = t.status == 'ditugaskan';
    final lat = t.latAntar;
    final lng = t.lngAntar;
    return [
      const SizedBox(height: 12),
      Text(keMerchant ? 'Menuju merchant' : 'Menuju customer'),
      Text(
        '${t.namaMenu} x${t.jumlah}',
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
      ),
      Text('Merchant: ${t.namaMerchant}, ${t.alamatMerchant ?? '-'}'),
      Text('Customer: ${t.namaCustomer ?? '-'}'),
      Text('Antar ke: ${t.alamatAntar ?? '-'}'),
      if (!keMerchant && lat != null && lng != null)
        PetaRute(polylines: const [], titik: [Titik('Customer', lat, lng)]),
      if (keMerchant)
        Text(
          'Tunjukkan kode ke merchant: ${t.pickupCode ?? '-'}',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        )
      else ...[
        if (kDebugMode)
          SwitchListTile(
            title: const Text('Uji coba: anggap saya di titik antar'),
            value: _anggapDiTitik,
            onChanged: (v) => setState(() => _anggapDiTitik = v),
          ),
        TombolAksi(label: 'Tandai terkirim', aksi: () => _tandaiTerkirim(t)),
      ],
      TombolAksi(
        label: 'Batalkan tugas',
        utama: false,
        aksi: () => _batalkan(t),
      ),
    ];
  }
}
