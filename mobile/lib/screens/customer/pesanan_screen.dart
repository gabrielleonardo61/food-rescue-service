import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../customer/pesanan.dart';
import '../../widgets/keadaan_kosong.dart';
import '../../widgets/lencana.dart';
import '../../widgets/muat_data.dart';
import 'batal_pesanan.dart';

class PesananScreen extends StatelessWidget {
  const PesananScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final api = context.read<ApiClient>();

    return Scaffold(
      appBar: AppBar(title: const Text('Pesanan Saya')),
      body: MuatData<List<Pesanan>>(
        ambil: () => ambilPesanan(api, '/pesanan'),
        selang: const Duration(seconds: 10),
        isi: (context, daftar, muatUlang) => [
          if (daftar.isEmpty)
            KeadaanKosong(
              'Belum ada pesanan.',
              labelAksi: 'Cari makanan',
              aksi: () => context.go('/customer'),
            ),
          for (final p in daftar)
            _KartuPesanan(
              key: ValueKey(p.id),
              pesanan: p,
              muatUlang: muatUlang,
            ),
        ],
      ),
    );
  }
}

class _KartuPesanan extends StatelessWidget {
  const _KartuPesanan({
    super.key,
    required this.pesanan,
    required this.muatUlang,
  });

  final Pesanan pesanan;
  final Future<void> Function() muatUlang;

  Future<void> _batalkan(BuildContext context) async {
    final api = context.read<ApiClient>();
    if (!await konfirmasiBatal(context) || !context.mounted) return;
    await jalankanAksi(
      context,
      () => api.post('/pesanan/${pesanan.id}/batal'),
      sukses: 'Pesanan dibatalkan.',
    );
    await muatUlang();
  }

  @override
  Widget build(BuildContext context) {
    final p = pesanan;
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
            if (p.namaDriver != null) Text('Driver: ${p.namaDriver}'),
            Text('Total: ${rupiah(p.total)}'),
            const SizedBox(height: 8),
            LencanaStatus(status: p.status, label: p.labelStatus),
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
                onPressed: () async {
                  await context.push('/customer/pesanan/${p.id}/driver-batal');
                  await muatUlang();
                },
                child: const Text('Pilih tindakan'),
              )
            else if (p.bisaDibatalkan)
              TombolAksi(
                label: 'Batalkan pesanan',
                utama: false,
                aksi: () => _batalkan(context),
              ),
          ],
        ),
      ),
    );
  }
}
