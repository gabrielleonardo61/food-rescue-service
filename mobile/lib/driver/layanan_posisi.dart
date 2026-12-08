import 'dart:async';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:geolocator/geolocator.dart';

import '../auth/session_storage.dart';
import '../core/api_client.dart';
import '../core/config.dart';
import '../core/lokasi.dart';
import 'driver.dart';

/// Selama driver Online, posisinya dikirim tiap 30 detik oleh layanan latar depan
/// Android (dengan notifikasi tetap), juga setelah aplikasi diusap dari daftar
/// aplikasi terbaru. Status Online sendiri tersimpan di server, jadi tetap Online
/// walau layanan ini berhenti (HP mati, aplikasi dimatikan paksa, keluar akun).
Future<void> aturKirimPosisi(bool aktif) async {
  final layanan = FlutterBackgroundService();
  if (!aktif) {
    layanan.invoke('berhenti');
    return;
  }
  if (await layanan.isRunning()) return;
  // Android 14 menghentikan aplikasi jika layanan lokasi dimulai tanpa izin lokasi.
  final izin = await Geolocator.checkPermission();
  if (izin == LocationPermission.denied ||
      izin == LocationPermission.deniedForever) {
    return;
  }
  await layanan.configure(
    androidConfiguration: AndroidConfiguration(
      onStart: kirimPosisiLatar,
      autoStart: false,
      autoStartOnBoot: false,
      isForegroundMode: true,
      initialNotificationTitle: 'FoodRescue: Anda Online',
      initialNotificationContent:
          'Posisi dikirim supaya tawaran pesanan tetap masuk.',
      foregroundServiceTypes: [AndroidForegroundType.location],
    ),
    iosConfiguration: IosConfiguration(autoStart: false),
  );
  await layanan.startService();
}

/// Isi layanan latar depan; berjalan di isolate sendiri, terpisah dari layar.
/// Berhenti hanya lewat stopSelf(): selain itu plugin menyalakannya lagi.
@pragma('vm:entry-point')
Future<void> kirimPosisiLatar(ServiceInstance layanan) async {
  DartPluginRegistrant.ensureInitialized();
  layanan.on('berhenti').listen((_) => layanan.stopSelf());
  final sesi = SecureSessionStorage();
  final api = ApiClient(
    baseUrl: apiBaseUrl,
    readToken: () async => (await sesi.read())?.token,
  );

  Future<void> kirim() async {
    try {
      if (await sesi.read() == null) {
        await layanan.stopSelf(); // keluar akun: status Online tetap di server
        return;
      }
      await kirimPosisi(api, await posisiSaya());
    } on ApiException catch (e) {
      // 400: sudah Offline (posisi ditolak); 401/403: sesi atau akun tidak berlaku.
      if (const [400, 401, 403].contains(e.statusCode)) {
        await layanan.stopSelf();
      }
    } catch (e) {
      debugPrint('Posisi belum terkirim, dicoba lagi 30 detik lagi: $e');
    }
  }

  await kirim();
  Timer.periodic(const Duration(seconds: 30), (_) => kirim());
}
