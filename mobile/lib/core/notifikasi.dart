import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../auth/auth_state.dart';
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
    'tawaran_baru' => '/driver',
    _ => null,
  };
}

/// Notifikasi push. Tanpa google-services.json fitur ini diam saja.
Future<void> mulaiNotifikasi(ApiClient api, AuthState auth) async {
  try {
    await Firebase.initializeApp();
    final fcm = FirebaseMessaging.instance;
    await fcm.requestPermission();

    final lokal = FlutterLocalNotificationsPlugin();
    await lokal.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
      onDidReceiveNotificationResponse: (r) =>
          notifikasiDiketuk.value = r.payload,
    );

    Future<void> daftarkan() async {
      if (auth.status != AuthStatus.loggedIn) return;
      try {
        final token = await fcm.getToken();
        if (token != null) await api.put('/perangkat', {'token': token});
      } catch (e) {
        debugPrint('Token notifikasi belum terkirim: $e');
      }
    }

    auth.sebelumLogout = () async {
      try {
        final token = await fcm.getToken();
        if (token != null) await api.delete('/perangkat', {'token': token});
      } catch (e) {
        debugPrint('Token notifikasi belum terhapus: $e');
      }
    };
    auth.addListener(daftarkan);
    fcm.onTokenRefresh.listen((_) => daftarkan());
    await daftarkan();

    FirebaseMessaging.onMessage.listen((pesan) {
      final n = pesan.notification;
      if (n == null) return;
      lokal.show(
        id: pesan.hashCode,
        title: n.title,
        body: n.body,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'pesanan',
            'Pesanan',
            importance: Importance.max,
            priority: Priority.high,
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
