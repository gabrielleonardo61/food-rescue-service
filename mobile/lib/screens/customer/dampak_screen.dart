import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../customer/dampak.dart';
import '../../widgets/formulir.dart';
import '../../widgets/grafik_batang.dart';
import '../../widgets/keadaan_kosong.dart';
import '../../widgets/lencana.dart';
import '../../widgets/muat_data.dart';

/// Food Impact Tracker: makanan yang diselamatkan customer, total sejak awal dan
/// per hari selama 30 hari terakhir. Tanpa poin.
class DampakScreen extends StatelessWidget {
  const DampakScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final api = context.read<ApiClient>();
    final tema = Theme.of(context);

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
            KotakPesan(
              jenis: JenisLencana.sukses,
              ikon: Icons.eco_rounded,
              isi: Text(
                'Anda sudah menyelamatkan ${dampak.totalPorsi} porsi '
                'makanan dari terbuang.',
                style: tema.textTheme.titleMedium,
              ),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _Angka(
                  'Total porsi',
                  '${dampak.totalPorsi}',
                  Icons.restaurant_rounded,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _Angka(
                  'Total berat',
                  '${_kg(dampak.totalGram)} kg',
                  Icons.scale_rounded,
                ),
              ),
            ],
          ),
          if (dampak.adaTanpaBerat) ...[
            const SizedBox(height: 10),
            const KotakPesan(
              jenis: JenisLencana.netral,
              isi: Text(
                'Sebagian menu belum punya data berat, jadi beratnya belum '
                'ikut dihitung. Porsinya tetap dihitung.',
              ),
            ),
          ],
          const SizedBox(height: 24),
          Text('30 hari terakhir', style: tema.textTheme.titleLarge),
          const SizedBox(height: 8),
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
  const _Angka(this.label, this.nilai, this.ikon);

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
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(ikon, size: 22, color: w.primary),
            const SizedBox(height: 8),
            Text(nilai, style: tema.textTheme.headlineSmall),
            Text(
              label,
              style: tema.textTheme.bodyMedium?.copyWith(
                color: w.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Gram ke kg, satu desimal dengan koma.
String _kg(int gram) => (gram / 1000).toStringAsFixed(1).replaceAll('.', ',');
