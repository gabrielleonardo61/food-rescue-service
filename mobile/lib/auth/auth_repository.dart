import '../core/api_client.dart';
import 'session.dart';

abstract class AuthRepository {
  Future<Session> login(String email, String password);
}

/// Data palsu sampai endpoint login dari Peran 3 siap.
/// Akunnya mengikuti database/seed.py.
class FakeAuthRepository implements AuthRepository {
  static const _users = [
    User(
      id: 1,
      nama: 'Merchant Demo',
      email: 'merchant@demo.com',
      role: UserRole.merchant,
    ),
    User(
      id: 2,
      nama: 'Dimas',
      email: 'customer1@demo.com',
      role: UserRole.customer,
    ),
    User(
      id: 4,
      nama: 'Budi',
      email: 'driver1@demo.com',
      role: UserRole.driver,
    ),
  ];

  @override
  Future<Session> login(String email, String password) async {
    final normalized = email.trim().toLowerCase();
    for (final user in _users) {
      if (user.email == normalized && password == 'password123') {
        return Session(token: 'palsu-${user.id}', user: user);
      }
    }
    throw const ApiException('Email atau password salah.', statusCode: 401);
  }
}
