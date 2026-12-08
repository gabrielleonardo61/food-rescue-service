
import 'package:go_router/go_router.dart';

import 'auth/auth_state.dart';
import 'auth/session.dart';
import 'screens/customer/customer_home_screen.dart';
import 'screens/customer/dampak_screen.dart';
import 'screens/customer/driver_batal_screen.dart';
import 'screens/customer/pesan_screen.dart';
import 'screens/customer/pesanan_screen.dart';
import 'screens/driver/driver_home_screen.dart';
import 'screens/driver/driver_stats_screen.dart';
import 'screens/home_screens.dart';
import 'screens/login_screen.dart';
import 'screens/merchant/merchant_listing_screen.dart';
import 'screens/merchant/merchant_location_screen.dart';
import 'screens/merchant/merchant_menu_screen.dart';
import 'screens/merchant/merchant_orders_screen.dart';
import 'screens/merchant/merchant_production_screen.dart';
import 'screens/merchant/merchant_surplus_screen.dart';
import 'screens/pendaftaran_screen.dart';
import 'screens/register_screen.dart';

/// Aturan akses halaman. Mengembalikan tujuan pengalihan, atau null.
String? redirectFor(
  AuthStatus status,
  UserRole? role,
  String location, {
  String statusAkun = 'aktif',
}) {
  if (status == AuthStatus.loading) {
    return location == '/memuat' ? null : '/memuat';
  }

  if (status == AuthStatus.loggedOut || role == null) {
    const publik = {'/', '/login', '/daftar', '/mitra'};
    return publik.contains(location) ? null : '/';
  }

  final home = '/${role.name}';
  // Akun yang belum diterima hanya boleh melihat status pendaftaran.
  if (role != UserRole.customer && statusAkun != 'aktif') {
    final halamanStatus = '$home/pendaftaran';
    return location == halamanStatus ? null : halamanStatus;
  }
  final allowed = location == home || location.startsWith('$home/');

  return allowed ? null : home;
}

GoRouter createRouter(AuthState auth) => GoRouter(
      refreshListenable: auth,
      redirect: (context, state) => redirectFor(
        auth.status,
        auth.user?.role,
        state.matchedLocation,
        statusAkun: auth.user?.statusAkun ?? 'aktif',
      ),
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
            GoRoute(
              path: 'mitra',
              builder: (context, state) => const PilihMitraScreen(),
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
            GoRoute(
              path: 'listing',
              builder: (context, state) => const MerchantListingScreen(),
            ),
            GoRoute(
              path: 'pesanan',
              builder: (context, state) => const MerchantOrdersScreen(),
            ),
            GoRoute(
              path: 'lokasi',
              builder: (context, state) => const MerchantLocationScreen(),
            ),
            GoRoute(
              path: 'pendaftaran',
              builder: (context, state) =>
                  const StatusPendaftaranScreen(role: 'merchant'),
            ),
          ],
        ),

        // Halaman role lainnya.
        GoRoute(
          path: '/customer',
          builder: (context, state) => const CustomerHomeScreen(),
          routes: [
            GoRoute(
              path: 'pesan/:id',
              builder: (context, state) => PesanScreen(
                listingId: int.tryParse(state.pathParameters['id'] ?? '') ?? 0,
              ),
            ),
            GoRoute(
              path: 'pesanan',
              builder: (context, state) => const PesananScreen(),
            ),
            GoRoute(
              path: 'pesanan/:id/driver-batal',
              builder: (context, state) => DriverBatalScreen(
                pesananId: int.tryParse(state.pathParameters['id'] ?? '') ?? 0,
              ),
            ),
            GoRoute(
              path: 'dampak',
              builder: (context, state) => const DampakScreen(),
            ),
          ],
        ),
        GoRoute(
          path: '/driver',
          builder: (context, state) => const DriverHomeScreen(),
          routes: [
            GoRoute(
              path: 'statistik',
              builder: (context, state) => const DriverStatsScreen(),
            ),
            GoRoute(
              path: 'pendaftaran',
              builder: (context, state) =>
                  const StatusPendaftaranScreen(role: 'driver'),
            ),
          ],
        ),
      ],
    );
