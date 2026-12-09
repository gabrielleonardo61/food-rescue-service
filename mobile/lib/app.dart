import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'auth/auth_state.dart';
import 'core/api_client.dart';
import 'core/notifikasi.dart';
import 'core/tema.dart';
import 'router.dart';
import 'widgets/intro_logo.dart';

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
    notifikasiDiketuk.addListener(_bukaNotifikasi);
  }

  // Router sendiri yang mengalihkan jika role tidak cocok.
  void _bukaNotifikasi() {
    final tujuan = tujuanNotifikasi(notifikasiDiketuk.value);
    if (tujuan == null) return;
    _router.go(tujuan);
    notifikasiDiketuk.value = null;
  }

  @override
  void dispose() {
    notifikasiDiketuk.removeListener(_bukaNotifikasi);
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthState>.value(
          value: widget.auth,
        ),
        Provider<ApiClient>.value(
          value: widget.apiClient,
        ),
      ],
      child: MaterialApp.router(
        title: 'FoodRescue',
        theme: buatTema(),
        // Supaya pemilih tanggal/jam dan teks bawaan Material berbahasa Indonesia.
        locale: const Locale('id'),
        supportedLocales: const [Locale('id')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        routerConfig: _router,
        builder: (context, child) => IntroLogo(child: child!),
      ),
    );
  }
}
