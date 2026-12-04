import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../auth/auth_state.dart';
import 'api_client.dart';

/// Jenis notifikasi yang diketuk; aplikasi membuka halaman yang sesuai.
final jenisDiketuk = ValueNotifier<String?>(null);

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
      onDidReceiveNotificationResponse: (r) => jenisDiketuk.value = r.payload,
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
        payload: pesan.data['jenis'] as String?,
      );
    });
    FirebaseMessaging.onMessageOpenedApp.listen(
      (pesan) => jenisDiketuk.value = pesan.data['jenis'] as String?,
    );
    final awal = await fcm.getInitialMessage();
    if (awal != null) jenisDiketuk.value = awal.data['jenis'] as String?;
  } catch (e) {
    debugPrint('Notifikasi push belum aktif: $e');
  }
}
