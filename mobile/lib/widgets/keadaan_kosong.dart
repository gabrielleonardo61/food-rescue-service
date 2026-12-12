import 'package:material_ui/material_ui.dart';

const _logo = 'assets/logo/logo.png';

/// Daftar yang belum berisi: tanda pelampung, pesan, dan (bila ada) satu tindakan.
class KeadaanKosong extends StatelessWidget {
  const KeadaanKosong(this.pesan, {super.key, this.labelAksi, this.aksi});

  final String pesan;
  final String? labelAksi;
  final VoidCallback? aksi;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
    child: Column(
      children: [
        // Sekali saja: pelampung berayun lalu diam.
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 600),
          curve: Curves.easeOutBack,
          builder: (_, t, anak) => Transform.rotate(
            angle: (1 - t) * -0.4,
            child: Transform.scale(scale: 0.8 + 0.2 * t, child: anak),
          ),
          child: Image.asset(_logo, width: 96, excludeFromSemantics: true),
        ),
        const SizedBox(height: 16),
        Text(
          pesan,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyLarge,
        ),
        if (labelAksi != null) ...[
          const SizedBox(height: 16),
          FilledButton(onPressed: aksi, child: Text(labelAksi!)),
        ],
      ],
    ),
  );
}

/// Motif pelampung samar di sudut bawah, di belakang isi layar.
class LatarPelampung extends StatelessWidget {
  const LatarPelampung({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      Positioned(
        right: -80,
        bottom: -60,
        child: IgnorePointer(
          child: Opacity(
            opacity: 0.07,
            // Tanpa fit, Image tidak memperbesar melebihi ukuran aslinya.
            child: Image.asset(
              _logo,
              width: 300,
              fit: BoxFit.contain,
              excludeFromSemantics: true,
            ),
          ),
        ),
      ),
      child,
    ],
  );
}
