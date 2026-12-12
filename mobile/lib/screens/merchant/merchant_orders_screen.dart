import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../customer/pesanan.dart';
import '../../widgets/formulir.dart';
import '../../widgets/keadaan_kosong.dart';
import '../../widgets/lencana.dart';
import '../../widgets/muat_data.dart';

class MerchantOrdersScreen extends StatefulWidget {
  const MerchantOrdersScreen({super.key});

  @override
  State<MerchantOrdersScreen> createState() => _MerchantOrdersScreenState();
}

class _MerchantOrdersScreenState extends State<MerchantOrdersScreen> {
  final _kode = TextEditingController();

  @override
  void dispose() {
    _kode.dispose();
    super.dispose();
  }

  Future<void> _verifikasi(Future<void> Function() muatUlang) async {
    final kode = _kode.text.trim().toUpperCase();
    if (kode.isEmpty) return;
    final api = context.read<ApiClient>();
    final berhasil = await jalankanAksi(
      context,
      () => api.post('/merchant/pesanan/verifikasi', {'kode': kode}),
      sukses: 'Kode cocok.',
    );
    if (!berhasil || !mounted) return;
    _kode.clear();
    await muatUlang();
  }

  Future<void> _ubah(
    int id,
    String aksi,
    Future<void> Function() muatUlang,
  ) async {
    final api = context.read<ApiClient>();
    await jalankanAksi(context, () => api.post('/merchant/pesanan/$id/$aksi'));
    await muatUlang();
  }

  @override
  Widget build(BuildContext context) {
    final api = context.read<ApiClient>();
    final tema = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Pesanan Masuk')),
      body: MuatData<List<Pesanan>>(
        ambil: () => ambilPesanan(api, '/merchant/pesanan'),
        selang: const Duration(seconds: 10),
        isi: (context, daftar, muatUlang) => [
          KartuBagian(
            judul: 'Verifikasi pengambilan',
            ikon: Icons.qr_code_scanner_rounded,
            isi: [
              TextField(
                controller: _kode,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'Kode dari customer atau driver',
                  hintText: 'Contoh: ABC234',
                  prefixIcon: Icon(Icons.key_rounded),
                ),
              ),
              TombolAksi(
                label: 'Verifikasi Kode',
                aksi: () => _verifikasi(muatUlang),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Text('Daftar Pesanan', style: tema.textTheme.titleLarge),
          const SizedBox(height: 10),
          if (daftar.isEmpty) const KeadaanKosong('Belum ada pesanan.'),
          for (final p in daftar) _kartu(context, p, muatUlang),
        ],
      ),
    );
  }

  // Merchant tidak melihat kode.
  Widget _kartu(
    BuildContext context,
    Pesanan p,
    Future<void> Function() muatUlang,
  ) {
    final tema = Theme.of(context);
    final w = tema.colorScheme;
    return Card(
      key: ValueKey(p.id),
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    '${p.namaMenu} x${p.jumlah}',
                    style: tema.textTheme.titleMedium,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  rupiah(p.hargaKhusus * p.jumlah),
                  style: tema.textTheme.titleMedium?.copyWith(color: w.primary),
                ),
              ],
            ),
            const SizedBox(height: 6),
            if (p.namaCustomer != null) Text('Pemesan: ${p.namaCustomer}'),
            Text(
              p.diantar ? 'Diantar ke ${p.alamatAntar}' : 'Ambil sendiri',
              style: tema.textTheme.bodyMedium?.copyWith(
                color: w.onSurfaceVariant,
              ),
            ),
            if (p.namaDriver != null) Text('Driver: ${p.namaDriver}'),
            const SizedBox(height: 10),
            LencanaStatus(status: p.status, label: p.labelStatus),
            if (p.status == 'pending') ...[
              const SizedBox(height: 12),
              Row(
                spacing: 8,
                children: [
                  Expanded(
                    child: TombolAksi(
                      label: 'Konfirmasi',
                      aksi: () => _ubah(p.id, 'konfirmasi', muatUlang),
                    ),
                  ),
                  Expanded(
                    child: TombolAksi(
                      label: 'Tolak',
                      utama: false,
                      aksi: () => _ubah(p.id, 'tolak', muatUlang),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
