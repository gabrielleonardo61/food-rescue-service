import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../customer/beranda.dart';
import '../driver/navigasi.dart' show jarakSingkat;
import 'lencana.dart';

/// Batas ambil pada kartu. Kurang dari 60 menit lagi dianggap mendesak.
({bool mendesak, String teks}) batasAmbil(DateTime batas, DateTime sekarang) {
  final sisa = batas.difference(sekarang);
  // Dibulatkan ke atas dulu, supaya tidak pernah tampil "60 menit lagi".
  final tersisa = (sisa.inSeconds / 60).ceil();
  if (sisa > Duration.zero && tersisa < 60) {
    return (mendesak: true, teks: 'Berakhir $tersisa menit lagi');
  }
  final jam = batas.hour.toString().padLeft(2, '0');
  final menit = batas.minute.toString().padLeft(2, '0');
  return (mendesak: false, teks: 'Ambil s.d. $jam.$menit');
}

/// Kategori adalah teks bebas ("Makanan", "makanan berat", "minuman"), jadi
/// dicocokkan tanpa membedakan huruf besar.
IconData ikonKategori(String? kategori) {
  final k = kategori?.toLowerCase() ?? '';
  if (k.startsWith('makanan')) return Icons.lunch_dining_rounded;
  if (k.startsWith('minuman')) return Icons.local_cafe_rounded;
  if (k.startsWith('snack')) return Icons.bakery_dining_rounded;
  return Icons.restaurant_rounded;
}

/// Kartu listing surplus (komponen KartuMakanan di Design System). Seluruh kartu
/// satu area ketuk. Server hanya mengirim listing yang stoknya masih ada, jadi
/// tidak ada keadaan "Habis".
class KartuMakanan extends StatelessWidget {
  const KartuMakanan({
    super.key,
    required this.item,
    required this.sekarang,
    required this.onTap,
  });

  final ListingBeranda item;
  final DateTime sekarang;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final redup = tema.colorScheme.onSurfaceVariant;
    final jarak = item.jarakMeter;
    final batas = batasAmbil(item.batasPengambilan, sekarang);

    return Card(
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Foto(url: item.fotoUrl, kategori: item.kategori),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            item.namaMenu,
                            style: tema.textTheme.titleMedium,
                          ),
                        ),
                        if (item.diskonPersen > 0) ...[
                          const SizedBox(width: 8),
                          // Dibatasi supaya huruf besar tidak meluap.
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 110),
                            child: Lencana(
                              'Hemat ${item.diskonPersen}%',
                              jenis: JenisLencana.hemat,
                            ),
                          ),
                        ],
                      ],
                    ),
                    Text(
                      jarak == null
                          ? item.namaMerchant
                          : '${item.namaMerchant} · '
                                '${jarakSingkat(jarak.toDouble())}',
                      style: tema.textTheme.bodyMedium?.copyWith(color: redup),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          rupiah(item.hargaKhusus),
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: tema.colorScheme.primary,
                          ),
                        ),
                        if (item.hargaNormal > item.hargaKhusus)
                          Text(
                            rupiah(item.hargaNormal),
                            semanticsLabel:
                                'Harga normal ${rupiah(item.hargaNormal)}',
                            style: tema.textTheme.bodyMedium?.copyWith(
                              color: redup,
                              decoration: TextDecoration.lineThrough,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        Lencana(
                          batas.teks,
                          jenis: batas.mendesak
                              ? JenisLencana.peringatan
                              : JenisLencana.netral,
                          ikon: batas.mendesak
                              ? Icons.timer_rounded
                              : Icons.schedule_rounded,
                        ),
                        Lencana(
                          'Sisa ${item.stok} porsi',
                          jenis: JenisLencana.brand,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Foto menu bila ada; kalau kosong atau gagal dimuat, ikon kategorinya.
class _Foto extends StatelessWidget {
  const _Foto({required this.url, required this.kategori});

  final String? url;
  final String? kategori;

  @override
  Widget build(BuildContext context) {
    final warna = Theme.of(context).colorScheme;
    final ikon = ColoredBox(
      color: warna.primaryContainer,
      child: Icon(
        ikonKategori(kategori),
        size: 36,
        color: warna.onPrimaryContainer,
      ),
    );
    final alamat = url;

    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox.square(
        dimension: 72,
        child: alamat == null || alamat.isEmpty
            ? ikon
            : Image.network(
                alamat,
                fit: BoxFit.cover,
                cacheWidth: 216,
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) => ikon,
              ),
      ),
    );
  }
}
