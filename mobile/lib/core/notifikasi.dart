import 'dart:ui' show Color;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../auth/auth_state.dart';
import '../auth/session.dart';
import 'api_client.dart';

/// Notifikasi yang diketuk sebagai "jenis:order_id"; aplikasi membuka
/// halaman yang sesuai.
final notifikasiDiketuk = ValueNotifier<String?>(null);

String? isiNotifikasi(Map<String, dynamic> data) {
  final jenis = data['jenis'];
  return jenis == null ? null : '$jenis:${data['order_id'] ?? ''}';
}

/// Halaman tujuan sebuah notifikasi, atau null.
String? tujuanNotifikasi(String? isi) {
  if (isi == null) return null;
  final bagian = isi.split(':');
  final orderId = bagian.length > 1 ? int.tryParse(bagian[1]) : null;
  return switch (bagian.first) {
    'driver_batal' when orderId != null =>
      '/customer/pesanan/$orderId/driver-batal',
    'driver_batal' || 'tanpa_jawaban' || 'tanpa_driver' => '/customer/pesanan',
    'pesanan_masuk' ||
    'driver_tiba' ||
    'pesanan_selesai' => '/merchant/pesanan',
    'tawaran_baru' || 'kode_terverifikasi' || 'antar_selesai' => '/driver',
    _ => null,
  };
}

// Id ini juga ditulis di AndroidManifest (default_notification_channel_id).
const _saluranId = 'pesanan';
const _saluran = AndroidNotificationChannel(
  _saluranId,
  'Pesanan',
  importance: Importance.max,
);

/// Notifikasi push. Tanpa google-services.json fitur ini diam saja.
Future<void> mulaiNotifikasi(ApiClient api, AuthState auth) async {
  try {
    await Firebase.initializeApp();
    final fcm = FirebaseMessaging.instance;
    await fcm.requestPermission();

    final lokal = FlutterLocalNotificationsPlugin();
    await lokal.initialize(
      settings: const InitializationSettings(
        // Ikon kecil notifikasi harus putih transparan; ikon aplikasi jadi kotak putih.
        android: AndroidInitializationSettings('@drawable/ic_notifikasi'),
      ),
      onDidReceiveNotificationResponse: (r) =>
          notifikasiDiketuk.value = r.payload,
    );
    // Dibuat sejak awal supaya push saat aplikasi tertutup juga memakainya
    // (default_notification_channel_id di AndroidManifest).
    await lokal
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(_saluran);

    const penyimpanan = FlutterSecureStorage();
    // FID terakhir HP ini, disimpan karena belum pasti onRegistered muncul
    // setiap kali aplikasi dibuka.
    var fid = await penyimpanan.read(key: 'fcm_fid');

    Future<void> daftarkan() async {
      final id = fid;
      if (id == null || auth.status != AuthStatus.loggedIn) return;
      try {
        await api.put('/perangkat', {'token': id});
      } catch (e) {
        debugPrint('Perangkat notifikasi belum terkirim: $e');
      }
    }

    auth.sebelumLogout = () async {
      // Driver tetap Online setelah keluar akun, jadi notifikasi tawaran tetap
      // masuk ke HP ini; FID pindah ke akun berikutnya yang login di HP ini.
      final id = fid;
      if (auth.user?.role == UserRole.driver || id == null) return;
      try {
        await api.delete('/perangkat', {'token': id});
      } catch (e) {
        debugPrint('Perangkat notifikasi belum terhapus: $e');
      }
    };
    auth.addListener(daftarkan);
    fcm.onRegistered.listen((id) async {
      fid = id;
      await penyimpanan.write(key: 'fcm_fid', value: id);
      await daftarkan();
    });
    await daftarkan(); // FID dari pembukaan sebelumnya
    await fcm.register(); // sesudah listen, supaya FID pertama tidak terlewat

    FirebaseMessaging.onMessage.listen((pesan) {
      final n = pesan.notification;
      if (n == null) return;
      lokal.show(
        id: pesan.hashCode,
        title: n.title,
        body: n.body,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            _saluranId,
            'Pesanan',
            importance: Importance.max,
            priority: Priority.high,
            color: Color(0xFFD23B2A), // merah merek, sama dengan push FCM
          ),
        ),
        payload: isiNotifikasi(pesan.data),
      );
    });
    FirebaseMessaging.onMessageOpenedApp.listen(
      (pesan) => notifikasiDiketuk.value = isiNotifikasi(pesan.data),
    );
    final awal = await fcm.getInitialMessage();
    if (awal != null) notifikasiDiketuk.value = isiNotifikasi(awal.data);
  } catch (e) {
    debugPrint('Notifikasi push belum aktif: $e');
  }
}
