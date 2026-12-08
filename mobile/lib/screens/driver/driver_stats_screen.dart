import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../driver/driver.dart';
import '../../widgets/muat_data.dart';

/// Pendapatan, jarak, dampak, dan riwayat pengantaran driver. Tanpa poin.
class DriverStatsScreen extends StatelessWidget {
  const DriverStatsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final api = context.read<ApiClient>();

    return Scaffold(
      appBar: AppBar(title: const Text('Statistik Driver')),
      body: MuatData<StatistikDriver>(
        ambil: () => ambilStatistik(api),
        isi: (context, statistik, _) => [
          for (final (periode, nilai) in [
            ('hari ini', statistik.pendapatanHariIni),
            ('minggu ini', statistik.pendapatanMingguIni),
            ('bulan ini', statistik.pendapatanBulanIni),
          ])
            ListTile(
              title: Text('Pendapatan $periode'),
              trailing: Text(rupiah(nilai)),
            ),
          ListTile(
            title: const Text('Pengantaran selesai'),
            trailing: Text('${statistik.jumlahPengantaran}'),
          ),
          ListTile(
            title: const Text('Total jarak'),
            trailing: Text('${_desimal(statistik.totalKm)} km'),
          ),
          ListTile(
            title: const Text('Makanan terselamatkan'),
            trailing: Text('${_desimal(statistik.dampakKg)} kg'),
          ),
          const Divider(),
          const Text(
            'Riwayat',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          if (statistik.riwayat.isEmpty) const Text('Belum ada pengantaran.'),
          for (final r in statistik.riwayat)
            ListTile(
              title: Text('${r.namaMenu} x${r.jumlah}'),
              subtitle: Text(
                [
                  r.namaMerchant,
                  r.labelStatus,
                  if (r.waktu case final waktu?) _jam(waktu),
                ].join(' - '),
              ),
              trailing: Text(rupiah(r.pendapatan)),
            ),
        ],
      ),
    );
  }
}

String _desimal(double nilai) => nilai.toStringAsFixed(1).replaceAll('.', ',');

String _jam(DateTime t) =>
    '${tanggalIso(t)} ${t.hour.toString().padLeft(2, '0')}.'
    '${t.minute.toString().padLeft(2, '0')}';
