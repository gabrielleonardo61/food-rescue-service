import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../driver/driver.dart';
import '../../widgets/keadaan_kosong.dart';
import '../../widgets/muat_data.dart';

/// Pendapatan, jarak, dampak, dan riwayat pengantaran driver. Tanpa poin.
class DriverStatsScreen extends StatelessWidget {
  const DriverStatsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final api = context.read<ApiClient>();
    final tema = Theme.of(context);
    final w = tema.colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Statistik Driver')),
      body: MuatData<StatistikDriver>(
        ambil: () => ambilStatistik(api),
        isi: (context, statistik, _) => [
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 10,
                children: [
                  Text('Ringkasan Pendapatan', style: tema.textTheme.titleMedium),
                  for (final (periode, nilai) in [
                    ('hari ini', statistik.pendapatanHariIni),
                    ('minggu ini', statistik.pendapatanMingguIni),
                    ('bulan ini', statistik.pendapatanBulanIni),
                  ])
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Pendapatan $periode'),
                        Text(
                          rupiah(nilai),
                          style: tema.textTheme.titleMedium?.copyWith(
                            color: w.primary,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _KartuStat(
                  'Pengantaran selesai',
                  '${statistik.jumlahPengantaran}',
                  Icons.two_wheeler_rounded,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _KartuStat(
                  'Total jarak',
                  '${_desimal(statistik.totalKm)} km',
                  Icons.route_rounded,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _KartuStat(
            'Makanan terselamatkan',
            '${_desimal(statistik.dampakKg)} kg',
            Icons.eco_rounded,
          ),
          const SizedBox(height: 20),
          Text('Riwayat', style: tema.textTheme.titleLarge),
          const SizedBox(height: 8),
          if (statistik.riwayat.isEmpty)
            const KeadaanKosong('Belum ada pengantaran.'),
          for (final r in statistik.riwayat)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text(
                  '${r.namaMenu} x${r.jumlah}',
                  style: tema.textTheme.titleMedium,
                ),
                subtitle: Text(
                  [
                    r.namaMerchant,
                    r.labelStatus,
                    if (r.waktu case final waktu?) _jam(waktu),
                  ].join(' - '),
                ),
                trailing: Text(
                  rupiah(r.pendapatan),
                  style: tema.textTheme.titleMedium?.copyWith(color: w.primary),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _KartuStat extends StatelessWidget {
  const _KartuStat(this.label, this.nilai, this.ikon);

  final String label;
  final String nilai;
  final IconData ikon;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final w = tema.colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(ikon, size: 22, color: w.primary),
            const SizedBox(height: 8),
            Text(nilai, style: tema.textTheme.titleLarge),
            Text(
              label,
              style: tema.textTheme.bodySmall?.copyWith(color: w.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

String _desimal(double nilai) => nilai.toStringAsFixed(1).replaceAll('.', ',');

String _jam(DateTime t) =>
    '${tanggalIso(t)} ${t.hour.toString().padLeft(2, '0')}.'
    '${t.minute.toString().padLeft(2, '0')}';
