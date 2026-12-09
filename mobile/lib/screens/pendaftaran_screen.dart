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
import '../widgets/muat_data.dart';
import '../widgets/peta.dart';

/// Pilih daftar sebagai merchant atau driver.
class PilihMitraScreen extends StatelessWidget {
  const PilihMitraScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Daftar Mitra')),
      body: ListView(
        children: [
          for (final role in ['merchant', 'driver'])
            ListTile(
              title: Text('Daftar sebagai $role'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => bukaFormMitra(context, role),
            ),
        ],
      ),
    );
  }
}

Future<void> bukaFormMitra(BuildContext context, String role) => Navigator.of(
  context,
).push<void>(MaterialPageRoute(builder: (_) => FormMitraScreen(role: role)));

Future<Periode> _ambilPeriode(ApiClient api) async => Periode.fromJson(
  Map<String, dynamic>.from(await api.get('/pendaftaran/periode') as Map),
);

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
      body: MuatData<(Periode, _Status)>(
        ambil: () => _ambilStatus(api, auth),
        isi: (context, data, muatUlang) {
          final (periode, server) = data;
          return [
            Text(
              switch (status) {
                'aktif' => 'Akun sudah diterima.',
                'ditolak' => 'Pendaftaran ditolak.',
                _ => 'Akun belum mendaftar.',
              },
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            if (status == 'aktif')
              FilledButton(
                onPressed: () => context.go('/$role'),
                child: const Text('Ke beranda'),
              )
            else ...[
              if (status == 'ditolak') ...[
                if (server.kuartal case final kuartal?)
                  Text('Pengajuan $kuartal ditolak karena:'),
                for (final alasan in server.alasan) Text('- $alasan'),
                const SizedBox(height: 8),
                const Text(
                  'Pendaftaran bisa diajukan lagi di kuartal berikutnya.',
                ),
              ],
              Text(
                periode.buka
                    ? 'Pendaftaran sedang dibuka.'
                    : 'Pendaftaran dibuka lagi '
                          '${tanggalIso(periode.bukaBerikutnya)}.',
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () async {
                  await bukaFormMitra(context, role);
                  await muatUlang(); // alasan pengajuan yang baru dikirim
                },
                child: const Text('Buka halaman pendaftaran'),
              ),
            ],
          ];
        },
      ),
    );
  }
}

class _Isian {
  const _Isian(this.kunci, this.label, {this.wajib = true});

  final String kunci;
  final String label;
  final bool wajib;
}

// Kunci mengikuti seed_pendaftaran di database/seed.py.
const _isianDriver = [
  _Isian('tanggal_lahir', 'Tanggal lahir (YYYY-MM-DD)'),
  _Isian('no_hp', 'Nomor HP'),
  _Isian('no_sim', 'Nomor SIM C'),
  _Isian('sim_berlaku_sampai', 'SIM berlaku sampai (YYYY-MM-DD)'),
  _Isian('plat_nomor', 'Plat nomor'),
  _Isian('stnk_berlaku_sampai', 'STNK berlaku sampai (YYYY-MM-DD)'),
  _Isian('tahun_motor', 'Tahun motor'),
];

const _isianMerchant = [
  _Isian('nama_usaha', 'Nama usaha'),
  _Isian('alamat', 'Alamat toko'),
  _Isian('jam_buka', 'Jam buka (HH:MM)'),
  _Isian('jam_tutup', 'Jam tutup (HH:MM)'),
  _Isian('nib', 'NIB (opsional)', wajib: false),
  _Isian('no_hp', 'Nomor HP'),
];

class FormMitraScreen extends StatefulWidget {
  const FormMitraScreen({super.key, required this.role});

  final String role;

  @override
  State<FormMitraScreen> createState() => _FormMitraScreenState();
}

class _FormMitraScreenState extends State<FormMitraScreen> {
  late final List<_Isian> _isian = widget.role == 'driver'
      ? _isianDriver
      : _isianMerchant;
  late final Map<String, TextEditingController> _teks = {
    for (final i in _isian) i.kunci: TextEditingController(),
  };
  final _nama = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();

  Periode? _periode;
  bool _modeUji = false;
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
    _api = context.read<ApiClient>()..terputus.addListener(_sambungan);
    _muatPeriode();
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

  // Penilaian dilakukan server; aplikasi hanya menyusun isian.
  Map<String, Object?> _susunForm() {
    String isi(String kunci) => _teks[kunci]!.text.trim();
    return {
      for (final i in _isian) i.kunci: isi(i.kunci),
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

  @override
  Widget build(BuildContext context) {
    final judul = AppBar(title: Text('Daftar ${widget.role}'));
    final hasil = _hasil;
    final periode = _periode;
    final baru = context.watch<AuthState>().status != AuthStatus.loggedIn;

    if (hasil != null) {
      return Scaffold(
        appBar: judul,
        body: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(
              hasil.diterima ? 'Pendaftaran diterima.' : 'Pendaftaran ditolak.',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            for (final alasan in hasil.alasan) Text('- $alasan'),
            const SizedBox(height: 16),
            FilledButton(onPressed: _selesai, child: const Text('Lanjut')),
          ],
        ),
      );
    }

    if (periode == null || (!periode.buka && !_modeUji)) {
      return Scaffold(
        appBar: judul,
        body: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            if (_error case final pesan?)
              Text(pesan)
            else if (periode == null)
              const Center(child: CircularProgressIndicator())
            else
              Text(
                'Pendaftaran sedang ditutup. Dibuka berikutnya '
                '${tanggalIso(periode.bukaBerikutnya)}.',
              ),
            const SizedBox(height: 16),
            if (kDebugMode && periode != null)
              OutlinedButton(
                onPressed: () => setState(() => _modeUji = true),
                child: const Text('Lihat form (khusus uji coba)'),
              ),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: judul,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (baru) ...[
              TextField(
                controller: _nama,
                decoration: const InputDecoration(labelText: 'Nama'),
              ),
              TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                decoration: const InputDecoration(labelText: 'Email'),
              ),
              TextField(
                controller: _password,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Password (minimal 8 karakter)',
                ),
              ),
            ],
            for (final i in _isian)
              TextField(
                controller: _teks[i.kunci],
                decoration: InputDecoration(labelText: i.label),
              ),
            if (_merchant) ...[
              DropdownButtonFormField<String>(
                style: Theme.of(context).textTheme.bodyLarge,
                initialValue: _jenis,
                decoration: const InputDecoration(labelText: 'Jenis usaha'),
                items: [
                  for (final j in ['makanan', 'minuman', 'makanan dan minuman'])
                    DropdownMenuItem(value: j, child: Text(j)),
                ],
                onChanged: (v) => _jenis = v ?? _jenis,
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () async {
                  final titik = await pilihLokasi(context);
                  if (titik != null && mounted) {
                    setState(() => _lokasi = titik);
                  }
                },
                icon: const Icon(Icons.place),
                label: Text(_lokasi?.nama ?? 'Pilih lokasi toko di peta'),
              ),
              CheckboxListTile(
                value: _keamananPangan,
                title: const Text('Saya menjamin keamanan pangan'),
                onChanged: (v) => setState(() => _keamananPangan = v ?? false),
              ),
            ],
            CheckboxListTile(
              value: _setuju,
              title: const Text('Saya setuju syarat dan ketentuan'),
              onChanged: (v) => setState(() => _setuju = v ?? false),
            ),
            if (_error case final pesan?)
              TeksError(
                pesan,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            FilledButton(
              onPressed: _mengirim ? null : _kirim,
              child: Text(_mengirim ? 'Mengirim...' : 'Kirim'),
            ),
          ],
        ),
      ),
    );
  }
}
