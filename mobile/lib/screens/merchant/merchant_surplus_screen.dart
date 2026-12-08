
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../merchant/surplus.dart';
import '../../widgets/grafik_batang.dart';
import '../../widgets/muat_data.dart';

class MerchantSurplusScreen extends StatelessWidget {
  const MerchantSurplusScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final api = context.read<ApiClient>();

    return Scaffold(
      appBar: AppBar(title: const Text('Analisis Surplus')),
      body: MuatData<List<SurplusMenu>>(
        ambil: () => ambilSurplus(api),
        isi: (context, menuSurplus, _) => [
          if (menuSurplus.isEmpty)
            const Text(
              'Belum ada catatan produksi. Catat produksi dan penjualan '
              'harian di Pencatatan Produksi.',
            )
          else ...[
            const Text(
              'Ringkasan Surplus',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),

            Row(
              children: [
                Expanded(
                  child: _SummaryCard(
                    title: 'Total Surplus',
                    value:
                        '${menuSurplus.fold(0, (n, m) => n + m.totalSurplus)}',
                    icon: Icons.inventory_2_outlined,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _SummaryCard(
                    title: 'Menu Tercatat',
                    value: '${menuSurplus.length}',
                    icon: Icons.restaurant_menu,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 24),

            const Text(
              'Surplus dan Rekomendasi Produksi',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'Surplus = produksi - terjual. Rekomendasi produksi = rata-rata '
              'penjualan harian dari semua catatan ditambah 10%, muncul setelah '
              'menu tercatat minimal 7 hari. Grafik menunjukkan surplus per '
              'tanggal dari 30 catatan terakhir; tekan lama satu batang untuk '
              'melihat angkanya.',
              style: TextStyle(color: Colors.black54),
            ),
            const SizedBox(height: 12),

            ...menuSurplus.map((menu) {
              final rekomendasi = menu.rekomendasiProduksi;
              final rataRata = menu.rataRataSurplus
                  .toStringAsFixed(1)
                  .replaceAll('.', ',');
              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: Column(
                  children: [
                    ListTile(
                      leading: const CircleAvatar(
                        child: Icon(Icons.restaurant),
                      ),
                      title: Text(menu.namaMenu),
                      subtitle: Text(
                        'Surplus ${menu.totalSurplus} porsi dalam '
                        '${menu.jumlahHari} hari\n'
                        'Rata-rata $rataRata porsi/hari',
                      ),
                      isThreeLine: true,
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          const Text(
                            'Rekomendasi',
                            style: TextStyle(fontSize: 10),
                          ),
                          Text(
                            rekomendasi == null
                                ? 'Belum cukup data'
                                : '$rekomendasi porsi',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: rekomendasi == null
                                  ? Colors.black54
                                  : Colors.green,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: GrafikBatang(
                        judul: 'Surplus per tanggal',
                        periode: '${menu.pola.length} catatan terakhir',
                        kosong:
                            'Tidak ada surplus pada ${menu.pola.length} '
                            'catatan terakhir.',
                        data: menu.pola,
                        teks: (n) => '$n porsi',
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;

  const _SummaryCard({
    required this.title,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: Colors.blue),
            const SizedBox(height: 12),
            Text(
              title,
              style: const TextStyle(
                fontSize: 12,
                color: Colors.black54,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
