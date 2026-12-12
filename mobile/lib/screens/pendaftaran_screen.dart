import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../auth/auth_repository.dart';
import '../auth/auth_state.dart';
import '../auth/session.dart';
import '../core/api_client.dart';
import '../core/format.dart';
import '../core/lokasi.dart';
import '../pendaftaran/periode.dart';
import '../widgets/formulir.dart';
import '../widgets/keadaan_kosong.dart';
import '../widgets/lencana.dart';
import '../widgets/muat_data.dart';
import '../widgets/peta.dart';

Future<Periode> _ambilPeriode(ApiClient api) async => Periode.fromJson(
  Map<String, dynamic>.from(await api.get('/pendaftaran/periode') as Map),
);

Future<void> bukaFormMitra(
  BuildContext context,
  String role, {
  Periode? periodeAwal,
}) => Navigator.of(context).push<void>(
  MaterialPageRoute(
    builder: (_) => FormMitraScreen(role: role, periodeAwal: periodeAwal),
  ),
);

/// Pilih daftar sebagai merchant atau driver.
class PilihMitraScreen extends StatefulWidget {
  const PilihMitraScreen({super.key});

  @override
  State<PilihMitraScreen> createState() => _PilihMitraScreenState();
}

class _PilihMitraScreenState extends State<PilihMitraScreen> {
  late final ApiClient _api;
  Periode? _periode;
  String? _error;
  bool _memuat = true;

  @override
  void initState() {
    super.initState();
    _api = context.read<ApiClient>()..terputus.addListener(_sambungan);
    _muatPeriode();
  }

  void _sambungan() {
    if (!_api.terputus.value && _periode == null) _muatPeriode();
  }

  @override
  void dispose() {
    _api.terputus.removeListener(_sambungan);
    super.dispose();
  }

  Future<void> _muatPeriode() async {
    if (mounted) {
      setState(() {
        _memuat = true;
        _error = null;
      });
    }
    try {
      final periode = await _ambilPeriode(_api);
      if (mounted) {
        setState(() {
          _periode = periode;
          _memuat = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = pesanError(e);
          _memuat = false;
        });
      }
    }
  }

  Widget _kartuPeriode(BuildContext context) {
    final periode = _periode;
    if (_memuat && periode == null) {
      return const KotakPesan(
        jenis: JenisLencana.netral,
        ikon: Icons.schedule_rounded,
        isi: Text('Memeriksa jadwal pendaftaran kuartal ini...'),
      );
    }
    if (periode == null) {
      return KotakPesan(
        jenis: JenisLencana.netral,
        isi: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Pendaftaran dibuka setiap 1–14 Januari, April, Juli, dan Oktober.',
            ),
            if (_error != null) ...[
              const SizedBox(height: 4),
              Text(_error!, style: Theme.of(context).textTheme.bodySmall),
            ],
          ],
        ),
      );
    }
    if (periode.buka) {
      final kuartal = periode.kuartal == null ? '' : ' ${periode.kuartal}';
      final tutup = periode.tutup == null
          ? ''
          : ' hingga ${tanggalPanjang(periode.tutup!)}';
      return KotakPesan(
        jenis: JenisLencana.sukses,
        ikon: Icons.event_available_rounded,
        isi: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            Text(
              'Pendaftaran$kuartal sedang dibuka',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            Text('Berlangsung$tutup. Penilaian otomatis, 1 pengajuan per kuartal.'),
          ],
        ),
      );
    }
    return KotakPesan(
      jenis: JenisLencana.peringatan,
      ikon: Icons.event_busy_rounded,
      isi: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 4,
        children: [
          Text(
            'Pendaftaran sedang ditutup',
            style: Theme.of(context).textTheme.labelLarge,
          ),
          Text(
            'Dibuka kembali ${tanggalPanjang(periode.bukaBerikutnya)} '
            '(1–14 Januari, April, Juli, dan Oktober).',
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final teks = tema.textTheme;
    const peran = [
      (
        role: 'merchant',
        judul: 'Daftar sebagai Merchant',
        label: 'Pemilik usaha makanan atau minuman',
        isi: 'Jual makanan surplus dari usaha Anda sebelum terbuang.',
        syarat: [
          'Alamat & titik lokasi toko di peta',
          'Jam buka dan jam tutup operasional',
          'NIB 13 angka (opsional)',
        ],
      ),
      (
        role: 'driver',
        judul: 'Daftar sebagai Driver',
        label: 'Pengantar pesanan bermotor',
        isi: 'Antar pesanan makanan surplus dengan motor Anda.',
        syarat: [
          'Usia minimal 17 tahun',
          'SIM C & STNK masih berlaku',
          'Usia motor maksimal 15 tahun',
        ],
      ),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Daftar Mitra')),
      body: LatarPelampung(
        child: RefreshIndicator(
          onRefresh: _muatPeriode,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('Pilih peran mitra Anda', style: teks.headlineSmall),
                      const SizedBox(height: 6),
                      Text(
                        'Pendaftaran dinilai otomatis oleh sistem, 1 kali per kuartal.',
                        style: teks.bodyMedium?.copyWith(
                          color: tema.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 16),
                      _kartuPeriode(context),
                      const SizedBox(height: 16),
                      for (final p in peran)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: Card(
                            margin: EdgeInsets.zero,
                            child: InkWell(
                              onTap: () => bukaFormMitra(
                                context,
                                p.role,
                                periodeAwal: _periode,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.center,
                                      children: [
                                        Container(
                                          width: 84,
                                          height: 84,
                                          padding: const EdgeInsets.all(6),
                                          decoration: BoxDecoration(
                                            color: tema
                                                .colorScheme
                                                .primaryContainer
                                                .withValues(alpha: 0.45),
                                            borderRadius: BorderRadius.circular(
                                              16,
                                            ),
                                          ),
                                          child: Image.asset(
                                            'assets/ilustrasi/${p.role}.png',
                                            fit: BoxFit.contain,
                                            excludeFromSemantics: true,
                                          ),
                                        ),
                                        const SizedBox(width: 14),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            spacing: 4,
                                            children: [
                                              Text(
                                                p.judul,
                                                style: teks.titleMedium,
                                              ),
                                              Text(
                                                p.label,
                                                style: teks.labelSmall?.copyWith(
                                                  color: tema.colorScheme.primary,
                                                ),
                                              ),
                                              Text(
                                                p.isi,
                                                style: teks.bodyMedium,
                                              ),
                                            ],
                                          ),
                                        ),
                                        const Icon(Icons.chevron_right_rounded),
                                      ],
                                    ),
                                    const SizedBox(height: 12),
                                    const Divider(height: 1),
                                    const SizedBox(height: 10),
                                    Text(
                                      'Yang perlu disiapkan:',
                                      style: teks.labelSmall?.copyWith(
                                        color: tema.colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    for (final s in p.syarat)
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          bottom: 3,
                                        ),
                                        child: Row(
                                          children: [
                                            Icon(
                                              Icons.check_circle_outline_rounded,
                                              size: 16,
                                              color: tema.colorScheme.tertiary,
                                            ),
                                            const SizedBox(width: 6),
                                            Expanded(
                                              child: Text(
                                                s,
                                                style: teks.bodySmall,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      const SizedBox(height: 4),
                      TextButton.icon(
                        onPressed: () => context.go('/daftar'),
                        icon: const Icon(Icons.shopping_bag_outlined, size: 18),
                        label: const Text(
                          'Ingin membeli makanan surplus? Daftar Customer',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Hasil GET /pendaftaran/status: status akun dan alasan penolakan pengajuan
/// terakhir, sehingga alasan tetap terlihat setelah login ulang.
class _Status {
  const _Status(this.statusAkun, this.kuartal, this.alasan);

  final String statusAkun;
  final String? kuartal;
  final List<String> alasan;
}

Future<(Periode, _Status)> _ambilStatus(ApiClient api, AuthState auth) async {
  final periode = await _ambilPeriode(api);
  final json = Map<String, dynamic>.from(
    await api.get('/pendaftaran/status') as Map,
  );
  final status = _Status(
    json['status_akun'] as String,
    json['kuartal'] as String?,
    (json['alasan'] as List).cast<String>(),
  );
  // Sesi tersimpan bisa usang, misalnya pendaftaran diterima lewat HP lain.
  if (auth.user?.statusAkun != status.statusAkun) {
    await auth.aturStatusAkun(status.statusAkun);
  }
  return (periode, status);
}

/// Status untuk akun merchant atau driver yang ditolak atau belum mendaftar.
class StatusPendaftaranScreen extends StatelessWidget {
  const StatusPendaftaranScreen({super.key, required this.role});

  final String role;

  @override
  Widget build(BuildContext context) {
    final api = context.read<ApiClient>();
    final auth = context.watch<AuthState>();
    final status = auth.user?.statusAkun ?? 'aktif';
    final tema = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Status Pendaftaran'),
        actions: [
          IconButton(
            tooltip: 'Keluar',
            icon: const Icon(Icons.logout),
            onPressed: () => context.read<AuthState>().logout(),
          ),
        ],
      ),
      body: LatarPelampung(
        child: MuatData<(Periode, _Status)>(
          ambil: () => _ambilStatus(api, auth),
          isi: (context, data, muatUlang) {
            final (periode, server) = data;
            final (ikon, warnaIkon, judul) = switch (status) {
              'aktif' => (
                Icons.check_circle_rounded,
                tema.colorScheme.tertiary,
                'Akun sudah diterima.',
              ),
              'ditolak' => (
                Icons.cancel_rounded,
                tema.colorScheme.error,
                'Pendaftaran ditolak.',
              ),
              _ => (
                Icons.assignment_late_rounded,
                tema.colorScheme.secondary,
                'Akun belum mendaftar.',
              ),
            };
            final sudahKuartalIni =
                status == 'ditolak' &&
                server.kuartal != null &&
                server.kuartal == periode.kuartal;
            final bisaAjukan =
                status != 'aktif' &&
                ((periode.buka && !sudahKuartalIni) || kDebugMode);

            return [
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 12,
                    children: [
                      Center(child: Icon(ikon, size: 64, color: warnaIkon)),
                      Text(
                        judul,
                        style: tema.textTheme.headlineSmall,
                        textAlign: TextAlign.center,
                      ),
                      if (status == 'aktif')
                        FilledButton(
                          onPressed: () => context.go('/$role'),
                          child: const Text('Ke beranda'),
                        )
                      else ...[
                        if (status == 'ditolak') ...[
                          if (server.kuartal case final kuartal?)
                            Text(
                              'Pengajuan $kuartal ditolak karena:',
                              style: tema.textTheme.labelLarge,
                            ),
                          for (final alasan in server.alasan)
                            KotakPesan(
                              jenis: JenisLencana.galat,
                              isi: Text('- $alasan'),
                            ),
                          const Text(
                            'Pendaftaran bisa diajukan lagi di kuartal berikutnya.',
                          ),
                        ],
                        KotakPesan(
                          jenis: periode.buka && !sudahKuartalIni
                              ? JenisLencana.sukses
                              : JenisLencana.peringatan,
                          isi: Text(
                            periode.buka && !sudahKuartalIni
                                ? 'Pendaftaran sedang dibuka.'
                                : 'Pendaftaran dibuka lagi '
                                      '${tanggalPanjang(periode.bukaBerikutnya)}.',
                          ),
                        ),
                        if (bisaAjukan)
                          FilledButton(
                            onPressed: () async {
                              await bukaFormMitra(
                                context,
                                role,
                                periodeAwal: periode,
                              );
                              await muatUlang(); // alasan pengajuan yang baru dikirim
                            },
                            child: const Text('Buka halaman pendaftaran'),
                          ),
                      ],
                    ],
                  ),
                ),
              ),
            ];
          },
        ),
      ),
    );
  }
}

enum _Jenis { teks, tanggal, jam }

class _Isian {
  const _Isian(
    this.kunci,
    this.label,
    this.ikon, {
    this.jenis = _Jenis.teks,
    this.wajib = true,
    this.bantuan,
    this.petunjuk,
    this.papanKetik,
    this.kapital = TextCapitalization.none,
  });

  final String kunci;
  final String label;
  final IconData ikon;
  final _Jenis jenis;
  final bool wajib;
  final String? bantuan;
  final String? petunjuk;
  final TextInputType? papanKetik;
  final TextCapitalization kapital;
}

// Kunci mengikuti seed_pendaftaran di database/seed.py.
const _noHp = _Isian(
  'no_hp',
  'Nomor HP',
  Icons.phone_rounded,
  bantuan: 'Contoh: 081234567890',
  petunjuk: '08xxxxxxxxxx',
  papanKetik: TextInputType.phone,
);

const _dataDiri = [
  _Isian(
    'tanggal_lahir',
    'Tanggal lahir',
    Icons.cake_rounded,
    jenis: _Jenis.tanggal,
    bantuan: 'Syarat usia minimal 17 tahun',
  ),
  _noHp,
];

const _kendaraan = [
  _Isian(
    'no_sim',
    'Nomor SIM C',
    Icons.badge_rounded,
    bantuan: '12 sampai 16 angka',
    petunjuk: '123456789012',
    papanKetik: TextInputType.number,
  ),
  _Isian(
    'sim_berlaku_sampai',
    'SIM berlaku sampai',
    Icons.event_rounded,
    jenis: _Jenis.tanggal,
    bantuan: 'Pastikan SIM masih aktif saat mendaftar',
  ),
  _Isian(
    'plat_nomor',
    'Plat nomor',
    Icons.two_wheeler_rounded,
    bantuan: 'Contoh: B 1234 KJA',
    petunjuk: 'B 1234 KJA',
    kapital: TextCapitalization.characters,
  ),
  _Isian(
    'stnk_berlaku_sampai',
    'STNK berlaku sampai',
    Icons.event_rounded,
    jenis: _Jenis.tanggal,
    bantuan: 'Pastikan STNK masih aktif saat mendaftar',
  ),
  _Isian(
    'tahun_motor',
    'Tahun motor',
    Icons.calendar_month_rounded,
    bantuan: 'Usia motor maksimal 15 tahun',
    petunjuk: 'Contoh: 2022',
    papanKetik: TextInputType.number,
  ),
];

const _usaha = [
  _Isian(
    'nama_usaha',
    'Nama usaha',
    Icons.storefront_rounded,
    petunjuk: 'Contoh: Warung Bu Sari',
    kapital: TextCapitalization.words,
  ),
  _Isian(
    'nib',
    'NIB (opsional)',
    Icons.badge_rounded,
    wajib: false,
    bantuan: '13 angka, boleh dikosongkan jika belum ada',
    petunjuk: '1234567890123',
    papanKetik: TextInputType.number,
  ),
  _noHp,
];

const _alamat = _Isian(
  'alamat',
  'Alamat lengkap toko',
  Icons.home_work_rounded,
  bantuan: 'Terisi otomatis dari peta, boleh dilengkapi nomor/patokan',
  petunjuk: 'Jalan, nomor, kelurahan',
  kapital: TextCapitalization.words,
);

const _jamBuka = _Isian(
  'jam_buka',
  'Jam buka',
  Icons.schedule_rounded,
  jenis: _Jenis.jam,
);
const _jamTutup = _Isian(
  'jam_tutup',
  'Jam tutup',
  Icons.schedule_rounded,
  jenis: _Jenis.jam,
);

class FormMitraScreen extends StatefulWidget {
  const FormMitraScreen({
    super.key,
    required this.role,
    this.periodeAwal,
  });

  final String role;
  final Periode? periodeAwal;

  @override
  State<FormMitraScreen> createState() => _FormMitraScreenState();
}

class _FormMitraScreenState extends State<FormMitraScreen> {
  late final List<_Isian> _isian = widget.role == 'driver'
      ? [..._dataDiri, ..._kendaraan]
      : [..._usaha, _alamat, _jamBuka, _jamTutup];
  late final Map<String, TextEditingController> _teks = {
    for (final i in _isian) i.kunci: TextEditingController(),
  };
  // Kolom tanggal menampilkan "1 Januari 2027"; server menerima tanggal ISO.
  final _tanggal = <String, DateTime>{};
  final _formKey = GlobalKey<FormState>();
  final _nama = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();

  Periode? _periode;
  bool _modeUji = false;
  bool _pernahKirim = false;
  bool _setuju = false;
  bool _keamananPangan = false;
  String _jenis = 'makanan';
  Titik? _lokasi;
  bool _mengirim = false;
  String? _error;
  HasilPendaftaran? _hasil;
  Session? _sesiBaru;

  late final ApiClient _api;

  bool get _merchant => widget.role == 'merchant';

  @override
  void initState() {
    super.initState();
    _periode = widget.periodeAwal;
    _api = context.read<ApiClient>()..terputus.addListener(_sambungan);
    if (_periode == null) _muatPeriode();
  }

  // Periode belum termuat karena server terputus: muat lagi begitu tersambung.
  void _sambungan() {
    if (!_api.terputus.value && _periode == null) _muatPeriode();
  }

  @override
  void dispose() {
    _api.terputus.removeListener(_sambungan);
    for (final c in [..._teks.values, _nama, _email, _password]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _muatPeriode() async {
    setState(() => _error = null);
    try {
      final periode = await _ambilPeriode(context.read<ApiClient>());
      if (mounted) setState(() => _periode = periode);
    } catch (e) {
      if (mounted) setState(() => _error = pesanError(e));
    }
  }

  // Aturan dinilai server; aplikasi hanya menyusun isian.
  Map<String, Object?> _susunForm() {
    String isi(String kunci) => _teks[kunci]!.text.trim();
    return {
      for (final i in _isian)
        i.kunci: i.jenis == _Jenis.tanggal
            ? tanggalIso(_tanggal[i.kunci]!)
            : i.kunci == 'plat_nomor'
            ? isi(i.kunci).toUpperCase().replaceAll(RegExp(r'\s+'), ' ')
            : isi(i.kunci),
      if (!_merchant) 'tahun_motor': int.tryParse(isi('tahun_motor')),
      if (_merchant) ...{
        'jenis_usaha': _jenis,
        'lat': _lokasi?.lat,
        'lng': _lokasi?.lng,
        'pernyataan_keamanan_pangan': _keamananPangan,
      },
      'setuju_sk': _setuju,
    };
  }

  DateTime _hariIni() {
    final kini = DateTime.now();
    return DateTime(kini.year, kini.month, kini.day);
  }

  int _hitungUsia(DateTime lahir) {
    final kini = _hariIni();
    var usia = kini.year - lahir.year;
    if (kini.month < lahir.month ||
        (kini.month == lahir.month && kini.day < lahir.day)) {
      usia--;
    }
    return usia;
  }

  /// Peringatan kelayakan non-pemblokir: dokumen kedaluwarsa tetap bisa
  /// dikirim bila pengguna mengonfirmasi, namun pengguna diberi tahu lebih dulu
  /// agar tidak kehilangan jatah 1 pengajuan per kuartal secara tidak sengaja.
  List<String> _peringatanKelayakan() {
    if (_merchant) return const [];
    final peringatan = <String>[];
    final hariIni = _hariIni();
    final lahir = _tanggal['tanggal_lahir'];
    if (lahir != null && _hitungUsia(lahir) < 17) {
      peringatan.add('Usia kurang dari 17 tahun (syarat minimal SIM C).');
    }
    final sim = _tanggal['sim_berlaku_sampai'];
    if (sim != null && sim.isBefore(hariIni)) {
      peringatan.add('Masa berlaku SIM C sudah lewat.');
    }
    final stnk = _tanggal['stnk_berlaku_sampai'];
    if (stnk != null && stnk.isBefore(hariIni)) {
      peringatan.add('Masa berlaku STNK sudah lewat.');
    }
    final tahun = int.tryParse(_teks['tahun_motor']!.text.trim());
    if (tahun != null && tahun <= hariIni.year && hariIni.year - tahun > 15) {
      peringatan.add('Usia motor lebih dari 15 tahun melebihi batas ketentuan.');
    }
    return peringatan;
  }

  String? _validasiKolom(_Isian i, String? value) {
    final isi = (value ?? '').trim();
    if (isi.isEmpty) return i.wajib ? '${i.label} wajib diisi.' : null;
    switch (i.kunci) {
      case 'no_hp':
        return aturanHp(isi);
      case 'no_sim':
        return aturanSim(isi);
      case 'plat_nomor':
        return aturanPlat(isi);
      case 'nib':
        return aturanNib(isi);
      case 'tahun_motor':
        final tahun = int.tryParse(isi);
        final maks = DateTime.now().year;
        if (tahun == null || tahun < 1980 || tahun > maks) {
          return 'Isi tahun antara 1980–$maks.';
        }
        return null;
      case 'jam_buka':
      case 'jam_tutup':
        final buka = _teks['jam_buka']!.text.trim();
        final tutup = _teks['jam_tutup']!.text.trim();
        if (buka.isNotEmpty && tutup.isNotEmpty && buka == tutup) {
          return 'Jam buka dan tutup tidak boleh sama.';
        }
        return null;
      default:
        return null;
    }
  }

  List<(String, String)> _ringkasanKirim(bool baru) {
    String teks(String k) => _teks[k]!.text.trim();
    return [
      if (baru) ('Nama', _nama.text.trim()),
      if (baru) ('Email', _email.text.trim().toLowerCase()),
      if (_merchant) ...[
        ('Nama usaha', teks('nama_usaha')),
        ('Jenis usaha', _jenis),
        ('Nomor HP', teks('no_hp')),
        ('Alamat toko', teks('alamat')),
        ('Jam operasional', '${teks('jam_buka')} – ${teks('jam_tutup')}'),
      ] else ...[
        ('Tanggal lahir', teks('tanggal_lahir')),
        ('Nomor HP', teks('no_hp')),
        ('Nomor SIM C', teks('no_sim')),
        ('Plat nomor', teks('plat_nomor').toUpperCase()),
        ('Tahun motor', teks('tahun_motor')),
      ],
    ];
  }

  // Ditolak berarti menunggu kuartal berikutnya, jadi isian yang belum lengkap
  // ditahan di sini dan pengiriman dikonfirmasi lebih dulu.
  Future<void> _periksaLaluKirim() async {
    if (!_pernahKirim) setState(() => _pernahKirim = true);
    final lengkap = _formKey.currentState!.validate();
    final kurang = !lengkap
        ? 'Periksa kembali isian yang ditandai merah.'
        : _merchant && _lokasi == null
        ? 'Pilih titik lokasi toko di peta terlebih dahulu.'
        : _merchant && !_keamananPangan
        ? 'Centang pernyataan keamanan pangan.'
        : !_setuju
        ? 'Centang persetujuan syarat dan ketentuan.'
        : null;
    setState(() => _error = kurang);
    if (kurang != null) return;

    final baru = context.read<AuthState>().status != AuthStatus.loggedIn;
    final ringkasan = _ringkasanKirim(baru);
    final peringatan = _peringatanKelayakan();

    final yakin = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Kirim pendaftaran?'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              const Text(
                'Data dinilai otomatis dan hanya bisa dikirim sekali per kuartal. '
                'Periksa ringkasan berikut sebelum mengirim:',
              ),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 6,
                  children: [
                    for (final (k, v) in ringkasan)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 112,
                            child: Text(
                              k,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                          Expanded(
                            child: Text(
                              v,
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
              if (peringatan.isNotEmpty)
                KotakPesan(
                  jenis: JenisLencana.peringatan,
                  isi: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 4,
                    children: [
                      const Text(
                        'Perhatian: jika tetap dikirim, pendaftaran kemungkinan '
                        'ditolak untuk kuartal ini:',
                      ),
                      for (final p in peringatan) Text('• $p'),
                    ],
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Periksa lagi'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Kirim'),
          ),
        ],
      ),
    );
    if (yakin == true && mounted) await _kirim();
  }

  Future<void> _kirim() async {
    final auth = context.read<AuthState>();
    setState(() {
      _mengirim = true;
      _error = null;
    });
    try {
      if (auth.status == AuthStatus.loggedIn) {
        final hasil = await auth.repository.kirimPendaftaran(_susunForm());
        await auth.aturStatusAkun(hasil.diterima ? 'aktif' : 'ditolak');
        if (mounted) setState(() => _hasil = hasil);
      } else {
        final (sesi, hasil) = await auth.repository.daftarMitra(
          nama: _nama.text,
          email: _email.text,
          password: _password.text,
          role: widget.role,
          form: _susunForm(),
        );
        if (mounted) {
          setState(() {
            _sesiBaru = sesi;
            _hasil = hasil;
          });
        }
      }
    } catch (e) {
      if (mounted) setState(() => _error = pesanError(e));
    } finally {
      if (mounted) setState(() => _mengirim = false);
    }
  }

  Future<void> _selesai() async {
    final auth = context.read<AuthState>();
    final sesi = _sesiBaru;
    Navigator.of(context).pop();
    // Setelah masuk, router mengarahkan ke beranda atau halaman status.
    if (sesi != null) await auth.pakaiSesi(sesi);
  }

  Future<void> _pilihTanggal(_Isian i) async {
    final kini = DateTime.now();
    final lahir = i.kunci == 'tanggal_lahir';
    // Rentang sengaja longgar: dokumen kedaluwarsa tetap bisa diisi apa adanya
    // dan server yang menilainya.
    final dipilih = await showDatePicker(
      context: context,
      helpText: i.label,
      initialDate: _tanggal[i.kunci] ?? (lahir ? DateTime(2000) : kini),
      firstDate: DateTime(lahir ? 1940 : kini.year - 10),
      lastDate: lahir ? kini : DateTime(kini.year + 15, 12, 31),
      initialDatePickerMode: lahir ? DatePickerMode.year : DatePickerMode.day,
    );
    if (dipilih == null || !mounted) return;
    setState(() {
      _tanggal[i.kunci] = dipilih;
      _teks[i.kunci]!.text = tanggalPanjang(dipilih);
    });
  }

  Future<void> _pilihJam(_Isian i) async {
    final lama = _teks[i.kunci]!.text.split(':');
    final dipilih = await showTimePicker(
      context: context,
      helpText: i.label,
      initialTime: lama.length == 2
          ? TimeOfDay(hour: int.parse(lama[0]), minute: int.parse(lama[1]))
          : TimeOfDay(hour: i.kunci == 'jam_buka' ? 8 : 21, minute: 0),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (dipilih == null || !mounted) return;
    // Server menerima HH:MM 24 jam.
    setState(() {
      _teks[i.kunci]!.text = [
        dipilih.hour,
        dipilih.minute,
      ].map((n) => n.toString().padLeft(2, '0')).join(':');
    });
  }

  Future<void> _pilihLokasiToko() async {
    final titik = await pilihLokasi(context);
    if (titik == null || !mounted) return;
    setState(() {
      _lokasi = titik;
      if (_teks['alamat']!.text.trim().isEmpty) {
        _teks['alamat']!.text = titik.nama;
      }
      _error = null;
    });
  }

  void _tampilSyarat() {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          'Syarat & Ketentuan ${_merchant ? 'Merchant' : 'Driver'}',
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              const Text(
                '1. Data yang diisi harus benar dan sesuai dokumen asli.',
              ),
              const Text(
                '2. Pendaftaran dinilai otomatis oleh sistem dan hanya dapat '
                'diajukan 1 kali per kuartal.',
              ),
              if (_merchant) ...[
                const Text(
                  '3. Makanan dan minuman surplus yang dijual wajib layak '
                  'konsumsi, higienis, dan sesuai batas waktu pengambilan.',
                ),
                const Text(
                  '4. Titik toko yang dipilih menjadi acuan jarak dan ongkir; '
                  'perpindahan lokasi dibatasi maksimal 1 kali per 180 hari.',
                ),
              ] else ...[
                const Text(
                  '3. Driver wajib berusia minimal 17 tahun dengan SIM C dan '
                  'STNK yang masih berlaku serta motor maksimal usia 15 tahun.',
                ),
                const Text(
                  '4. Driver menjaga kualitas pesanan selama pengantaran dan '
                  'memverifikasi kode pengambilan di lokasi merchant.',
                ),
              ],
            ],
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Mengerti'),
          ),
        ],
      ),
    );
  }

  Widget _kolom(_Isian i, {bool ringkas = false}) {
    final pilih = i.jenis != _Jenis.teks;
    String? bantuan = i.bantuan;
    if (i.kunci == 'tanggal_lahir' && _tanggal['tanggal_lahir'] != null) {
      final usia = _hitungUsia(_tanggal['tanggal_lahir']!);
      bantuan = 'Usia terhitung: $usia tahun';
    }
    return TextFormField(
      key: Key(i.kunci),
      controller: _teks[i.kunci],
      readOnly: pilih,
      onTap: !pilih
          ? null
          : () => i.jenis == _Jenis.tanggal ? _pilihTanggal(i) : _pilihJam(i),
      onChanged: i.kunci == 'tahun_motor' ? (_) => setState(() {}) : null,
      keyboardType: i.papanKetik,
      textCapitalization: i.kapital,
      textInputAction: TextInputAction.next,
      validator: (value) => _validasiKolom(i, value),
      decoration: InputDecoration(
        labelText: i.label,
        hintText: i.petunjuk,
        helperText: bantuan,
        helperMaxLines: 2,
        prefixIcon: ringkas ? null : Icon(i.ikon),
        suffixIcon: pilih
            ? Icon(
                i.jenis == _Jenis.jam
                    ? Icons.schedule_rounded
                    : Icons.calendar_today_rounded,
                size: 20,
              )
            : null,
      ),
    );
  }

  List<Widget> _akun() => [
    TextFormField(
      key: const Key('nama'),
      controller: _nama,
      textCapitalization: TextCapitalization.words,
      textInputAction: TextInputAction.next,
      autofillHints: const [AutofillHints.name],
      decoration: const InputDecoration(
        labelText: 'Nama lengkap',
        hintText: 'Contoh: Siti Rahayu',
        prefixIcon: Icon(Icons.person_rounded),
      ),
      validator: (value) =>
          (value ?? '').trim().isEmpty ? 'Nama wajib diisi.' : null,
    ),
    TextFormField(
      key: const Key('email'),
      controller: _email,
      keyboardType: TextInputType.emailAddress,
      textInputAction: TextInputAction.next,
      autocorrect: false,
      autofillHints: const [AutofillHints.email],
      decoration: const InputDecoration(
        labelText: 'Email',
        hintText: 'nama@email.com',
        prefixIcon: Icon(Icons.mail_rounded),
      ),
      validator: aturanEmail,
    ),
    KolomPassword(
      key: const Key('password'),
      controller: _password,
      textInputAction: TextInputAction.next,
    ),
  ];

  Widget _centang(
    String teks,
    bool nilai,
    void Function(bool) ubah, {
    String? subjudul,
    Key? key,
  }) => CheckboxListTile(
    key: key,
    value: nilai,
    title: Text(teks),
    subtitle: subjudul == null ? null : Text(subjudul),
    contentPadding: EdgeInsets.zero,
    controlAffinity: ListTileControlAffinity.leading,
    onChanged: (v) => setState(() {
      ubah(v ?? false);
      _error = null;
    }),
  );

  List<Widget> _isiForm(bool baru, Periode? periode) {
    final tema = Theme.of(context);
    final peringatan = _peringatanKelayakan();
    final kuartal = periode?.kuartal;
    final langkahAkun = baru ? 1 : 0;

    return [
      KepalaDaftar(
        gambar: widget.role,
        lencana: kuartal == null
            ? null
            : Lencana(
                'Periode $kuartal',
                jenis: JenisLencana.brand,
                ikon: Icons.event_available_rounded,
              ),
        judul: _merchant ? 'Daftarkan usaha Anda' : 'Gabung jadi driver',
        isi: 'Dinilai otomatis, sekali per kuartal. Isi sesuai dokumen asli.',
      ),
      if (baru)
        AutofillGroup(
          child: KartuBagian(
            judul: '1. Informasi akun',
            ikon: Icons.person_outline_rounded,
            keterangan: 'Digunakan untuk masuk ke aplikasi FoodRescue.',
            isi: _akun(),
          ),
        ),
      if (_merchant) ...[
        KartuBagian(
          judul: '${langkahAkun + 1}. Data usaha',
          ikon: Icons.storefront_outlined,
          isi: [
            _kolom(_usaha.first),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                Text(
                  'Jenis usaha',
                  style: tema.textTheme.bodyMedium?.copyWith(
                    color: tema.colorScheme.onSurfaceVariant,
                  ),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final (nilai, label) in const [
                      ('makanan', 'Makanan'),
                      ('minuman', 'Minuman'),
                      ('makanan dan minuman', 'Makanan dan minuman'),
                    ])
                      ChoiceChip(
                        label: Text(label),
                        selected: _jenis == nilai,
                        onSelected: (_) => setState(() => _jenis = nilai),
                      ),
                  ],
                ),
              ],
            ),
            for (final i in _usaha.skip(1)) _kolom(i),
          ],
        ),
        KartuBagian(
          judul: '${langkahAkun + 2}. Lokasi & jam operasional',
          ikon: Icons.place_outlined,
          isi: [
            Material(
              color: tema.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: const Key('pilih_lokasi'),
                onTap: _pilihLokasiToko,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Icon(
                        _lokasi == null
                            ? Icons.add_location_alt_rounded
                            : Icons.where_to_vote_rounded,
                        color: _lokasi == null
                            ? tema.colorScheme.primary
                            : tema.colorScheme.tertiary,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 2,
                          children: [
                            Text(
                              _lokasi?.nama ?? 'Pilih titik lokasi toko di peta',
                              style: tema.textTheme.labelLarge,
                            ),
                            Text(
                              _lokasi == null
                                  ? 'Wajib diisi untuk menghitung jarak & ongkir'
                                  : '${_lokasi!.lat.toStringAsFixed(5)}, '
                                        '${_lokasi!.lng.toStringAsFixed(5)} · '
                                        'Ketuk untuk ubah',
                              style: tema.textTheme.bodySmall?.copyWith(
                                color: tema.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right_rounded),
                    ],
                  ),
                ),
              ),
            ),
            _kolom(_alamat),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: _kolom(_jamBuka, ringkas: true)),
                const SizedBox(width: 12),
                Expanded(child: _kolom(_jamTutup, ringkas: true)),
              ],
            ),
          ],
        ),
      ] else ...[
        KartuBagian(
          judul: '${langkahAkun + 1}. Data diri',
          ikon: Icons.badge_outlined,
          isi: [for (final i in _dataDiri) _kolom(i)],
        ),
        KartuBagian(
          judul: '${langkahAkun + 2}. SIM & kendaraan',
          ikon: Icons.two_wheeler_rounded,
          isi: [
            for (final i in _kendaraan) _kolom(i),
            if (peringatan.isNotEmpty)
              KotakPesan(
                jenis: JenisLencana.peringatan,
                isi: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 3,
                  children: [
                    for (final p in peringatan) Text('• $p'),
                  ],
                ),
              ),
          ],
        ),
      ],
      KartuBagian(
        judul: '${langkahAkun + 3}. Pernyataan & persetujuan',
        ikon: Icons.verified_user_outlined,
        isi: [
          if (_merchant)
            _centang(
              'Saya menjamin keamanan pangan',
              _keamananPangan,
              (v) => _keamananPangan = v,
              key: const Key('keamanan_pangan'),
              subjudul: 'Makanan/minuman layak konsumsi & dikemas higienis.',
            ),
          _centang(
            'Saya setuju syarat dan ketentuan',
            _setuju,
            (v) => _setuju = v,
            key: const Key('setuju_sk'),
            subjudul: 'Data sesuai dokumen asli; 1 pengajuan per kuartal.',
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _tampilSyarat,
              icon: const Icon(Icons.description_outlined, size: 18),
              label: const Text('Baca ringkasan syarat & ketentuan'),
            ),
          ),
        ],
      ),
      if (_error case final pesan?)
        KotakPesan(jenis: JenisLencana.galat, isi: TeksError(pesan)),
      FilledButton(
        key: const Key('kirim_pendaftaran'),
        onPressed: _mengirim ? null : _periksaLaluKirim,
        child: Text(_mengirim ? 'Mengirim...' : 'Kirim pendaftaran'),
      ),
    ];
  }

  List<Widget> _isiHasil(HasilPendaftaran hasil, Periode? periode) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final pesanSukses = _merchant
        ? 'Akun merchant Anda aktif. Anda bisa langsung mengatur menu, '
              'mencatat produksi harian, dan membuat listing surplus.'
        : 'Akun driver Anda aktif. Anda bisa langsung online dan mulai '
              'menerima tawaran pengantaran.';

    return [
      Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 14,
            children: [
              Icon(
                hasil.diterima
                    ? Icons.check_circle_rounded
                    : Icons.cancel_rounded,
                size: 80,
                color: hasil.diterima ? skema.tertiary : skema.error,
              ),
              Text(
                hasil.diterima
                    ? 'Pendaftaran diterima.'
                    : 'Pendaftaran ditolak.',
                style: tema.textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              if (hasil.diterima)
                Text(pesanSukses, textAlign: TextAlign.center)
              else ...[
                for (final alasan in hasil.alasan)
                  KotakPesan(
                    jenis: JenisLencana.galat,
                    isi: Text(alasan),
                  ),
                Text(
                  periode == null
                      ? 'Pendaftaran bisa diajukan lagi di kuartal berikutnya.'
                      : 'Pendaftaran bisa diajukan lagi mulai '
                            '${tanggalPanjang(periode.bukaBerikutnya)}.',
                  textAlign: TextAlign.center,
                ),
              ],
              const SizedBox(height: 4),
              FilledButton(
                onPressed: _selesai,
                child: Text(hasil.diterima ? 'Mulai sekarang' : 'Lanjut'),
              ),
            ],
          ),
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final hasil = _hasil;
    final periode = _periode;
    final baru = context.watch<AuthState>().status != AuthStatus.loggedIn;
    final validasi = _pernahKirim
        ? AutovalidateMode.onUserInteraction
        : AutovalidateMode.onUnfocus;

    final List<Widget> isi;
    if (hasil != null) {
      isi = _isiHasil(hasil, periode);
    } else if (periode == null || (!periode.buka && !_modeUji)) {
      isi = [
        if (_error case final pesan?)
          KotakPesan(
            jenis: JenisLencana.galat,
            isi: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                Text(pesan),
                TextButton(
                  onPressed: _muatPeriode,
                  child: const Text('Muat ulang'),
                ),
              ],
            ),
          )
        else if (periode == null)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 48),
            child: Center(child: CircularProgressIndicator()),
          )
        else ...[
          KepalaDaftar(
            gambar: widget.role,
            lencana: const Lencana(
              'Periode tutup',
              jenis: JenisLencana.peringatan,
              ikon: Icons.event_busy_rounded,
            ),
            judul: 'Pendaftaran sedang ditutup',
            isi: 'Dibuka lagi ${tanggalPanjang(periode.bukaBerikutnya)} '
                '(1–14 Januari, April, Juli, dan Oktober).',
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Kembali'),
          ),
        ],
        if (kDebugMode && periode != null)
          OutlinedButton(
            onPressed: () => setState(() => _modeUji = true),
            child: const Text('Lihat form (khusus uji coba)'),
          ),
      ];
    } else {
      isi = _isiForm(baru, periode);
    }

    return Scaffold(
      appBar: AppBar(
        title: Text('Daftar ${_merchant ? 'Merchant' : 'Driver'}'),
      ),
      body: LatarPelampung(
        // Column, bukan ListView: isian yang tergulir keluar layar tetap diperiksa.
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Form(
                key: _formKey,
                autovalidateMode: validasi,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 18,
                  children: isi,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
