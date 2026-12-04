import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'auth/auth_state.dart';
import 'core/api_client.dart';
import 'core/notifikasi.dart';
import 'customer/pesanan.dart';
import 'driver/driver.dart';
import 'merchant/toko.dart';
import 'router.dart';

class FoodRescueApp extends StatefulWidget {
  const FoodRescueApp({
    super.key,
    required this.auth,
    required this.apiClient,
  });

  final AuthState auth;
  final ApiClient apiClient;

  @override
  State<FoodRescueApp> createState() => _FoodRescueAppState();
}

class _FoodRescueAppState extends State<FoodRescueApp> {
  late final GoRouter _router = createRouter(widget.auth);

  @override
  void initState() {
    super.initState();
    jenisDiketuk.addListener(_bukaNotifikasi);
  }

  // Router sendiri yang mengalihkan jika role tidak cocok.
  void _bukaNotifikasi() {
    final tujuan = switch (jenisDiketuk.value) {
      'driver_batal' || 'tanpa_jawaban' || 'tanpa_driver' => '/customer/pesanan',
      'tawaran_baru' => '/driver',
      _ => null,
    };
    if (tujuan != null) _router.go(tujuan);
    jenisDiketuk.value = null;
  }

  @override
  void dispose() {
    jenisDiketuk.removeListener(_bukaNotifikasi);
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<TokoContoh>(create: (_) => TokoContoh()),
        ChangeNotifierProvider<DriverContoh>(create: (_) => DriverContoh()),
        ChangeNotifierProvider<PesananContoh>(
          create: (_) => PesananContoh(),
        ),
        ChangeNotifierProvider<AuthState>.value(
          value: widget.auth,
        ),
        Provider<ApiClient>.value(
          value: widget.apiClient,
        ),
      ],
      child: MaterialApp.router(
        title: 'FoodRescue',
        theme: ThemeData(
          colorSchemeSeed: const Color(0xFF18845F),
        ),
        routerConfig: _router,
      ),
    );
  }
}