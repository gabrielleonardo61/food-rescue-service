import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../customer/pesanan.dart';
import 'batal_pesanan.dart';

/// Pilihan saat driver membatalkan sebelum mengambil makanan.
class DriverBatalScreen extends StatelessWidget {
  const DriverBatalScreen({super.key, required this.pesananId});

  final int pesananId;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<PesananContoh>();
    final menunggu = store.daftar.any(
      (p) => p.id == pesananId && p.status == 'menunggu_customer',
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Driver Membatalkan')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: menunggu
              ? [
                  const Text(
                    'Lanjutkan mencari driver lain? Tanpa jawaban dalam '
                    '5 menit, pesanan dibatalkan.',
                  ),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: () {
                      store.lanjutkanPencarian(pesananId);
                      context.pop();
                    },
                    child: const Text('Lanjutkan cari driver'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: () async {
                      if (!await konfirmasiBatal(context)) return;
                      store.batalkan(pesananId);
                      if (context.mounted) context.pop();
                    },
                    child: const Text('Batalkan pesanan'),
                  ),
                ]
              : const [Text('Pesanan ini sudah tidak menunggu jawaban.')],
        ),
      ),
    );
  }
}
