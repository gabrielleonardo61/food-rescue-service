import 'package:material_ui/material_ui.dart';

/// Satu batang per tanggal, tinggi relatif terhadap nilai tertinggi. Tahan lama
/// satu batang untuk melihat tanggal dan nilainya.
class GrafikBatang extends StatelessWidget {
  const GrafikBatang({
    super.key,
    required this.judul,
    required this.periode,
    required this.kosong,
    required this.data,
    required this.teks,
  });

  final String judul;

  /// Rentang data untuk pembaca layar, misalnya '30 hari terakhir'.
  final String periode;

  /// Pengganti grafik bila semua nilai 0 (atau data kosong).
  final String kosong;

  /// (tanggal, nilai), terlama dulu.
  final List<(DateTime, int)> data;
  final String Function(int nilai) teks;

  @override
  Widget build(BuildContext context) {
    final tertinggi = data.fold(0, (a, d) => a > d.$2 ? a : d.$2);
    final jumlah = data.fold(0, (a, d) => a + d.$2);
    final warna = Theme.of(context).colorScheme.primary;

    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Wrap: "Tertinggi" turun ke baris baru di layar sempit atau huruf besar.
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 8,
              children: [
                Text(
                  judul,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                if (tertinggi > 0) Text('Tertinggi ${teks(tertinggi)}'),
              ],
            ),
          ),
          const SizedBox(height: 8),
          if (tertinggi == 0)
            Text(kosong)
          else ...[
            Semantics(
              container: true,
              label:
                  '$judul, $periode: total ${teks(jumlah)}, '
                  'tertinggi ${teks(tertinggi)}',
              child: ExcludeSemantics(
                child: SizedBox(
                  height: 96,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (tanggal, nilai) in data)
                        Expanded(
                          child: Tooltip(
                            message: '${_tanggal(tanggal)}: ${teks(nilai)}',
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 1,
                              ),
                              child: FractionallySizedBox(
                                alignment: Alignment.bottomCenter,
                                heightFactor: nilai / tertinggi,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: warna,
                                    borderRadius: const BorderRadius.vertical(
                                      top: Radius.circular(4),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const Divider(height: 1),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(_tanggal(data.first.$1)),
                Text(_tanggal(data.last.$1)),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

const _bulan = [
  'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', //
  'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
];

String _tanggal(DateTime t) => '${t.day} ${_bulan[t.month - 1]}';
