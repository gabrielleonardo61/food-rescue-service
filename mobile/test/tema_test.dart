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
}
