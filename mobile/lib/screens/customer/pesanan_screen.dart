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
    final tema = Theme.of(context);
    final w = tema.colorScheme;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Text(
                        '${p.namaMenu} x${p.jumlah}',
                        style: tema.textTheme.titleMedium,
                      ),
                      Text(
                        p.namaMerchant,
                        style: tema.textTheme.bodyMedium?.copyWith(
                          color: w.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  rupiah(p.total),
                  style: tema.textTheme.titleMedium?.copyWith(color: w.primary),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(
                  p.diantar
                      ? Icons.two_wheeler_rounded
                      : Icons.storefront_rounded,
                  size: 16,
                  color: w.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    p.diantar
                        ? 'Diantar ke ${p.alamatAntar}'
                        : 'Ambil sendiri',
                    style: tema.textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
            if (p.namaDriver != null) ...[
              const SizedBox(height: 4),
              Text('Driver: ${p.namaDriver}', style: tema.textTheme.bodyMedium),
            ],
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: LencanaStatus(status: p.status, label: p.labelStatus),
            ),
            if (kode != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: w.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(Icons.qr_code_2_rounded, color: w.onPrimaryContainer),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Kode pickup: $kode',
                        style: tema.textTheme.titleMedium?.copyWith(
                          color: w.onPrimaryContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (p.status == 'menunggu_customer') ...[
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () async {
                  await context.push('/customer/pesanan/${p.id}/driver-batal');
                  await muatUlang();
                },
                child: const Text('Pilih tindakan'),
              ),
            ] else if (p.bisaDibatalkan) ...[
              const SizedBox(height: 12),
              TombolAksi(
                label: 'Batalkan pesanan',
                utama: false,
                aksi: () => _batalkan(context),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
