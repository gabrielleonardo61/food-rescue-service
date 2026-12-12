import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foodrescue/core/tema.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('segmen yang tidak dipilih tidak berwarna merah', (tester) async {
    final tema = buatTema();
    await tester.pumpWidget(
      MaterialApp(
        theme: tema,
        home: Scaffold(
          body: SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'ambil', label: Text('Ambil sendiri')),
              ButtonSegment(value: 'antar', label: Text('Diantar')),
            ],
            selected: const {'antar'},
            onSelectionChanged: (_) {},
          ),
        ),
      ),
    );

    Color? warna(String teks) => tester
        .widget<RichText>(
          find.descendant(of: find.text(teks), matching: find.byType(RichText)),
        )
        .text
        .style
        ?.color;

    expect(warna('Ambil sendiri'), tema.colorScheme.onSurface);
    expect(warna('Diantar'), tema.colorScheme.onPrimaryContainer);
  });

  testWidgets('setiap bobot huruf tema ada file fontnya', (tester) async {
    final manifest =
        jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
    final keluarga = manifest.cast<Map<String, dynamic>>().firstWhere(
      (f) => f['family'] == 'PlusJakartaSans',
    );
    final bobot = {
      for (final f in (keluarga['fonts'] as List).cast<Map<String, dynamic>>())
        f['weight'] ?? 400,
    };

    final t = buatTema().textTheme;
    for (final gaya in [
      t.displaySmall,
      t.headlineSmall,
      t.titleLarge,
      t.titleMedium,
      t.bodyLarge,
      t.bodyMedium,
      t.labelLarge,
      t.labelSmall,
    ]) {
      expect(gaya!.fontFamily, 'PlusJakartaSans');
      expect(bobot, contains(gaya.fontWeight!.value));
    }
    // FontWeight.w600 dipakai langsung di satu widget, di luar tema.
    expect(bobot, contains(600));
  });

  testWidgets('logo punya versi untuk layar 2x dan 3x', (tester) async {
    final aset = await AssetManifest.loadFromAssetBundle(rootBundle);
    final rasio = aset
        .getAssetVariants('assets/logo/logo.png')!
        .map((v) => v.targetDevicePixelRatio);
    expect(rasio, containsAll([2.0, 3.0]));
  });
}
