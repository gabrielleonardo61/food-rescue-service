import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/lokasi.dart';

/// Isi penting dari poin_service.get_tawaran.
class Tawaran {
  const Tawaran({
    required this.namaMenu,
    required this.jumlah,
    required this.namaMerchant,
    required this.alamatMerchant,
    required this.alamatAntar,
    required this.pendapatan,
    required this.beratTotalGram,
    required this.ruas,
    required this.merchant,
    required this.customer,
    this.polylines = const [],
  });

  final String namaMenu;
  final int jumlah;
  final String namaMerchant;
  final String alamatMerchant;
  final String alamatAntar;
  final int pendapatan;
  final int? beratTotalGram;
  final List<String> ruas;
  final Titik merchant;
  final Titik customer;
  final List<String> polylines;
}

const tawaranContoh = Tawaran(
  namaMenu: 'Nasi Ayam',
  jumlah: 2,
  namaMerchant: 'Warung Contoh',
  alamatMerchant: 'Stasiun UI',
  alamatAntar: 'Asrama UI',
  pendapatan: 7200,
  beratTotalGram: 700,
  ruas: ['Ke merchant: 1,2 km, 5 menit', 'Ke customer: 2,0 km, 8 menit'],
  merchant: Titik('Merchant', -6.3611, 106.8317),
  customer: Titik('Customer', -6.3488, 106.8296),
);

enum TahapTugas { tidakAda, keMerchant, keCustomer }

class Riwayat {
  const Riwayat(this.namaMenu, this.selesai, this.pendapatan);

  final String namaMenu;
  final bool selesai;
  final int pendapatan;
}

/// Data contoh di memori sampai endpoint driver tersedia.
class DriverContoh extends ChangeNotifier {
  static const batasDetik = 30;
  static const kodeContoh = 'DRV567';

  bool online = false;
  Tawaran? tawaran;
  int sisaDetik = 0;
  TahapTugas tahap = TahapTugas.tidakAda;
  Tawaran? tugas;
  final List<Riwayat> riwayat = [];
  double totalKm = 0;
  double dampakKg = 0;
  Timer? _hitungMundur;

  int get pendapatan => riwayat.fold(0, (a, r) => a + r.pendapatan);

  void aturOnline(bool nilai) {
    online = nilai;
    if (!nilai) _tutupTawaran();
    notifyListeners();
  }

  void munculkanTawaran() {
    if (!online || tahap != TahapTugas.tidakAda) return;
    _hitungMundur?.cancel();
    tawaran = tawaranContoh;
    sisaDetik = batasDetik;
    _hitungMundur = Timer.periodic(const Duration(seconds: 1), (_) {
      sisaDetik--;
      if (sisaDetik <= 0) _tutupTawaran();
      notifyListeners();
    });
    notifyListeners();
  }

  void terima() {
    if (tawaran == null) return;
    tugas = tawaran;
    tahap = TahapTugas.keMerchant;
    _tutupTawaran();
    notifyListeners();
  }

  void lewati() {
    _tutupTawaran();
    notifyListeners();
  }

  void merchantMemverifikasi() {
    if (tahap != TahapTugas.keMerchant) return;
    tahap = TahapTugas.keCustomer;
    notifyListeners();
  }

  /// Di luar 100 m dari titik antar berarti gagal terkirim.
  bool tandaiTerkirim(double jarakKeTitikMeter) {
    final t = tugas;
    if (t == null || tahap != TahapTugas.keCustomer) return false;
    final selesai = jarakKeTitikMeter <= 100;
    riwayat.insert(0, Riwayat(t.namaMenu, selesai, selesai ? t.pendapatan : 0));
    if (selesai) {
      totalKm += 3.2;
      dampakKg += (t.beratTotalGram ?? 0) / 1000;
    }
    _akhiriTugas();
    return selesai;
  }

  void batalkanTugas() => _akhiriTugas();

  void _akhiriTugas() {
    tugas = null;
    tahap = TahapTugas.tidakAda;
    notifyListeners();
  }

  void _tutupTawaran() {
    _hitungMundur?.cancel();
    _hitungMundur = null;
    tawaran = null;
    sisaDetik = 0;
  }

  @override
  void dispose() {
    _hitungMundur?.cancel();
    super.dispose();
  }
}
