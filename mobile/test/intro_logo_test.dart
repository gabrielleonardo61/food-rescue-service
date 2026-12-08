import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foodrescue/core/tema.dart';
import 'package:foodrescue/screens/home_screens.dart';
import 'package:foodrescue/widgets/intro_logo.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  var ditekan = 0;

  Widget aplikasi() => MaterialApp(
    theme: buatTema(),
    builder: (context, child) => IntroLogo(child: child!),
    home: Scaffold(
      body: Center(
        child: TextButton(onPressed: () => ditekan++, child: const Text('isi')),
      ),
    ),
  );

  setUp(() => ditekan = 0);

  testWidgets('intro menutup isi, lalu hilang dan isi bisa ditekan', (
    tester,
  ) async {
    final semantik = tester.ensureSemantics();
    await tester.pumpWidget(aplikasi());

    expect(find.byType(LatarLogo), findsOneWidget);
    expect(find.bySemanticsLabel('isi'), findsNothing);
    await tester.tap(find.text('isi'), warnIfMissed: false);
    expect(ditekan, 0);

    await tester.pumpAndSettle();
    expect(find.byType(LatarLogo), findsNothing);
    expect(find.bySemanticsLabel('isi'), findsOneWidget);
    await tester.tap(find.text('isi'));
    expect(ditekan, 1);
    semantik.dispose();
  });

  testWidgets('ikon status bar putih selama intro, gelap sesudahnya', (
    tester,
  ) async {
    await tester.pumpWidget(aplikasi()); // layar isi tidak punya AppBar
    await tester.pump();
    expect(SystemChrome.latestStyle?.statusBarIconBrightness, Brightness.light);

    await tester.pumpAndSettle();
    expect(SystemChrome.latestStyle?.statusBarIconBrightness, Brightness.dark);
  });

  testWidgets('intro dilewati bila animasi dimatikan di HP', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

    await tester.pumpWidget(aplikasi());
    expect(find.byType(LatarLogo), findsNothing);
  });

  testWidgets('jeda frame panjang saat dibuka tidak melompati intro', (
    tester,
  ) async {
    await tester.pumpWidget(aplikasi());
    await tester.pump(); // detak pertama
    await tester.pump(const Duration(seconds: 2)); // HP berhenti menggambar
    expect(find.byType(LatarLogo), findsOneWidget);

    await tester.pumpAndSettle();
    expect(find.byType(LatarLogo), findsNothing);
  });

  testWidgets('akhir intro sama letaknya dengan SplashScreen', (tester) async {
    const tanda = Key('tanda-foodrescue');
    await tester.pumpWidget(aplikasi());
    // Opacity dan geseran tulisan tidak mengubah tata letak, jadi letak tanda
    // selama intro sama dengan di bingkai terakhirnya.
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    final akhirIntro = tester.getRect(find.byKey(tanda));
    await tester.pumpAndSettle();

    await tester.pumpWidget(
      MaterialApp(theme: buatTema(), home: const SplashScreen()),
    );
    expect(tester.getRect(find.byKey(tanda)), akhirIntro);
  });
}
