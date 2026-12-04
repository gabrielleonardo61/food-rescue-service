import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../customer/beranda.dart';
import '../../core/lokasi.dart';
import '../../customer/pesanan.dart';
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
  // Koordinat ini juga yang dikirim saat memesan, sama dengan saat cek ongkir.
  Titik? _lokasi;

  @override
  Widget build(BuildContext context) {
    final cocok = berandaContoh().segeraBerakhir.where(
      (item) => item.listingId == widget.listingId,
    );
    if (cocok.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Pesan')),
        body: const Center(child: Text('Makanan tidak ditemukan.')),
      );
    }
    final item = cocok.first;
    final antar = _metode == 'antar';
    final ongkir = antar && _lokasi != null
        ? context.read<PesananContoh>().ongkirContoh()
        : null;
    final total = item.hargaKhusus * _jumlah + (ongkir ?? 0);
    final siap = !antar || ongkir != null;

    return Scaffold(
      appBar: AppBar(title: const Text('Pesan')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            item.namaMenu,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          Text('${item.namaMerchant} - Rp${item.hargaKhusus} per porsi'),
          const SizedBox(height: 16),
          Row(
            children: [
              const Expanded(child: Text('Jumlah')),
              IconButton(
                onPressed: _jumlah > 1 ? () => setState(() => _jumlah--) : null,
                icon: const Icon(Icons.remove),
              ),
              Text('$_jumlah'),
              IconButton(
                onPressed: _jumlah < item.stok
                    ? () => setState(() => _jumlah++)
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
            Text(
              ongkir == null
                  ? 'Pilih lokasi untuk melihat ongkir.'
                  : 'Ongkir (contoh): Rp$ongkir',
            ),
          ],
          const SizedBox(height: 20),
          Text(
            'Total: Rp$total',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          const Text('Data contoh, pesanan belum dikirim ke server.'),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: siap
                ? () {
                    context.read<PesananContoh>().pesan(
                      namaMenu: item.namaMenu,
                      namaMerchant: item.namaMerchant,
                      jumlah: _jumlah,
                      hargaKhusus: item.hargaKhusus,
                      alamatAntar: antar ? _lokasi?.nama : null,
                    );
                    context.pushReplacement('/customer/pesanan');
                  }
                : null,
            child: const Text('Konfirmasi Pesanan'),
          ),
        ],
      ),
    );
  }
}
