
import '../core/api_client.dart';
import 'session.dart';

/// Hasil penilaian form pendaftaran merchant atau driver.
class HasilPendaftaran {
  const HasilPendaftaran(this.status, this.alasan);

  factory HasilPendaftaran.fromJson(Map<String, dynamic> json) =>
      HasilPendaftaran(
        json['status'] as String,
        (json['alasan'] as List).cast<String>(),
      );

  final String status;
  final List<String> alasan;

  bool get diterima => status == 'diterima';
}

abstract class AuthRepository {
  Future<Session> login(String email, String password);
  Future<void> registerCustomer(String nama, String email, String password);

  /// Membuat akun merchant/driver sekaligus mengirim formnya.
  Future<(Session, HasilPendaftaran)> daftarMitra({
    required String nama,
    required String email,
    required String password,
    required String role,
    required Map<String, Object?> form,
  });

  /// Akun merchant/driver yang sudah login mengirim form lagi.
  Future<HasilPendaftaran> kirimPendaftaran(Map<String, Object?> form);
}

class ApiAuthRepository implements AuthRepository {
  ApiAuthRepository(this._apiClient);

  final ApiClient _apiClient;

  @override
  Future<void> registerCustomer(
    String nama,
    String email,
    String password,
  ) async {
    await _apiClient.post('/auth/register', {
      'nama': nama.trim(),
      'email': email.trim().toLowerCase(),
      'password': password,
      'role': 'customer',
    });
  }

  @override
  Future<Session> login(String email, String password) async {
    final response = await _apiClient.post('/auth/login', {
      'email': email.trim().toLowerCase(),
      'password': password,
    });
    return _sesi(response);
  }

  @override
  Future<(Session, HasilPendaftaran)> daftarMitra({
    required String nama,
    required String email,
    required String password,
    required String role,
    required Map<String, Object?> form,
  }) async {
    final response = await _apiClient.post('/auth/daftar-mitra', {
      'nama': nama.trim(),
      'email': email.trim().toLowerCase(),
      'password': password,
      'role': role,
      'form': form,
    });
    return (_sesi(response), _hasil((response as Map)['pendaftaran']));
  }

  @override
  Future<HasilPendaftaran> kirimPendaftaran(Map<String, Object?> form) async =>
      _hasil(await _apiClient.post('/pendaftaran', {'form': form}));

  HasilPendaftaran _hasil(Object? data) {
    try {
      return HasilPendaftaran.fromJson(Map<String, dynamic>.from(data as Map));
    } catch (_) {
      throw const ApiException('Hasil pendaftaran dari server tidak valid.');
    }
  }

  Session _sesi(Object? response) {
    if (response is! Map<String, dynamic>) {
      throw const ApiException('Format respons login tidak valid.');
    }

    final token = response['access_token'];
    final userData = response['user'];

    if (token is! String || userData is! Map<String, dynamic>) {
      throw const ApiException('Data login dari server tidak lengkap.');
    }

    try {
      final user = User.fromJson(userData);
      return Session(token: token, user: user);
    } catch (_) {
      throw const ApiException('Data pengguna dari server tidak valid.');
    }
  }
}
