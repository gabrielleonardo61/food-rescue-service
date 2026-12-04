import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/lokasi.dart';
import '../pendaftaran/periode.dart';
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

/// Status untuk akun merchant atau driver yang ditolak atau belum mendaftar.
class StatusPendaftaranScreen extends StatelessWidget {
  const StatusPendaftaranScreen({super.key, required this.role});

  final String role;

  @override
  Widget build(BuildContext context) {
    final periode = periodePendaftaran(DateTime.now());

    return Scaffold(
      appBar: AppBar(title: const Text('Status Pendaftaran')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Status asli menunggu server.'),
          const SizedBox(height: 12),
          const Text(
            'Akun yang ditolak baru bisa mendaftar lagi di kuartal berikutnya.',
          ),
          Text(
            periode.buka
                ? 'Pendaftaran sedang dibuka.'
                : 'Dibuka lagi ${tanggalIso(periode.bukaBerikutnya)}.',
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => bukaFormMitra(context, role),
            child: const Text('Buka halaman pendaftaran'),
          ),
        ],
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

  bool _modeContoh = false;
  bool _setuju = false;
  bool _keamananPangan = false;
  String _jenis = 'makanan';
  Titik? _lokasi;
  List<String>? _alasan;

  bool get _merchant => widget.role == 'merchant';

  @override
  void dispose() {
    for (final c in _teks.values) {
      c.dispose();
    }
    super.dispose();
  }

  // Hanya cek kelengkapan. Penilaian asli dilakukan server.
  void _kirim() {
    setState(() {
      _alasan = [
        for (final i in _isian)
          if (i.wajib && _teks[i.kunci]!.text.trim().isEmpty)
            '${i.label} belum diisi',
        if (_merchant && _lokasi == null) 'Lokasi toko di peta belum dipilih',
        if (_merchant && !_keamananPangan)
          'Pernyataan keamanan pangan belum disetujui',
        if (!_setuju) 'Syarat dan ketentuan belum disetujui',
      ];
    });
  }

  @override
  Widget build(BuildContext context) {
    final periode = periodePendaftaran(DateTime.now());
    final alasan = _alasan;

    if (!periode.buka && !_modeContoh) {
      return Scaffold(
        appBar: AppBar(title: Text('Daftar ${widget.role}')),
        body: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(
              'Pendaftaran sedang ditutup. Dibuka berikutnya '
              '${tanggalIso(periode.bukaBerikutnya)}.',
            ),
            const SizedBox(height: 16),
            if (kDebugMode)
              OutlinedButton(
                onPressed: () => setState(() => _modeContoh = true),
                child: const Text('Lihat form (khusus uji coba)'),
              ),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text('Daftar ${widget.role}')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Form contoh, belum dikirim ke server.'),
            for (final i in _isian)
              TextField(
                controller: _teks[i.kunci],
                decoration: InputDecoration(labelText: i.label),
              ),
            if (_merchant) ...[
              DropdownButtonFormField<String>(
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
            FilledButton(onPressed: _kirim, child: const Text('Kirim')),
            if (alasan != null) ...[
              const SizedBox(height: 12),
              Text(
                alasan.isEmpty
                    ? 'Isian lengkap (contoh). Hasil asli dinilai server.'
                    : 'Ditolak:\n- ${alasan.join('\n- ')}',
              ),
            ],
          ],
        ),
      ),
    );
  }
}
