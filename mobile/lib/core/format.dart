String rupiah(int nilai) {
  final teks = nilai.toString();
  final hasil = StringBuffer();
  for (var i = 0; i < teks.length; i++) {
    hasil.write(teks[i]);
    final sisa = teks.length - i - 1;
    if (sisa > 0 && sisa % 3 == 0) hasil.write('.');
  }
  return 'Rp$hasil';
}

String tanggalIso(DateTime t) =>
    '${t.year}-${t.month.toString().padLeft(2, '0')}-'
    '${t.day.toString().padLeft(2, '0')}';
