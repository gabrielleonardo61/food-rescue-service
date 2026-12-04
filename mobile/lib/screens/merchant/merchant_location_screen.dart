import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../merchant/toko.dart';
import '../../widgets/peta.dart';

class MerchantLocationScreen extends StatelessWidget {
  const MerchantLocationScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final lokasi = context.watch<TokoContoh>().lokasi;

    return Scaffold(
      appBar: AppBar(title: const Text('Lokasi Toko')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            lokasi == null
                ? 'Lokasi belum diatur. Pesanan antar tidak bisa ditawarkan '
                      'ke driver.'
                : '${lokasi.nama}\n${lokasi.lat.toStringAsFixed(5)}, '
                      '${lokasi.lng.toStringAsFixed(5)}',
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () async {
              final toko = context.read<TokoContoh>();
              final titik = await pilihLokasi(context);
              if (titik != null) toko.aturLokasi(titik);
            },
            child: const Text('Pilih lokasi toko'),
          ),
          const SizedBox(height: 8),
          const Text('Belum disimpan ke server.'),
        ],
      ),
    );
  }
}
