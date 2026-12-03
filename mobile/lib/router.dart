
import 'package:go_router/go_router.dart';

import 'auth/auth_state.dart';
import 'auth/session.dart';
import 'screens/customer/customer_home_screen.dart';
import 'screens/home_screens.dart';
import 'screens/login_screen.dart';
import 'screens/merchant/merchant_menu_screen.dart';
import 'screens/merchant/merchant_production_screen.dart';
import 'screens/merchant/merchant_surplus_screen.dart';
import 'screens/register_screen.dart';

/// Aturan akses halaman. Mengembalikan tujuan pengalihan, atau null.
String? redirectFor(AuthStatus status, UserRole? role, String location) {
  if (status == AuthStatus.loading) {
    return location == '/memuat' ? null : '/memuat';
  }

  if (status == AuthStatus.loggedOut || role == null) {
    const publik = {'/', '/login', '/daftar'};
    return publik.contains(location) ? null : '/';
  }

  final home = '/${role.name}';
  final allowed = location == home || location.startsWith('$home/');

  return allowed ? null : home;
}

GoRouter createRouter(AuthState auth) => GoRouter(
      refreshListenable: auth,
      redirect: (context, state) =>
          redirectFor(auth.status, auth.user?.role, state.matchedLocation),
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => const PublicHomeScreen(),
          routes: [
            GoRoute(
              path: 'login',
              builder: (context, state) => const LoginScreen(),
            ),
            GoRoute(
              path: 'daftar',
              builder: (context, state) => const RegisterScreen(),
            ),
          ],
        ),
        GoRoute(
          path: '/memuat',
          builder: (context, state) => const SplashScreen(),
        ),

        // Halaman merchant dan halaman turunannya.
        GoRoute(
          path: '/merchant',
          builder: (context, state) =>
              const RoleHomeScreen(role: UserRole.merchant),
          routes: [
            GoRoute(
              path: 'menu',
              builder: (context, state) => const MerchantMenuScreen(),
            ),
            GoRoute(
              path: 'produksi',
              builder: (context, state) =>
                  const MerchantProductionScreen(),
            ),
            GoRoute(
              path: 'surplus',
              builder: (context, state) => const MerchantSurplusScreen(),
            ),
          ],
        ),

        // Halaman role lainnya.
        GoRoute(
          path: '/customer',
          builder: (context, state) => const CustomerHomeScreen(),
        ),
        GoRoute(
          path: '/driver',
          builder: (context, state) =>
              const RoleHomeScreen(role: UserRole.driver),
        ),
      ],
    );
