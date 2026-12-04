import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../customer/pesanan.dart';
import 'batal_pesanan.dart';

class PesananScreen extends StatelessWidget {
  const PesananScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final daftar = context.watch<PesananContoh>().daftar;

    return Scaffold(
      appBar: AppBar(title: const Text('Pesanan Saya')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Data contoh, belum terhubung ke server.'),
          const SizedBox(height: 12),
          if (daftar.isEmpty) const Text('Belum ada pesanan.'),
          ...daftar.map((p) => _kartu(context, p)),
        ],
      ),
    );
  }

  Widget _kartu(BuildContext context, Pesanan p) {
    final kode = p.kodeYangTampil;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${p.namaMenu} x${p.jumlah}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            Text(p.namaMerchant),
            Text(p.diantar ? 'Diantar ke ${p.alamatAntar}' : 'Ambil sendiri'),
            Text('Total: Rp${p.total}'),
            const SizedBox(height: 8),
            Text(p.labelStatus),
            if (kode != null)
              Text(
                'Kode pickup: $kode',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            if (p.status == 'menunggu_customer')
              FilledButton(
                onPressed: () =>
                    context.push('/customer/pesanan/${p.id}/driver-batal'),
                child: const Text('Pilih tindakan'),
              )
            else if (p.bisaDibatalkan)
              TextButton(
                onPressed: () async {
                  final store = context.read<PesananContoh>();
                  if (await konfirmasiBatal(context)) store.batalkan(p.id);
                },
                child: const Text('Batalkan pesanan'),
              ),
          ],
        ),
      ),
    );
  }
}
