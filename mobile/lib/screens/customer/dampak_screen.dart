import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../customer/dampak.dart';
import '../../widgets/grafik_batang.dart';
import '../../widgets/keadaan_kosong.dart';
import '../../widgets/muat_data.dart';

/// Food Impact Tracker: makanan yang diselamatkan customer, total sejak awal dan
/// per hari selama 30 hari terakhir. Tanpa poin.
class DampakScreen extends StatelessWidget {
  const DampakScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final api = context.read<ApiClient>();

    return Scaffold(
      appBar: AppBar(title: const Text('Dampak Saya')),
      body: MuatData<Dampak>(
        ambil: () => ambilDampak(api),
        isi: (context, dampak, _) => [
          if (dampak.totalPorsi == 0)
            KeadaanKosong(
              'Belum ada makanan yang Anda selamatkan. Setiap pesanan '
              'yang selesai akan tercatat di sini.',
              labelAksi: 'Cari makanan',
              aksi: () => context.go('/customer'),
            )
          else
            Text(
              'Anda sudah menyelamatkan ${dampak.totalPorsi} porsi '
              'makanan dari terbuang.',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _Angka('Total porsi', '${dampak.totalPorsi}')),
              const SizedBox(width: 8),
              Expanded(
                child: _Angka('Total berat', '${_kg(dampak.totalGram)} kg'),
              ),
            ],
          ),
          if (dampak.adaTanpaBerat) ...[
            const SizedBox(height: 8),
            const Text(
              'Sebagian menu belum punya data berat, jadi beratnya belum ikut '
              'dihitung. Porsinya tetap dihitung.',
            ),
          ],
          const SizedBox(height: 24),
          const Text(
            '30 hari terakhir',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          GrafikBatang(
            judul: 'Porsi per hari',
            periode: '30 hari terakhir',
            kosong: 'Belum ada dalam 30 hari terakhir.',
            data: [for (final h in dampak.tren) (h.tanggal, h.porsi)],
            teks: (n) => '$n porsi',
          ),
          GrafikBatang(
            judul: 'Berat per hari',
            periode: '30 hari terakhir',
            kosong: 'Belum ada dalam 30 hari terakhir.',
            data: [for (final h in dampak.tren) (h.tanggal, h.gram)],
            teks: (gram) => '${_kg(gram)} kg',
          ),
        ],
      ),
    );
  }
}

class _Angka extends StatelessWidget {
  const _Angka(this.label, this.nilai);

  final String label;
  final String nilai;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            nilai,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
          ),
          Text(label),
        ],
      ),
    ),
  );
}

/// Gram ke kg, satu desimal dengan koma.
String _kg(int gram) => (gram / 1000).toStringAsFixed(1).replaceAll('.', ',');
