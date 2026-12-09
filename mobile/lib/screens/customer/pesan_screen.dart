import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/lokasi.dart';
import '../../customer/alamat.dart';
import '../../customer/beranda.dart';
import '../../widgets/muat_data.dart';
import '../../widgets/peta.dart';

const _ulangOngkir = 3; // percobaan ulang otomatis saat Google gagal
const _jedaUlangOngkir = Duration(seconds: 3);

class PesanScreen extends StatefulWidget {
  const PesanScreen({super.key, required this.listingId});

  final int listingId;

  @override
  State<PesanScreen> createState() => _PesanScreenState();
}

class _PesanScreenState extends State<PesanScreen> {
  int _jumlah = 1;
  String _metode = 'ambil';
  Titik? _lokasi;
  int? _ongkir; // untuk _lokasi; null selama dihitung atau gagal
  String? _errorOngkir;
  final _alamat = TextEditingController();
  List<AlamatTersimpan>? _tersimpan; // null selama belum termuat
  int? _alamatDipilih; // id alamat tersimpan untuk _lokasi; null = dari peta

  @override
  void dispose() {
    _alamat.dispose();
    super.dispose();
  }

  Future<void> _muatAlamat() async {
    try {
      final daftar = await ambilAlamat(context.read<ApiClient>());
      if (mounted) setState(() => _tersimpan = daftar);
    } catch (e) {
      // Tanpa daftar pun titik tetap bisa dipilih di peta; dicoba lagi saat
      // customer memilih Diantar lagi.
      debugPrint('Alamat tersimpan gagal dimuat: $e');
    }
  }

  /// Titik dari peta atau dari alamat tersimpan: ongkir dihitung lewat jalur yang
  /// sama, jadi alamat tersimpan pun memakai ongkir dari server.
  Future<void> _pilihTitik(Titik titik, {int? alamatId}) async {
    setState(() {
      _lokasi = titik;
      _alamat.text = titik.nama; // alamat titik; boleh diubah
      _alamatDipilih = alamatId;
    });
    await _muatOngkir();
  }

  Future<void> _simpanAlamat() async {
    final titik = _lokasi;
    if (titik == null) return;
    var nama = '';
    final simpan = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Simpan alamat ini'),
        content: TextField(
          autofocus: true,
          maxLength: 30,
          decoration: const InputDecoration(
            labelText: 'Nama alamat',
            hintText: 'Rumah, Kos, Kantor',
          ),
          onChanged: (isi) => nama = isi,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    if (simpan != true || !mounted) return;
    final api = context.read<ApiClient>();
    int? id;
    // Alamat yang disimpan = isi kolom alamat (bisa sudah ditambah nomor rumah).
    final berhasil = await jalankanAksi(
      context,
      () async => id = await simpanAlamat(
        api,
        nama.trim(),
        Titik(_alamat.text.trim(), titik.lat, titik.lng),
      ),
      sukses: 'Alamat disimpan.',
    );
    if (!mounted || !berhasil) return;
    setState(() => _alamatDipilih = id);
    await _muatAlamat();
  }

  Future<void> _hapusAlamat(AlamatTersimpan alamat) async {
    final api = context.read<ApiClient>();
    final berhasil = await jalankanAksi(
      context,
      () => hapusAlamat(api, alamat.id),
      sukses: 'Alamat ${alamat.nama} dihapus.',
    );
    if (!berhasil || !mounted) return;
    // Titik antar tetap dipakai; hanya bisa disimpan lagi.
    if (_alamatDipilih == alamat.id) setState(() => _alamatDipilih = null);
    await _muatAlamat();
  }

  Future<void> _muatOngkir() async {
    final titik = _lokasi;
    if (titik == null) return;
    final api = context.read<ApiClient>();
    setState(() {
      _ongkir = null;
      _errorOngkir = null;
    });
    final path = Uri(
      path: '/ongkir',
      queryParameters: {
        'listing_id': '${widget.listingId}',
        'lat': '${titik.lat}',
        'lng': '${titik.lng}',
      },
    ).toString();
    // Google gagal (503) dicoba lagi sendiri, jadi customer tidak perlu menekan
    // apa pun; selama itu tetap tampil "Menghitung ongkir...".
    var ulang = 0;
    while (true) {
      try {
        final data = await api.get(path);
        if (!mounted || titik != _lokasi) return; // titik sudah diganti
        setState(() => _ongkir = (data as Map)['ongkir'] as int);
        return;
      } catch (e) {
        if (!mounted || titik != _lokasi) return;
        if (e is ApiException && e.terputus) {
          // Menunggu server tidak memakai jatah percobaan ulang Google.
          setState(() => _errorOngkir = e.message);
          await api.tungguTersambung();
          if (!mounted || titik != _lokasi) return;
          setState(() => _errorOngkir = null);
          continue;
        }
        final googleGagal = e is ApiException && e.statusCode == 503;
        if (googleGagal && ulang++ < _ulangOngkir) {
          await Future<void>.delayed(_jedaUlangOngkir);
          if (!mounted || titik != _lokasi) return;
          continue;
        }
        setState(
          () => _errorOngkir = googleGagal
              ? 'Ongkir belum bisa dihitung. Pilih titik lagi beberapa saat '
                    'kemudian.'
              : pesanError(e),
        );
        return;
      }
    }
  }

  Future<void> _pesan(int jumlah) async {
    final api = context.read<ApiClient>();
    final antar = _metode == 'antar';
    final titik = _lokasi;
    final berhasil = await jalankanAksi(
      context,
      () => api.post('/pesanan', {
        'listing_id': widget.listingId,
        'jumlah': jumlah,
        'metode': _metode,
        // Titik yang sama dengan saat ongkir dihitung, jadi ongkirnya sama.
        if (antar && titik != null) ...{
          'alamat_antar': _alamat.text.trim(),
          'lat': titik.lat,
          'lng': titik.lng,
        },
      }),
      sukses: 'Pesanan dibuat.',
    );
    if (!mounted) return;
    if (berhasil) {
      context.pushReplacement('/customer/pesanan');
    } else if (antar) {
      await _muatOngkir(); // ongkir bisa berubah, misalnya toko baru pindah
    }
  }

  @override
  Widget build(BuildContext context) {
    final api = context.read<ApiClient>();

    return Scaffold(
      appBar: AppBar(title: const Text('Pesan')),
      body: MuatData<List<ListingBeranda>>(
        ambil: () => ambilListing(api),
        // Pesan terputus cukup sekali, di bagian ongkir.
        sembunyikanTerputus:
            _metode == 'antar' && _errorOngkir == pesanTerputus,
        isi: (context, semua, _) {
          final cocok = semua.where((l) => l.listingId == widget.listingId);
          if (cocok.isEmpty) {
            return const [Text('Makanan ini sudah tidak tersedia.')];
          }
          return _form(cocok.first);
        },
      ),
    );
  }

  List<Widget> _form(ListingBeranda item) {
    final antar = _metode == 'antar';
    final jumlah = _jumlah > item.stok ? item.stok : _jumlah;
    final ongkir = _ongkir;
    final siapAntar = ongkir != null && _alamat.text.trim().isNotEmpty;
    final tema = Theme.of(context);
    final w = tema.colorScheme;

    return [
      Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  Text(item.namaMenu, style: tema.textTheme.headlineSmall),
                  Text(
                    '${item.namaMerchant} - ${rupiah(item.hargaKhusus)} per porsi',
                    style: tema.textTheme.bodyMedium?.copyWith(
                      color: w.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const Divider(height: 1),
              Row(
                children: [
                  Expanded(
                    child: Text('Jumlah', style: tema.textTheme.titleMedium),
                  ),
                  IconButton.outlined(
                    onPressed: jumlah > 1
                        ? () => setState(() => _jumlah = jumlah - 1)
                        : null,
                    icon: const Icon(Icons.remove),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Text('$jumlah', style: tema.textTheme.titleMedium),
                  ),
                  IconButton.outlined(
                    onPressed: jumlah < item.stok
                        ? () => setState(() => _jumlah = jumlah + 1)
                        : null,
                    icon: const Icon(Icons.add),
                  ),
                ],
              ),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                    value: 'ambil',
                    icon: Icon(Icons.storefront_rounded),
                    label: Text('Ambil sendiri'),
                  ),
                  ButtonSegment(
                    value: 'antar',
                    icon: Icon(Icons.two_wheeler_rounded),
                    label: Text('Diantar'),
                  ),
                ],
                selected: {_metode},
                onSelectionChanged: (pilihan) {
                  setState(() => _metode = pilihan.first);
                  if (pilihan.first == 'antar' && _tersimpan == null) {
                    _muatAlamat();
                  }
                },
              ),
            ],
          ),
        ),
      ),
      if (antar) ...[
        const SizedBox(height: 14),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                if (_tersimpan case final daftar? when daftar.isNotEmpty) ...[
                  Text('Alamat tersimpan', style: tema.textTheme.titleMedium),
                  for (final a in daftar)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        a.id == _alamatDipilih
                            ? Icons.radio_button_checked
                            : Icons.radio_button_unchecked,
                        color: a.id == _alamatDipilih ? w.primary : null,
                      ),
                      title: Text(a.nama),
                      subtitle: Text(
                        a.titik.nama,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => _pilihTitik(a.titik, alamatId: a.id),
                      trailing: IconButton(
                        tooltip: 'Hapus ${a.nama}',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => _hapusAlamat(a),
                      ),
                    ),
                  const Divider(height: 1),
                ],
                OutlinedButton.icon(
                  onPressed: () async {
                    final titik = await pilihLokasi(context);
                    if (titik == null || !mounted) return;
                    await _pilihTitik(titik);
                  },
                  icon: const Icon(Icons.place_rounded),
                  label: Text(
                    _lokasi == null
                        ? 'Pilih lokasi antar'
                        : 'Ganti titik di peta',
                  ),
                ),
                // Muncul setelah titik dipilih: alamat diisi dari titik dulu,
                // baru boleh diubah. Memilih titik lain mengganti alamatnya.
                if (_lokasi != null)
                  TextField(
                    controller: _alamat,
                    minLines: 1,
                    maxLines: 3,
                    decoration: InputDecoration(
                      labelText: 'Alamat antar',
                      helperText:
                          'Terisi otomatis dari peta. Boleh ditambah nomor '
                          'rumah atau patokan.',
                      helperMaxLines: 2,
                      errorText: _alamat.text.trim().isEmpty
                          ? 'Alamat tidak boleh kosong.'
                          : null,
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                // Saat sudah 5, server menolak dengan pesan "Hapus salah satu
                // dulu"; alamat lama tidak pernah tertimpa.
                if (_lokasi != null && _alamatDipilih == null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed:
                          _alamat.text.trim().isEmpty ? null : _simpanAlamat,
                      icon: const Icon(Icons.bookmark_add_outlined),
                      label: const Text('Simpan alamat ini'),
                    ),
                  ),
                if (_errorOngkir case final pesan?)
                  Text(pesan, style: TextStyle(color: w.error))
                else if (_lokasi != null)
                  Text(
                    ongkir == null
                        ? 'Menghitung ongkir...'
                        : 'Ongkir: ${rupiah(ongkir)}',
                    style: tema.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
      const SizedBox(height: 14),
      Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 6,
            children: [
              Text(
                'Total makanan: ${rupiah(item.hargaKhusus * jumlah)}',
                style: tema.textTheme.titleMedium,
              ),
              if (antar && ongkir != null)
                Text(
                  'Total dengan ongkir: '
                  '${rupiah(item.hargaKhusus * jumlah + ongkir)}',
                  style: tema.textTheme.titleLarge?.copyWith(color: w.primary),
                ),
              const SizedBox(height: 8),
              // Ongkir wajib tampil sebelum konfirmasi.
              if (antar && !siapAntar)
                const FilledButton(
                  onPressed: null,
                  child: Text('Konfirmasi Pesanan'),
                )
              else
                TombolAksi(
                  label: 'Konfirmasi Pesanan',
                  aksi: () => _pesan(jumlah),
                ),
            ],
          ),
        ),
      ),
    ];
  }
}
