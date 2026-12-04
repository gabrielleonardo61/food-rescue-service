import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../auth/auth_state.dart';
import '../../core/format.dart';
import '../../core/lokasi.dart';
import '../../driver/driver.dart';
import '../../widgets/peta.dart';

class DriverHomeScreen extends StatefulWidget {
  const DriverHomeScreen({super.key});

  @override
  State<DriverHomeScreen> createState() => _DriverHomeScreenState();
}

class _DriverHomeScreenState extends State<DriverHomeScreen> {
  Timer? _gps;
  Titik? _posisi;
  bool _sibuk = false;
  bool _anggapDiTitik = false;

  @override
  void dispose() {
    _gps?.cancel();
    super.dispose();
  }

  void _pesan(String teks) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(teks)));
  }

  Future<bool> _bacaPosisi() async {
    try {
      final titik = await posisiSaya();
      if (mounted) setState(() => _posisi = titik);
      return true;
    } on LokasiException catch (e) {
      _pesan(e.message);
      return false;
    }
  }

  Future<void> _aturOnline(bool nilai) async {
    final driver = context.read<DriverContoh>();
    _gps?.cancel();
    if (!nilai) {
      driver.aturOnline(false);
      return;
    }
    setState(() => _sibuk = true);
    final bisa = await _bacaPosisi();
    if (!mounted) return;
    setState(() => _sibuk = false);
    if (!bisa) return;
    driver.aturOnline(true);
    // Posisi dikirim ke server di sini setelah endpoint lokasi tersedia.
    _gps = Timer.periodic(const Duration(seconds: 30), (_) => _bacaPosisi());
  }

  Future<void> _tandaiTerkirim() async {
    final driver = context.read<DriverContoh>();
    final tugas = driver.tugas;
    if (tugas == null || _sibuk) return;
    var jarak = 0.0;
    if (!_anggapDiTitik) {
      setState(() => _sibuk = true);
      final bisa = await _bacaPosisi();
      if (!mounted) return;
      setState(() => _sibuk = false);
      if (!bisa) return;
      jarak = jarakMeter(_posisi!, tugas.customer);
    }
    final selesai = driver.tandaiTerkirim(jarak);
    _pesan(selesai ? 'Pengantaran selesai.' : 'Pesanan gagal terkirim');
  }

  Future<void> _batalkan() async {
    final driver = context.read<DriverContoh>();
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
    driver.batalkanTugas();
  }

  @override
  Widget build(BuildContext context) {
    final driver = context.watch<DriverContoh>();
    final nama = context.watch<AuthState>().user?.nama ?? '';
    final posisi = _posisi;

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
            onPressed: () {
              _gps?.cancel();
              driver.aturOnline(false);
              context.read<AuthState>().logout();
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Halo, $nama'),
          const Text('Tawaran dan tugas masih data contoh.'),
          SwitchListTile(
            title: Text(driver.online ? 'Online' : 'Offline'),
            subtitle: posisi == null
                ? null
                : Text(
                    'Posisi ${posisi.lat.toStringAsFixed(5)}, '
                    '${posisi.lng.toStringAsFixed(5)}',
                  ),
            value: driver.online,
            onChanged: _sibuk ? null : _aturOnline,
          ),
          if (driver.online &&
              driver.tawaran == null &&
              driver.tugas == null)
            OutlinedButton(
              onPressed: driver.munculkanTawaran,
              child: const Text('Munculkan tawaran contoh'),
            ),
          if (driver.tawaran case final t?) ..._kartuTawaran(driver, t),
          if (driver.tugas case final t?) ..._kartuTugas(driver, t),
        ],
      ),
    );
  }

  List<Widget> _rincian(Tawaran t) => [
    Text(
      '${t.namaMenu} x${t.jumlah}',
      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
    ),
    Text('Berat: ${t.beratTotalGram ?? '-'} gram'),
    Text('Merchant: ${t.namaMerchant}, ${t.alamatMerchant}'),
    Text('Antar ke: ${t.alamatAntar}'),
    Text('Pendapatan: ${rupiah(t.pendapatan)}'),
    ...t.ruas.map(Text.new),
  ];

  List<Widget> _kartuTawaran(DriverContoh driver, Tawaran t) => [
    const SizedBox(height: 12),
    Text('Tawaran berakhir dalam ${driver.sisaDetik} detik'),
    LinearProgressIndicator(value: driver.sisaDetik / DriverContoh.batasDetik),
    ..._rincian(t),
    PetaRute(polylines: t.polylines, titik: [t.merchant, t.customer]),
    FilledButton(onPressed: driver.terima, child: const Text('Terima')),
    TextButton(onPressed: driver.lewati, child: const Text('Lewati')),
  ];

  List<Widget> _kartuTugas(DriverContoh driver, Tawaran t) {
    final keMerchant = driver.tahap == TahapTugas.keMerchant;
    return [
      const SizedBox(height: 12),
      Text(keMerchant ? 'Menuju merchant' : 'Menuju customer'),
      ..._rincian(t),
      PetaRute(
        polylines: t.polylines,
        titik: [keMerchant ? t.merchant : t.customer],
      ),
      if (keMerchant) ...[
        const Text(
          'Tunjukkan kode ke merchant: ${DriverContoh.kodeContoh}',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        OutlinedButton(
          onPressed: driver.merchantMemverifikasi,
          child: const Text('Simulasikan verifikasi merchant'),
        ),
      ] else ...[
        SwitchListTile(
          title: const Text('Uji coba: anggap saya di titik antar'),
          value: _anggapDiTitik,
          onChanged: (v) => setState(() => _anggapDiTitik = v),
        ),
        FilledButton(
          onPressed: _sibuk ? null : _tandaiTerkirim,
          child: const Text('Tandai terkirim'),
        ),
      ],
      TextButton(onPressed: _batalkan, child: const Text('Batalkan tugas')),
    ];
  }
}
