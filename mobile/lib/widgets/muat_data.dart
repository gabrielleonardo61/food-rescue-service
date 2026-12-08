import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';

String pesanError(Object error) => error is ApiException
    ? error.message
    : 'Data dari server tidak bisa dibaca.';

/// Teks error. [pesanTerputus] hilang sendiri begitu server tersambung lagi, jadi
/// pengguna tahu aksinya bisa dikirim lagi.
class TeksError extends StatelessWidget {
  const TeksError(this.pesan, {super.key, this.style, this.textAlign});

  final String pesan;
  final TextStyle? style;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: context.read<ApiClient>().terputus,
    builder: (_, putus, _) => pesan == pesanTerputus && !putus
        ? const SizedBox.shrink()
        : Text(pesan, style: style, textAlign: textAlign),
  );
}

/// Memuat data dari server lalu menampilkannya dalam daftar yang bisa
/// ditarik untuk memuat ulang. [selang] mengaktifkan muat ulang berkala.
class MuatData<T> extends StatefulWidget {
  const MuatData({
    super.key,
    required this.ambil,
    required this.isi,
    this.selang,
    this.sembunyikanTerputus = false,
  });

  final Future<T> Function() ambil;
  final List<Widget> Function(
    BuildContext context,
    T data,
    Future<void> Function() muatUlang,
  )
  isi;
  final Duration? selang;

  /// True selama [isi] sudah menampilkan [pesanTerputus] sendiri, supaya
  /// pesannya tidak muncul dua kali.
  final bool sembunyikanTerputus;

  @override
  State<MuatData<T>> createState() => _MuatDataState<T>();
}

class _MuatDataState<T> extends State<MuatData<T>> {
  late final ApiClient _api;
  T? _data;
  bool _ada = false;
  String? _error;
  Timer? _berkala;
  int _urutan = 0;

  @override
  void initState() {
    super.initState();
    _api = context.read<ApiClient>()..terputus.addListener(_sambungan);
    _muat();
    final selang = widget.selang;
    if (selang != null) _berkala = Timer.periodic(selang, (_) => _muat());
  }

  @override
  void dispose() {
    _berkala?.cancel();
    _api.terputus.removeListener(_sambungan);
    super.dispose();
  }

  // Terputus: pesannya tampil di atas daftar. Tersambung lagi: muat ulang, supaya
  // hasil aksi yang tadi gagal dikirim juga terlihat.
  void _sambungan() => _api.terputus.value ? setState(() {}) : _muat();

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
    var error = _api.terputus.value ? pesanTerputus : _error;
    if (widget.sembunyikanTerputus && error == pesanTerputus) error = null;
    return RefreshIndicator(
      onRefresh: _muat,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          if (error case final pesan?)
            Text(
              pesan,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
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
