/// Cerminan pendaftaran_service.periode_pendaftaran untuk tampilan, sampai
/// endpoint dari Peran 2 tersedia. Buka 1-14 Januari, April, Juli, Oktober.
class Periode {
  const Periode(this.buka, this.bukaBerikutnya);

  final bool buka;
  final DateTime bukaBerikutnya;
}

Periode periodePendaftaran(DateTime tanggal) {
  final bulanAwal = (tanggal.month - 1) ~/ 3 * 3 + 1;
  return Periode(
    tanggal.month == bulanAwal && tanggal.day <= 14,
    DateTime(tanggal.year, bulanAwal + 3),
  );
}
