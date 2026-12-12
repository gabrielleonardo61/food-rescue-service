import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:material_ui/material_ui.dart';

// Hanya ikon status bar, tanpa warna bilah navigasi (sama seperti AppBar).
const _ikonPutih = SystemUiOverlayStyle(
  statusBarBrightness: Brightness.dark,
  statusBarIconBrightness: Brightness.light,
);
const _ikonGelap = SystemUiOverlayStyle(
  statusBarBrightness: Brightness.light,
  statusBarIconBrightness: Brightness.dark,
);

/// Animasi pembuka sekali saat aplikasi dibuka: cincin pelampung terbentuk,
/// pitanya muncul, garpu dan sendok masuk dari samping, lalu tulisan
/// FoodRescue. Sesudah itu memudar ke layar di bawahnya. Tidak diputar bila
/// pengguna mematikan animasi di pengaturan HP.
class IntroLogo extends StatefulWidget {
  const IntroLogo({super.key, required this.child});

  final Widget child;

  @override
  State<IntroLogo> createState() => _IntroLogoState();
}

class _IntroLogoState extends State<IntroLogo> with TickerProviderStateMixin {
  // Logo terbentuk dalam 900 ms (saran Android: di bawah 1 detik), lalu
  // langsung memudar 240 ms.
  static const _lama = Duration(milliseconds: 1200);
  static const _langkahMaks = Duration(milliseconds: 50);

  // Nilainya dimajukan _maju, bukan forward(); controller hanya penyimpan nilai.
  late final _gerak = AnimationController(vsync: this, duration: _lama);
  late final _detak = createTicker(_maju);
  var _sebelum = Duration.zero;
  late final _bentuk = CurvedAnimation(
    parent: _gerak,
    curve: const Interval(0, 0.75),
  );
  late final _tampak = Tween<double>(begin: 1, end: 0).animate(
    CurvedAnimation(
      parent: _gerak,
      curve: const Interval(0.8, 1, curve: Curves.easeOut),
    ),
  );
  var _selesai = false;

  @override
  void initState() {
    super.initState();
    final tanpaAnimasi = WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .disableAnimations;
    if (tanpaAnimasi) {
      _selesai = true;
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _detak.start();
    });
  }

  // Saat aplikasi baru dibuka, HP bisa berhenti menggambar 1-2 detik (logcat:
  // "Skipped 94 frames"). Animasi berbasis waktu akan melompat ke akhir dan
  // tidak pernah terlihat, jadi tiap frame maju paling banyak 50 ms.
  void _maju(Duration sejakMulai) {
    final langkah = sejakMulai - _sebelum;
    _sebelum = sejakMulai;
    final nilai =
        _gerak.value +
        (langkah < _langkahMaks ? langkah : _langkahMaks).inMicroseconds /
            _lama.inMicroseconds;
    if (nilai >= 1) {
      _detak.stop();
      setState(() => _selesai = true);
    } else {
      _gerak.value = nilai;
    }
  }

  @override
  void dispose() {
    _detak.dispose();
    _gerak.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Stack tetap dipakai sesudah selesai supaya isi aplikasi (router) tidak
    // dibangun ulang dan kehilangan keadaannya.
    return Stack(
      children: [
        // Ikon status bar gelap untuk layar tanpa AppBar (misalnya beranda
        // publik); tanpa ini ikon putih dari latar merah terbawa ke sana.
        AnnotatedRegion<SystemUiOverlayStyle>(
          value: _ikonGelap,
          child: widget.child,
        ),
        // Material berwarna di LatarLogo sudah menahan ketukan ke layar di
        // bawahnya; BlockSemantics menyembunyikannya dari pembaca layar.
        if (!_selesai)
          Positioned.fill(
            child: BlockSemantics(
              child: FadeTransition(
                opacity: _tampak,
                child: LatarLogo(gerak: _bentuk),
              ),
            ),
          ),
      ],
    );
  }
}

/// Latar merah dengan tanda dan tulisan FoodRescue di tengah. Dipakai intro
/// (beranimasi) dan SplashScreen (diam, sama dengan bingkai terakhir intro),
/// sehingga peralihan dari intro ke splash tidak bergeser.
class LatarLogo extends StatelessWidget {
  const LatarLogo({super.key, this.gerak, this.bawah});

  /// 0 sampai 1; null berarti logo utuh tanpa animasi.
  final Animation<double>? gerak;

  /// Di bagian bawah layar, tidak menggeser logo (misalnya indikator memuat).
  final Widget? bawah;

  @override
  Widget build(BuildContext context) {
    final animasi = gerak;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _ikonPutih,
      child: Material(
        color: Theme.of(context).colorScheme.primary,
        child: Stack(
          children: [
            Center(
              child: animasi == null
                  ? _logo(context, 1)
                  : AnimatedBuilder(
                      animation: animasi,
                      builder: (context, _) => _logo(context, animasi.value),
                    ),
            ),
            if (bawah case final isi?)
              Align(alignment: const Alignment(0, 0.8), child: isi),
          ],
        ),
      ),
    );
  }

  Widget _logo(BuildContext context, double t) {
    double bagian(double mulai, double akhir, [Curve kurva = Curves.linear]) =>
        kurva.transform(((t - mulai) / (akhir - mulai)).clamp(0.0, 1.0));

    final tema = Theme.of(context);
    final tulisan = bagian(0.6, 1, Easing.emphasizedDecelerate);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox.square(
          key: const Key('tanda-foodrescue'),
          dimension: 120,
          child: CustomPaint(
            painter: _Tanda(
              // Kurva simetris supaya gerakan menggambar lingkaran terlihat;
              // kurva emphasized menyelesaikan ~75% di 100 ms pertama.
              cincin: bagian(0, 0.45, Curves.easeInOutCubic),
              pita: [
                for (var i = 0; i < 4; i++)
                  bagian(0.3 + 0.06 * i, 0.6 + 0.06 * i, Curves.easeOutCubic),
              ],
              alat: bagian(0.45, 0.85, Curves.easeOutBack),
              alatTampak: bagian(0.45, 0.7),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Opacity(
          opacity: tulisan,
          child: Transform.translate(
            offset: Offset(0, 12 * (1 - tulisan)),
            child: Text(
              'FoodRescue',
              style: tema.textTheme.displaySmall?.copyWith(
                color: tema.colorScheme.onPrimary,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Tanda FoodRescue untuk latar merah, sama dengan assets/ikon/latar_depan.svg
/// tanpa transform (koordinat 96 x 96).
class _Tanda extends CustomPainter {
  _Tanda({
    required this.cincin,
    required this.pita,
    required this.alat,
    required this.alatTampak,
  });

  final double cincin;
  final List<double> pita;
  final double alat;
  final double alatTampak;

  static const _kunyit = Color(0xFFF2A516);
  static const _pusat = Offset(48, 48);
  static const _jari = 22.0;
  // stroke-dasharray 22.56 dengan dashoffset 11.28: empat pita berpusat di
  // 0°, 90°, 180°, 270°, masing-masing selebar 22,56 / 22 radian.
  static const _setengahPita = 11.28 / _jari;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 96);
    final kotak = Rect.fromCircle(center: _pusat, radius: _jari);
    final garis = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14;

    canvas.save();
    final skala = 0.85 + 0.15 * cincin;
    canvas
      ..translate(_pusat.dx, _pusat.dy)
      ..scale(skala)
      ..translate(-_pusat.dx, -_pusat.dy);
    if (cincin > 0) {
      canvas.drawArc(
        kotak,
        -math.pi / 2,
        2 * math.pi * cincin,
        false,
        garis..color = _kunyit,
      );
    }
    garis.color = Colors.white;
    for (var i = 0; i < 4; i++) {
      final lebar = _setengahPita * pita[i];
      if (lebar > 0) {
        canvas.drawArc(kotak, i * math.pi / 2 - lebar, 2 * lebar, false, garis);
      }
    }
    canvas.restore();

    if (alatTampak == 0) return;
    final isi = Paint()..color = Colors.white.withValues(alpha: alatTampak);
    RRect batang(double x, double y, double l, double t, double r) =>
        RRect.fromRectAndRadius(Rect.fromLTWH(x, y, l, t), Radius.circular(r));

    canvas
      ..save()
      ..translate(-10 * (1 - alat), 0); // garpu masuk dari kiri
    for (final x in [8.0, 11.8, 15.6]) {
      canvas.drawRRect(batang(x, 16, 2.4, 18, 1.2), isi);
    }
    canvas
      ..drawRRect(batang(8, 29, 10, 9, 4.5), isi)
      ..drawRRect(batang(11.5, 34, 3, 46, 1.5), isi)
      ..restore()
      ..save()
      ..translate(10 * (1 - alat), 0) // sendok masuk dari kanan
      ..drawOval(
        Rect.fromCenter(center: const Offset(83, 26), width: 12, height: 19),
        isi,
      )
      ..drawRRect(batang(81.5, 32, 3, 48, 1.5), isi)
      ..restore();
  }

  @override
  bool shouldRepaint(_Tanda lama) =>
      lama.cincin != cincin ||
      lama.alat != alat ||
      lama.alatTampak != alatTampak ||
      !listEquals(lama.pita, pita);
}
