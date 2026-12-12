import 'package:material_ui/material_ui.dart';

// Nilai di berkas ini mengikuti Design System FoodRescue (tokens.json).
// Ubah token di sana lebih dulu, lalu samakan di sini.
const _merah = Color(0xFFD23B2A); // primary
const _merahTekan = Color(0xFF9E2A1F); // primary-pressed: tombol garis dan teks
const _latar = Color(0xFFFFF8F5); // surface
const _isian = Color(0xFFF7EDE9); // surface-muted
const _tinta = Color(0xFF231917); // on-surface
const _garis = Color(0xFF8E7D78); // outline
const _garisLembut = Color(0xFFE3D4CF); // outline-variant
const _galat = Color(0xFFA8123E); // error

const _sudutTombol = RoundedRectangleBorder(
  borderRadius: BorderRadius.all(Radius.circular(12)),
);

/// Tema aplikasi. Dibuat ulang di setiap `build` (bukan variabel global),
/// supaya perubahan tema ikut tampil saat hot reload.
ThemeData buatTema() {
  final skema = ColorScheme.fromSeed(
    seedColor: _merah,
    primary: _merah,
    onPrimary: Colors.white,
    primaryContainer: const Color(0xFFFFE2DB),
    onPrimaryContainer: const Color(0xFF7A1B10),
    secondary: const Color(0xFFF2A516),
    onSecondary: const Color(0xFF3A2600),
    secondaryContainer: const Color(0xFFFFF1CC),
    onSecondaryContainer: const Color(0xFF3A2600),
    tertiary: const Color(0xFF2F7D4F),
    onTertiary: Colors.white,
    tertiaryContainer: const Color(0xFFDCF2E3),
    onTertiaryContainer: const Color(0xFF14532D),
    error: _galat,
    onError: Colors.white,
    errorContainer: const Color(0xFFFFE0E6),
    onErrorContainer: const Color(0xFF6E0A26),
    surface: _latar,
    onSurface: _tinta,
    onSurfaceVariant: const Color(0xFF5E504C),
    // Kartu, lembar bawah, menu, dan NavigationBar membaca slot container:
    // dibuat putih supaya tidak memakai warna turunan seed yang kemerahan.
    surfaceContainerLowest: Colors.white,
    surfaceContainerLow: Colors.white,
    surfaceContainer: Colors.white,
    surfaceContainerHigh: _isian,
    surfaceContainerHighest: _isian,
    outline: _garis,
    outlineVariant: _garisLembut,
    inverseSurface: const Color(0xFF362F2D),
    onInverseSurface: const Color(0xFFFBEEEB),
    surfaceTint: Colors.transparent,
  );
  final dasar = ThemeData(colorScheme: skema, fontFamily: 'PlusJakartaSans');
  final teks = _teks(dasar.textTheme);

  return dasar.copyWith(
    textTheme: teks,
    appBarTheme: AppBarThemeData(
      backgroundColor: _latar,
      foregroundColor: _tinta,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 1,
      shadowColor: const Color(0x33231917),
      titleTextStyle: teks.titleLarge,
    ),
    cardTheme: const CardThemeData(
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      shadowColor: Color(0x40231917),
      elevation: 2,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(16)),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 48),
        shape: _sudutTombol,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: _merahTekan,
        minimumSize: const Size(64, 48),
        shape: _sudutTombol,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: _merahTekan,
        minimumSize: const Size(64, 48),
        shape: _sudutTombol,
      ),
    ),
    // Garis per keadaan (normal, fokus, galat, nonaktif) mengalahkan
    // `border: OutlineInputBorder()` yang ditulis di layar, jadi semua
    // kolom isian tampil sama.
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: _isian,
      border: _bingkai(_garis),
      enabledBorder: _bingkai(_garis),
      focusedBorder: _bingkai(_merah, 2),
      errorBorder: _bingkai(_galat),
      focusedErrorBorder: _bingkai(_galat, 2),
      disabledBorder: _bingkai(_garisLembut),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      // foregroundColor wajib diisi: tanpa itu segmen yang tidak dipilih
      // jatuh ke warna bawaan TextButton (merah) dan tampak seperti aktif.
      style: SegmentedButton.styleFrom(
        foregroundColor: skema.onSurface,
        selectedBackgroundColor: skema.primaryContainer,
        selectedForegroundColor: skema.onPrimaryContainer,
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      linearTrackColor: skema.primaryContainer,
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(12)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(24)),
      ),
      titleTextStyle: teks.titleLarge,
    ),
    datePickerTheme: const DatePickerThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
    ),
  );
}

// Skala huruf Design System. Jarak antarhuruf bawaan Material (0,1-0,5)
// terlalu renggang untuk Plus Jakarta Sans, jadi dibuat 0 seperti di desain.
// DropdownButtonFormField memakai titleMedium bila tidak diberi `style`,
// jadi tiap dropdown diberi bodyLarge supaya sama dengan kolom isian.
TextTheme _teks(TextTheme t) => t.copyWith(
  displaySmall: t.displaySmall?.copyWith(
    fontSize: 32,
    height: 40 / 32,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.5,
  ),
  headlineSmall: t.headlineSmall?.copyWith(
    fontSize: 24,
    height: 32 / 24,
    fontWeight: FontWeight.w700,
  ),
  titleLarge: t.titleLarge?.copyWith(
    fontSize: 20,
    height: 28 / 20,
    fontWeight: FontWeight.w700,
  ),
  titleMedium: t.titleMedium?.copyWith(
    fontSize: 16,
    height: 24 / 16,
    fontWeight: FontWeight.w700,
    letterSpacing: 0,
  ),
  bodyLarge: t.bodyLarge?.copyWith(
    fontSize: 16,
    height: 24 / 16,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
  ),
  bodyMedium: t.bodyMedium?.copyWith(
    fontSize: 14,
    height: 20 / 14,
    fontWeight: FontWeight.w500,
    letterSpacing: 0,
  ),
  labelLarge: t.labelLarge?.copyWith(
    fontSize: 14,
    height: 20 / 14,
    fontWeight: FontWeight.w700,
    letterSpacing: 0,
  ),
  labelSmall: t.labelSmall?.copyWith(
    fontSize: 12,
    height: 16 / 12,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.2,
  ),
);

OutlineInputBorder _bingkai(Color warna, [double tebal = 1]) =>
    OutlineInputBorder(
      borderRadius: const BorderRadius.all(Radius.circular(8)),
      borderSide: BorderSide(color: warna, width: tebal),
    );
