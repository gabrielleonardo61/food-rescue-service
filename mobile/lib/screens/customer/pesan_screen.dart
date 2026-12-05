import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/lokasi.dart';
import '../../customer/beranda.dart';
import '../../widgets/muat_data.dart';
import '../../widgets/peta.dart';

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

  Future<void> _pesan(int jumlah) async {
    final api = context.read<ApiClient>();
    final berhasil = await jalankanAksi(
      context,
      () => api.post('/pesanan', {
        'listing_id': widget.listingId,
        'jumlah': jumlah,
        'metode': 'ambil',
      }),
      sukses: 'Pesanan dibuat.',
    );
    if (berhasil && mounted) context.pushReplacement('/customer/pesanan');
  }

  @override
  Widget build(BuildContext context) {
    final api = context.read<ApiClient>();

    return Scaffold(
      appBar: AppBar(title: const Text('Pesan')),
      body: MuatData<List<ListingBeranda>>(
        ambil: () => ambilListing(api),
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
            if (titik != null && mounted) setState(() => _lokasi = titik);
          },
          icon: const Icon(Icons.place),
          label: Text(_lokasi?.nama ?? 'Pilih lokasi antar'),
        ),
        const SizedBox(height: 8),
        // Ongkir wajib tampil sebelum konfirmasi, jadi antar menunggu server.
        const Text('Pesan antar menunggu endpoint ongkir di server.'),
      ],
      const SizedBox(height: 20),
      Text(
        'Total makanan: ${rupiah(item.hargaKhusus * jumlah)}',
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
      ),
      const SizedBox(height: 16),
      if (antar)
        const FilledButton(onPressed: null, child: Text('Konfirmasi Pesanan'))
      else
        TombolAksi(label: 'Konfirmasi Pesanan', aksi: () => _pesan(jumlah)),
    ];
  }
}
