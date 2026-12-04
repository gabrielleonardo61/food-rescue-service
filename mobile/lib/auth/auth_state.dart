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

  Future<void> login(String email, String password) async {
    final session = await repository.login(email, password);
    await storage.write(session);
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
