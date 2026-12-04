import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../driver/driver.dart';

class DriverStatsScreen extends StatelessWidget {
  const DriverStatsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final driver = context.watch<DriverContoh>();
    // Contoh hanya hidup selama aplikasi terbuka, jadi ketiga periode sama.
    final total = rupiah(driver.pendapatan);

    return Scaffold(
      appBar: AppBar(title: const Text('Statistik Driver')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Data contoh dari sesi ini.'),
          for (final periode in ['Hari ini', 'Minggu ini', 'Bulan ini'])
            ListTile(title: Text('Pendapatan $periode'), trailing: Text(total)),
          ListTile(
            title: const Text('Total jarak'),
            trailing: Text('${driver.totalKm.toStringAsFixed(1)} km'),
          ),
          ListTile(
            title: const Text('Makanan terselamatkan'),
            trailing: Text('${driver.dampakKg.toStringAsFixed(1)} kg'),
          ),
          const Divider(),
          if (driver.riwayat.isEmpty) const Text('Belum ada riwayat.'),
          for (final r in driver.riwayat)
            ListTile(
              title: Text(r.namaMenu),
              subtitle: Text(r.selesai ? 'Selesai' : 'Pesanan gagal terkirim'),
              trailing: Text(rupiah(r.pendapatan)),
            ),
        ],
      ),
    );
  }
}
