
import '../core/api_client.dart';
import 'session.dart';

abstract class AuthRepository {
  Future<Session> login(String email, String password);
}

class ApiAuthRepository implements AuthRepository {
  ApiAuthRepository(this._apiClient);

  final ApiClient _apiClient;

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
