import 'dart:math' as math;

import '../core/api_client.dart';
import '../core/lokasi.dart';
import '../core/polyline.dart';
import '../customer/pesanan.dart' show daftarDari;
import 'driver.dart' show kilometer;

/// Lebih jauh dari ini dari garis rute = driver keluar jalur.
const batasKeluarJalurMeter = 50.0;

/// Satu langkah rute navigasi. [instruksi] menjelaskan belokan di awal langkah.
class LangkahNavigasi {
  const LangkahNavigasi({
    required this.instruksi,
    required this.jarakMeter,
    required this.titik,
  });

  final String instruksi;
  final int jarakMeter;
  final List<List<double>> titik; // [lat, lng] dari polyline
}

/// Rute tercepat dari posisi driver ke tujuan tugasnya (GET /driver/navigasi),
/// atau null jika driver sudah tidak membawa tugas.
Future<List<LangkahNavigasi>?> ambilNavigasi(
  ApiClient api,
  Titik posisi,
) async {
  final data = await api.get(
    Uri(
      path: '/driver/navigasi',
      queryParameters: {'lat': '${posisi.lat}', 'lng': '${posisi.lng}'},
    ).toString(),
  );
  if (data == null) return null;
  return [
    for (final l in daftarDari((data as Map)['langkah']))
      LangkahNavigasi(
        instruksi: l['instruksi'] as String? ?? '',
        jarakMeter: l['jarak_meter'] as int? ?? 0,
        titik: bacaPolyline(l['polyline'] as String? ?? ''),
      ),
  ];
}

typedef Arah = ({String petunjuk, double sisaMeter, double jarakDariRute});

/// Petunjuk untuk driver di [posisi]: belokan berikutnya dan jaraknya, sisa jarak
/// ke tujuan, dan jarak driver dari garis rute. Null jika rute tanpa titik.
Arah? arahDari(List<LangkahNavigasi> rute, Titik posisi) {
  // Proyeksi datar berpusat di posisi (meter); cukup teliti untuk jarak dalam kota.
  final kx = 111320 * math.cos(posisi.lat * math.pi / 180);
  const ky = 110540.0;
  (double, double) xy(List<double> p) =>
      ((p[1] - posisi.lng) * kx, (p[0] - posisi.lat) * ky);
  double panjang((double, double) a, (double, double) b) =>
      math.sqrt(math.pow(b.$1 - a.$1, 2) + math.pow(b.$2 - a.$2, 2));

  ({int langkah, int ruas, (double, double) dekat, double jarak})? terbaik;
  for (var i = 0; i < rute.length; i++) {
    final t = rute[i].titik.map(xy).toList();
    for (var j = 0; j < t.length; j++) {
      // Ruas t[j]..t[j+1]; titik terakhir dihitung sebagai ruas sepanjang 0.
      final a = t[j];
      final b = j + 1 < t.length ? t[j + 1] : a;
      final dx = b.$1 - a.$1;
      final dy = b.$2 - a.$2;
      final kuadrat = dx * dx + dy * dy;
      final u = kuadrat == 0
          ? 0.0
          : ((-a.$1 * dx - a.$2 * dy) / kuadrat).clamp(0.0, 1.0);
      final dekat = (a.$1 + u * dx, a.$2 + u * dy);
      final jarak = panjang((0, 0), dekat);
      if (terbaik == null || jarak < terbaik.jarak) {
        terbaik = (langkah: i, ruas: j, dekat: dekat, jarak: jarak);
      }
    }
  }
  if (terbaik == null) return null;

  final t = rute[terbaik.langkah].titik.map(xy).toList();
  var sisaLangkah = 0.0;
  var dari = terbaik.dekat;
  for (var j = terbaik.ruas + 1; j < t.length; j++) {
    sisaLangkah += panjang(dari, t[j]);
    dari = t[j];
  }
  final berikut = terbaik.langkah + 1;
  final jarak = jarakSingkat(sisaLangkah);
  return (
    // Instruksi langkah berikutnya = belokan di ujung langkah sekarang.
    petunjuk: berikut < rute.length
        ? 'Dalam $jarak: ${rute[berikut].instruksi}'
        : 'Tujuan dalam $jarak',
    sisaMeter:
        sisaLangkah +
        rute.skip(berikut).fold(0.0, (total, l) => total + l.jarakMeter),
    jarakDariRute: terbaik.jarak,
  );
}

/// 60 m, 950 m, 1,2 km.
String jarakSingkat(double meter) =>
    meter < 1000 ? '${(meter / 10).round() * 10} m' : kilometer(meter.round());
