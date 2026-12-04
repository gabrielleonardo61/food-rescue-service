import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../customer/pesanan.dart';
import '../../merchant/toko.dart';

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

  void _verifikasi() {
    final berhasil = context.read<TokoContoh>().verifikasi(_kode.text);
    if (berhasil) _kode.clear();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          berhasil ? 'Kode cocok.' : 'Kode tidak valid atau sudah dipakai.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final toko = context.watch<TokoContoh>();

    return Scaffold(
      appBar: AppBar(title: const Text('Pesanan Masuk')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Data contoh. Kode uji: PCK234 (ambil), DRV567 (driver).'),
          TextField(
            controller: _kode,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
              labelText: 'Kode dari customer atau driver',
            ),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _verifikasi,
            child: const Text('Verifikasi Kode'),
          ),
          const SizedBox(height: 16),
          for (final p in toko.pesanan) _kartu(toko, p),
        ],
      ),
    );
  }

  // Merchant tidak melihat kode.
  Widget _kartu(TokoContoh toko, Pesanan p) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${p.namaMenu} x${p.jumlah}',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          Text(p.diantar ? 'Diantar ke ${p.alamatAntar}' : 'Ambil sendiri'),
          Text(rupiah(p.total)),
          Text(p.labelStatus),
          if (p.status == 'pending')
            Row(
              children: [
                FilledButton(
                  onPressed: () => toko.konfirmasi(p.id),
                  child: const Text('Konfirmasi'),
                ),
                TextButton(
                  onPressed: () => toko.tolak(p.id),
                  child: const Text('Tolak'),
                ),
              ],
            ),
        ],
      ),
    ),
  );
}
