import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/api_client.dart';

String pesanError(Object error) => error is ApiException
    ? error.message
    : 'Data dari server tidak bisa dibaca.';

/// Memuat data dari server lalu menampilkannya dalam daftar yang bisa
/// ditarik untuk memuat ulang. [selang] mengaktifkan muat ulang berkala.
class MuatData<T> extends StatefulWidget {
  const MuatData({
    super.key,
    required this.ambil,
    required this.isi,
    this.selang,
  });

  final Future<T> Function() ambil;
  final List<Widget> Function(
    BuildContext context,
    T data,
    Future<void> Function() muatUlang,
  )
  isi;
  final Duration? selang;

  @override
  State<MuatData<T>> createState() => _MuatDataState<T>();
}

class _MuatDataState<T> extends State<MuatData<T>> {
  T? _data;
  bool _ada = false;
  String? _error;
  Timer? _berkala;
  int _urutan = 0;

  @override
  void initState() {
    super.initState();
    _muat();
    final selang = widget.selang;
    if (selang != null) _berkala = Timer.periodic(selang, (_) => _muat());
  }

  @override
  void dispose() {
    _berkala?.cancel();
    super.dispose();
  }

  Future<void> _muat() async {
    final ini = ++_urutan;
    try {
      final data = await widget.ambil();
      // Balasan lama diabaikan kalau sudah ada permintaan yang lebih baru.
      if (!mounted || ini != _urutan) return;
      setState(() {
        _data = data;
        _ada = true;
        _error = null;
      });
    } catch (e) {
      debugPrint('Gagal memuat: $e');
      if (!mounted || ini != _urutan) return;
      setState(() => _error = pesanError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_ada && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return RefreshIndicator(
      onRefresh: _muat,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          if (_error case final pesan?) ...[
            Text(
              pesan,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            TextButton(onPressed: _muat, child: const Text('Coba Lagi')),
          ],
          if (_ada) ...widget.isi(context, _data as T, _muat),
        ],
      ),
    );
  }
}

/// Menjalankan aksi ke server dan menampilkan hasilnya. True jika berhasil.
Future<bool> jalankanAksi(
  BuildContext context,
  Future<void> Function() aksi, {
  String? sukses,
}) async {
  final pesan = ScaffoldMessenger.of(context);
  try {
    await aksi();
    if (sukses != null) pesan.showSnackBar(SnackBar(content: Text(sukses)));
    return true;
  } catch (e) {
    debugPrint('Aksi gagal: $e');
    pesan.showSnackBar(SnackBar(content: Text(pesanError(e))));
    return false;
  }
}

/// Tombol yang tidak bisa ditekan dua kali selama aksinya berjalan.
class TombolAksi extends StatefulWidget {
  const TombolAksi({
    super.key,
    required this.label,
    required this.aksi,
    this.utama = true,
  });

  final String label;
  final Future<void> Function() aksi;
  final bool utama;

  @override
  State<TombolAksi> createState() => _TombolAksiState();
}

class _TombolAksiState extends State<TombolAksi> {
  bool _sibuk = false;

  Future<void> _tekan() async {
    setState(() => _sibuk = true);
    try {
      await widget.aksi();
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final teks = Text(widget.label);
    return widget.utama
        ? FilledButton(onPressed: _sibuk ? null : _tekan, child: teks)
        : TextButton(onPressed: _sibuk ? null : _tekan, child: teks);
  }
}
