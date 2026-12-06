import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/lokasi.dart';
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

  @override
  void dispose() {
    _alamat.dispose();
    super.dispose();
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

    return [
      Text(
        item.namaMenu,
        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
      ),
      Text('${item.namaMerchant} - ${rupiah(item.hargaKhusus)} per porsi'),
      const SizedBox(height: 16),
      Row(
        children: [
          const Expanded(child: Text('Jumlah')),
          IconButton(
            onPressed: jumlah > 1
                ? () => setState(() => _jumlah = jumlah - 1)
                : null,
            icon: const Icon(Icons.remove),
          ),
          Text('$jumlah'),
          IconButton(
            onPressed: jumlah < item.stok
                ? () => setState(() => _jumlah = jumlah + 1)
                : null,
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      const SizedBox(height: 12),
      SegmentedButton<String>(
        segments: const [
          ButtonSegment(value: 'ambil', label: Text('Ambil sendiri')),
          ButtonSegment(value: 'antar', label: Text('Diantar')),
        ],
        selected: {_metode},
        onSelectionChanged: (pilihan) =>
            setState(() => _metode = pilihan.first),
      ),
      if (antar) ...[
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: () async {
            final titik = await pilihLokasi(context);
            if (titik == null || !mounted) return;
            setState(() {
              _lokasi = titik;
              _alamat.text = titik.nama; // alamat titik baru; boleh diubah
            });
            await _muatOngkir();
          },
          icon: const Icon(Icons.place),
          label: Text(
            _lokasi == null ? 'Pilih lokasi antar' : 'Ganti titik di peta',
          ),
        ),
        // Muncul setelah titik dipilih: alamat diisi dari titik dulu, baru boleh
        // diubah. Memilih titik lain mengganti alamatnya.
        if (_lokasi != null)
          TextField(
            controller: _alamat,
            minLines: 1,
            maxLines: 3,
            decoration: InputDecoration(
              labelText: 'Alamat antar',
              helperText:
                  'Terisi otomatis dari peta. Boleh ditambah nomor rumah '
                  'atau patokan.',
              helperMaxLines: 2,
              errorText: _alamat.text.trim().isEmpty
                  ? 'Alamat tidak boleh kosong.'
                  : null,
            ),
            onChanged: (_) => setState(() {}),
          ),
        const SizedBox(height: 8),
        if (_errorOngkir case final pesan?)
          Text(
            pesan,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          )
        else if (_lokasi != null)
          Text(
            ongkir == null
                ? 'Menghitung ongkir...'
                : 'Ongkir: ${rupiah(ongkir)}',
          ),
      ],
      const SizedBox(height: 20),
      Text(
        'Total makanan: ${rupiah(item.hargaKhusus * jumlah)}',
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
      ),
      if (antar && ongkir != null)
        Text(
          'Total dengan ongkir: ${rupiah(item.hargaKhusus * jumlah + ongkir)}',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
      const SizedBox(height: 16),
      // Ongkir wajib tampil sebelum konfirmasi.
      if (antar && !siapAntar)
        const FilledButton(onPressed: null, child: Text('Konfirmasi Pesanan'))
      else
        TombolAksi(label: 'Konfirmasi Pesanan', aksi: () => _pesan(jumlah)),
    ];
  }
}
