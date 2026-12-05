import 'package:flutter/foundation.dart';

import 'auth_repository.dart';
import 'session.dart';
import 'session_storage.dart';

enum AuthStatus { loading, loggedOut, loggedIn }

class AuthState extends ChangeNotifier {
  AuthState({required this.repository, required this.storage});

  final AuthRepository repository;
  final SessionStorage storage;

  AuthStatus _status = AuthStatus.loading;
  Session? _session;

  AuthStatus get status => _status;
  User? get user => _session?.user;
  String? get token => _session?.token;

  /// Dipanggil sekali saat aplikasi dibuka.
  Future<void> restore() async {
    try {
      _session = await storage.read();
    } catch (error) {
      // Data rusak atau tidak bisa didekripsi: anggap belum login.
      debugPrint('Sesi tersimpan tidak bisa dibaca: $error');
      _session = null;
      try {
        await storage.clear();
      } catch (clearError) {
        debugPrint('Sesi rusak tidak bisa dihapus: $clearError');
      }
    }
    _status = _session == null ? AuthStatus.loggedOut : AuthStatus.loggedIn;
    notifyListeners();
  }

  /// Pesan untuk halaman awal setelah sesi berakhir sendiri.
  String? pesanSesi;

  Future<void> login(String email, String password) async {
    await pakaiSesi(await repository.login(email, password));
  }

  Future<void> pakaiSesi(Session session) async {
    await storage.write(session);
    pesanSesi = null;
    _session = session;
    _status = AuthStatus.loggedIn;
    notifyListeners();
  }

  /// Daftar akun customer, lalu langsung masuk.
  Future<void> registerCustomer(
    String nama,
    String email,
    String password,
  ) async {
    await repository.registerCustomer(nama, email, password);
    await login(email, password);
  }

  /// Menyimpan status akun terbaru setelah pendaftaran dikirim.
  Future<void> aturStatusAkun(String status) async {
    final lama = _session;
    if (lama == null) return;
    final baru = Session(token: lama.token, user: lama.user.denganStatus(status));
    await storage.write(baru);
    _session = baru;
    notifyListeners();
  }

  /// Server menolak [tokenDitolak]: keluar tanpa memanggil server lagi.
  Future<void> sesiHabis(String tokenDitolak) async {
    if (_session?.token != tokenDitolak) return;
    _session = null;
    _status = AuthStatus.loggedOut;
    pesanSesi = 'Sesi berakhir, silakan masuk lagi.';
    await storage.clear();
    notifyListeners();
  }

  /// Dijalankan saat token login masih ada, misalnya menghapus token notifikasi.
  Future<void> Function()? sebelumLogout;

  Future<void> logout() async {
    final hook = sebelumLogout;
    if (hook != null) await hook();
    await storage.clear();
    _session = null;
    _status = AuthStatus.loggedOut;
    notifyListeners();
  }
}
