
import '../core/api_client.dart';
import 'session.dart';

abstract class AuthRepository {
  Future<Session> login(String email, String password);
  Future<void> registerCustomer(String nama, String email, String password);
}

class ApiAuthRepository implements AuthRepository {
  ApiAuthRepository(this._apiClient);

  final ApiClient _apiClient;

  /// Endpoint ini dibuat Peran 3; selama belum ada, server membalas 404.
  @override
  Future<void> registerCustomer(
    String nama,
    String email,
    String password,
  ) async {
    try {
      await _apiClient.post('/auth/register', {
        'nama': nama.trim(),
        'email': email.trim().toLowerCase(),
        'password': password,
        'role': 'customer',
      });
    } on ApiException catch (error) {
      if (error.statusCode == 404) {
        throw const ApiException('Pendaftaran belum tersedia di server.');
      }
      rethrow;
    }
  }

  @override
  Future<Session> login(String email, String password) async {
    final response = await _apiClient.post('/auth/login', {
      'email': email.trim().toLowerCase(),
      'password': password,
    });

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
