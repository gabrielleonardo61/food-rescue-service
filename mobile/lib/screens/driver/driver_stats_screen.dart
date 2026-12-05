import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';

/// Tampilan statistik; angkanya contoh sampai endpoint statistik tersedia.
class DriverStatsScreen extends StatelessWidget {
  const DriverStatsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Statistik Driver')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Angka contoh, menunggu endpoint statistik di server.'),
          for (final (periode, nilai) in const [
            ('Hari ini', 7200),
            ('Minggu ini', 21600),
            ('Bulan ini', 64800),
          ])
            ListTile(
              title: Text('Pendapatan $periode'),
              trailing: Text(rupiah(nilai)),
            ),
          const ListTile(title: Text('Total jarak'), trailing: Text('28,8 km')),
          const ListTile(
            title: Text('Makanan terselamatkan'),
            trailing: Text('6,3 kg'),
          ),
          const Divider(),
          ListTile(
            title: const Text('Nasi Ayam'),
            subtitle: const Text('Selesai'),
            trailing: Text(rupiah(7200)),
          ),
        ],
      ),
    );
  }
}
