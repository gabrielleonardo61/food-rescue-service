/// Membaca polyline terenkode Google menjadi pasangan [lat, lng].
List<List<double>> bacaPolyline(String teks) {
  final titik = <List<double>>[];
  var i = 0;
  var lat = 0;
  var lng = 0;

  int bacaNilai() {
    var geser = 0;
    var hasil = 0;
    int byte;
    do {
      if (i >= teks.length) throw const FormatException('Polyline terpotong.');
      byte = teks.codeUnitAt(i++) - 63;
      hasil |= (byte & 0x1f) << geser;
      geser += 5;
    } while (byte >= 0x20);
    return (hasil & 1) != 0 ? ~(hasil >> 1) : hasil >> 1;
  }

  while (i < teks.length) {
    lat += bacaNilai();
    lng += bacaNilai();
    titik.add([lat / 1e5, lng / 1e5]);
  }
  return titik;
}
