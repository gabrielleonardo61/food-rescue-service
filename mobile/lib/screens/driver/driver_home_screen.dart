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
import '../../driver/layanan_posisi.dart';
import '../../widgets/formulir.dart';
import '../../widgets/keadaan_kosong.dart';
import '../../widgets/lencana.dart';
import '../../widgets/muat_data.dart';
import '../../widgets/peta.dart';
import 'navigasi_tugas.dart';

/// Jam:menit dibulatkan ke atas, supaya tombol sudah aktif lagi pada jam itu.
@visibleForTesting
String jamBuka(DateTime t) {
  final b = t.second == 0 && t.millisecond == 0 && t.microsecond == 0
      ? t
      : t.add(const Duration(minutes: 1));
  return '${b.hour.toString().padLeft(2, '0')}:'
      '${b.minute.toString().padLeft(2, '0')}';
}

class DriverHomeScreen extends StatefulWidget {
  const DriverHomeScreen({
    super.key,
    this.bacaPosisi = posisiSaya,
    this.ikutiPosisi = aliranPosisi,
    this.kirimPosisiLatar = aturKirimPosisi,
  });

  /// GPS perangkat; diganti di test.
  final Future<Titik> Function() bacaPosisi;

  /// Posisi terus-menerus untuk navigasi selama membawa tugas; diganti di test.
  final Stream<Titik> Function() ikutiPosisi;

  /// Nyalakan (true) atau hentikan kiriman posisi di latar belakang; diganti di test.
  final Future<void> Function(bool aktif) kirimPosisiLatar;

  @override
  State<DriverHomeScreen> createState() => _DriverHomeScreenState();
}

class _DriverHomeScreenState extends State<DriverHomeScreen> {
  late final ApiClient _api = context.read<ApiClient>();

  Timer? _polling;
  Timer? _gps;
  Timer? _hitungMundur;
  Pesanan? _tugas;
  RuteTugas? _rute;
  String? _kunciRute; // id:status tugas pemilik _rute
  Tawaran? _tawaran;
  int _sisaDetik = 0;
  Titik? _posisi;
  bool _online = false;
  DateTime? _bukaKunci; // tombol Online/Offline terkunci server sampai jam ini
  Timer? _kunci;
  bool _sibuk = false;
  bool _memuat = false;
  // Menjadi false jika server belum punya endpoint tawaran.
  bool _tawaranTersedia = true;
  bool _anggapDiTitik = false;
  bool _anggapDiMerchant = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _api.terputus.addListener(_sambungan);
    _muatStatus().then((_) => _muat());
    _polling = Timer.periodic(const Duration(seconds: 5), (_) {
      if (_online || _tugas != null) _muat();
    });
  }

  // Tersambung lagi: muat ulang, supaya hasil aksi yang tadi gagal juga terlihat.
  void _sambungan() {
    if (_api.terputus.value) return;
    if (!_online) _muatStatus();
    _muat();
  }

  /// Status Online tersimpan di server dan tidak berubah saat aplikasi ditutup atau
  /// driver keluar akun, jadi dibaca saat layar dibuka (bukan tekan tombol).
  Future<void> _muatStatus() async {
    try {
      final online = await ambilStatusOnline(_api);
      if (!mounted || !online || _online) return;
      setState(() => _online = true);
      _mulaiPosisiBerkala();
    } catch (e) {
      // Dicoba lagi saat tersambung.
      debugPrint('Status online belum terbaca: $e');
    }
  }

  /// Posisi dikirim layanan latar belakang, juga setelah aplikasi diusap. Layar
  /// hanya membaca GPS untuk ditampilkan.
  void _mulaiPosisiBerkala() {
    widget
        .kirimPosisiLatar(true)
        .catchError((Object e) => debugPrint('Layanan posisi gagal: $e'));
    _gps?.cancel();
    _gps = Timer.periodic(const Duration(seconds: 30), (_) => _bacaPosisi());
  }

  @override
  void dispose() {
    _api.terputus.removeListener(_sambungan);
    _polling?.cancel();
    _gps?.cancel();
    _hitungMundur?.cancel();
    _kunci?.cancel();
    super.dispose();
  }

  Future<void> _muat() async {
    if (_memuat) return;
    _memuat = true;
    try {
      final tugas = await ambilTugas(_api);
      if (!mounted) return;
      // Bukan status saja: tugas baru bisa diterima dalam satu putaran polling.
      final kunci = tugas == null ? null : '${tugas.id}:${tugas.status}';
      setState(() {
        _tugas = tugas;
        _error = null;
        if (kunci != _kunciRute) {
          _rute = null;
          _kunciRute = null;
        }
      });
      if (tugas != null) {
        _tutupTawaran();
        if (_kunciRute == null) {
          final rute = await ambilRute(_api);
          if (!mounted) return;
          setState(() {
            _rute = rute;
            _kunciRute = kunci;
          });
        }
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
      final titik = await widget.bacaPosisi();
      if (mounted) setState(() => _posisi = titik);
      return titik;
    } on LokasiException catch (e) {
      pesan.showSnackBar(SnackBar(content: Text(e.message)));
      return null;
    }
  }

  /// Tombol Online/Offline langsung dikirim ke server. Tekan keenam dalam 10 menit
  /// membuat server mengunci tombol 5 menit; selama itu tombol nonaktif.
  Future<void> _aturOnline(bool nilai) async {
    setState(() => _sibuk = true);
    final kunci = await (nilai ? _kirimOnline() : _kirimOffline());
    if (!mounted) return;
    setState(() {
      _sibuk = false;
      if (kunci != null) {
        _bukaKunci = DateTime.now().add(Duration(seconds: kunci));
      }
    });
    if (kunci == null) return;
    _kunci?.cancel();
    _kunci = Timer(Duration(seconds: kunci), () {
      if (mounted) setState(() => _bukaKunci = null);
    });
  }

  /// Lama kunci tombol (detik) dari server, atau null.
  Future<int?> _kirimOnline() async {
    final titik = await _bacaPosisi();
    if (titik == null || !mounted) return null;
    int? kunci;
    final berhasil = await jalankanAksi(context, () async {
      kunci = await kirimOnline(_api, titik);
    });
    if (!berhasil || !mounted) return null;
    setState(() => _online = true);
    _mulaiPosisiBerkala();
    await _muat();
    return kunci;
  }

  /// Lama kunci tombol (detik) dari server, atau null.
  Future<int?> _kirimOffline() async {
    int? kunci;
    final berhasil = await jalankanAksi(context, () async {
      kunci = await kirimOffline(_api);
    });
    // Gagal: tetap Online, karena status hanya berubah jika server menerimanya.
    // Posisi yang masih terkirim sesudah Offline ditolak server.
    if (!berhasil || !mounted) return null;
    _tutupTawaran();
    _gps?.cancel();
    widget
        .kirimPosisiLatar(false)
        .catchError((Object e) => debugPrint('Layanan posisi gagal: $e'));
    setState(() => _online = false);
    return kunci;
  }

  /// Kabari merchant bahwa driver sudah sampai; false jika gagal (dicoba lagi).
  Future<bool> _laporTiba(Titik posisi) async {
    try {
      await laporTiba(_api, posisi);
      return true;
    } catch (e) {
      debugPrint('Kedatangan belum terkirim: $e');
      return false;
    }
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
    final rute = _rute;

    if (tugas != null) {
      // Layar penuh sampai tugas berakhir (server tidak lagi mengembalikannya).
      // Error polling tampil di panel, jadi navigasi tidak dibuat ulang.
      return Scaffold(
        body: SafeArea(
          child: rute == null
              ? Column(
                  children: [
                    const Expanded(
                      child: Center(child: Text('Memuat rute...')),
                    ),
                    _panelTugas(tugas, false),
                  ],
                )
              : NavigasiTugas(
                  key: ValueKey('navigasi $_kunciRute'),
                  tujuan: tugas.status == 'ditugaskan'
                      ? rute.merchant
                      : rute.customer,
                  ikutiPosisi: widget.ikutiPosisi,
                  panel: (sampai) => _panelTugas(tugas, sampai),
                  saatSampai: tugas.status == 'ditugaskan' ? _laporTiba : null,
                ),
        ),
        // Selalu terlihat (tidak ikut digulir), jadi driver bisa membatalkan kapan
        // saja selama membawa order.
        bottomNavigationBar: BottomAppBar(
          child: Center(
            child: TombolAksi(
              label: 'Batalkan tugas',
              utama: false,
              aksi: () => _batalkan(tugas),
            ),
          ),
        ),
      );
    }

    final tema = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Beranda Driver'),
        actions: [
          IconButton(
            tooltip: 'Status pendaftaran',
            icon: const Icon(Icons.badge_rounded),
            onPressed: () => context.push('/driver/pendaftaran'),
          ),
          IconButton(
            tooltip: 'Statistik',
            icon: const Icon(Icons.bar_chart_rounded),
            onPressed: () => context.push('/driver/statistik'),
          ),
          IconButton(
            tooltip: 'Keluar',
            icon: const Icon(Icons.logout_rounded),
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
            Text('Halo, $nama', style: tema.textTheme.headlineSmall),
            const SizedBox(height: 12),
            Card(
              margin: EdgeInsets.zero,
              child: SwitchListTile(
                title: Row(
                  children: [
                    Text(_online ? 'Online' : 'Offline', style: tema.textTheme.titleMedium),
                    const SizedBox(width: 8),
                    Lencana(
                      _online ? 'Siap antar' : 'Istirahat',
                      jenis: _online ? JenisLencana.sukses : JenisLencana.netral,
                    ),
                  ],
                ),
                subtitle: _bukaKunci != null
                    ? Text(
                        'Status bisa diubah lagi pukul ${jamBuka(_bukaKunci!)}.',
                      )
                    : posisi == null
                    ? const Text('Aktifkan untuk mulai menerima tawaran pengantaran.')
                    : Text(
                        'Posisi ${posisi.lat.toStringAsFixed(5)}, '
                        '${posisi.lng.toStringAsFixed(5)}',
                      ),
                value: _online,
                onChanged: _sibuk || _bukaKunci != null ? null : _aturOnline,
              ),
            ),
            if (_error case final pesan?) ...[
              const SizedBox(height: 12),
              KotakPesan(jenis: JenisLencana.galat, isi: Text(pesan)),
            ],
            if (!_tawaranTersedia) ...[
              const SizedBox(height: 12),
              const KotakPesan(
                jenis: JenisLencana.peringatan,
                isi: Text('Tawaran order menunggu endpoint di server.'),
              ),
            ],
            if (tawaran == null) ...[
              const SizedBox(height: 16),
              const KeadaanKosong('Belum ada tugas aktif.'),
              if (kDebugMode)
                OutlinedButton(
                  onPressed: () => _tampilkanTawaran(tawaranContoh()),
                  child: const Text('Lihat contoh tawaran (uji coba)'),
                ),
            ],
            if (tawaran != null) ..._kartuTawaran(tawaran),
          ],
        ),
      ),
    );
  }

  List<Widget> _kartuTawaran(Tawaran t) {
    final tema = Theme.of(context);
    final w = tema.colorScheme;
    return [
      const SizedBox(height: 14),
      Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Tawaran berakhir dalam $_sisaDetik detik',
                    style: tema.textTheme.labelLarge?.copyWith(color: w.primary),
                  ),
                  Lencana(
                    'Pendapatan: ${rupiah(t.pendapatan)}',
                    jenis: JenisLencana.sukses,
                  ),
                ],
              ),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: t.batasDetik > 0 ? _sisaDetik / t.batasDetik : 0,
                  minHeight: 8,
                ),
              ),
              Text(
                '${t.namaMenu} x${t.jumlah}',
                style: tema.textTheme.titleLarge,
              ),
              Text('Berat: ${t.beratTotalGram ?? '-'} gram'),
              Text('Merchant: ${t.namaMerchant}, ${t.alamatMerchant}'),
              Text('Antar ke: ${t.alamatAntar}'),
              for (final r in t.ruas)
                Text(
                  r,
                  style: tema.textTheme.bodyMedium?.copyWith(
                    color: w.onSurfaceVariant,
                  ),
                ),
              // Kunci: tanpa ini peta dibuat ulang (berkedip) tiap ada baris di
              // atasnya yang muncul atau hilang, misalnya pesan error saat
              // polling gagal.
              PetaRute(
                key: ValueKey('tawaran ${t.id}'),
                polylines: t.polylines,
                titik: [t.merchant, t.customer],
              ),
              TombolAksi(
                label: 'Terima',
                aksi: () => _jawabTawaran(t, 'terima'),
              ),
              TombolAksi(
                label: 'Lewati',
                utama: false,
                aksi: () => _jawabTawaran(t, 'lewati'),
              ),
            ],
          ),
        ),
      ),
    ];
  }

  /// Bagian bawah layar navigasi; digulir jika tidak muat.
  Widget _panelTugas(Pesanan t, bool sampai) {
    final keMerchant = t.status == 'ditugaskan';
    // Kode baru tampil saat driver sudah di merchant (dalam 20 m).
    final kodeTampil = sampai || (kDebugMode && _anggapDiMerchant);
    const tebal = TextStyle(fontSize: 18, fontWeight: FontWeight.bold);
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.45,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error case final pesan?)
              Text(
                pesan,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            Text(keMerchant ? 'Menuju merchant' : 'Menuju customer'),
            Text('${t.namaMenu} x${t.jumlah}', style: tebal),
            Text('Merchant: ${t.namaMerchant}, ${t.alamatMerchant ?? '-'}'),
            Text('Customer: ${t.namaCustomer ?? '-'}'),
            Text('Antar ke: ${t.alamatAntar ?? '-'}'),
            if (keMerchant) ...[
              if (kodeTampil)
                Text(
                  'Tunjukkan kode ke merchant: ${t.pickupCode ?? '-'}',
                  style: tebal,
                )
              else
                const Text('Kode muncul saat Anda sampai di merchant.'),
              if (kDebugMode && !sampai)
                SwitchListTile(
                  title: const Text('Uji coba: anggap saya di merchant'),
                  value: _anggapDiMerchant,
                  onChanged: (v) {
                    setState(() => _anggapDiMerchant = v);
                    // Merchant ikut dikabari, seperti driver yang benar sampai.
                    final merchant = _rute?.merchant;
                    if (v && merchant != null) _laporTiba(merchant);
                  },
                ),
            ] else ...[
              if (kDebugMode)
                SwitchListTile(
                  title: const Text('Uji coba: anggap saya di titik antar'),
                  value: _anggapDiTitik,
                  onChanged: (v) => setState(() => _anggapDiTitik = v),
                ),
              TombolAksi(
                label: 'Tandai terkirim',
                aksi: () => _tandaiTerkirim(t),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
