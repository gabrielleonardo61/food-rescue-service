import 'package:material_ui/material_ui.dart';

/// Warna lencana mengikuti arti, sama dengan `.fr-badge` di Design System.
enum JenisLencana { netral, brand, peringatan, sukses, galat, jalan, hemat }

class Lencana extends StatelessWidget {
  const Lencana(this.teks, {super.key, required this.jenis, this.ikon});

  final String teks;
  final JenisLencana jenis;
  final IconData? ikon;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final w = tema.colorScheme;
    final (latar, depan) = switch (jenis) {
      JenisLencana.netral => (w.surfaceContainerHighest, w.onSurfaceVariant),
      JenisLencana.brand => (w.primaryContainer, w.onPrimaryContainer),
      JenisLencana.peringatan => (w.secondaryContainer, w.onSecondary),
      JenisLencana.sukses => (w.tertiaryContainer, w.onTertiaryContainer),
      JenisLencana.galat => (w.errorContainer, w.onErrorContainer),
      JenisLencana.jalan => (w.primary, w.onPrimary),
      // Teks di atas kunyit tidak pernah putih.
      JenisLencana.hemat => (w.secondary, w.onSecondary),
    };

    return DecoratedBox(
      decoration: ShapeDecoration(color: latar, shape: const StadiumBorder()),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (ikon != null) ...[
              Icon(ikon, size: 16, color: depan),
              const SizedBox(width: 4),
            ],
            Flexible(
              child: Text(
                teks,
                style: tema.textTheme.labelSmall?.copyWith(color: depan),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Warna dan ikon per status pesanan: status tidak pernah warna saja.
(JenisLencana, IconData) gayaStatus(String status) => switch (status) {
  'pending' => (JenisLencana.netral, Icons.hourglass_top_rounded),
  'dikonfirmasi' => (JenisLencana.brand, Icons.check_circle_rounded),
  'menunggu_customer' => (JenisLencana.peringatan, Icons.help_rounded),
  'ditugaskan' => (JenisLencana.brand, Icons.two_wheeler_rounded),
  'diantar' => (JenisLencana.jalan, Icons.delivery_dining_rounded),
  'selesai' => (JenisLencana.sukses, Icons.task_alt_rounded),
  'dibatalkan' => (JenisLencana.galat, Icons.cancel_rounded),
  'kedaluwarsa' => (JenisLencana.galat, Icons.timer_off_rounded),
  'gagal_terkirim' => (JenisLencana.galat, Icons.error_outline_rounded),
  _ => (JenisLencana.netral, Icons.info_rounded),
};

/// Lencana status pesanan. Daftar pesanan dimuat ulang berkala, jadi perubahan
/// status berganti halus supaya tertangkap mata.
class LencanaStatus extends StatelessWidget {
  const LencanaStatus({super.key, required this.status, required this.label});

  final String status;
  final String label;

  @override
  Widget build(BuildContext context) {
    final (jenis, ikon) = gayaStatus(status);
    return AnimatedSwitcher(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 300),
      layoutBuilder: (kini, lama) =>
          Stack(alignment: Alignment.centerLeft, children: [...lama, ?kini]),
      child: Lencana(label, key: ValueKey(status), jenis: jenis, ikon: ikon),
    );
  }
}
