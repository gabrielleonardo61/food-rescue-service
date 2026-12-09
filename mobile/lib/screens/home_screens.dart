
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../auth/auth_state.dart';
import '../auth/session.dart';
import '../core/api_client.dart';
import '../widgets/intro_logo.dart';
import '../widgets/keadaan_kosong.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // Sama dengan bingkai terakhir intro logo, jadi peralihannya tidak bergeser.
    return LatarLogo(
      bawah: CircularProgressIndicator(
        color: Theme.of(context).colorScheme.onPrimary,
      ),
    );
  }
}

class PublicHomeScreen extends StatelessWidget {
  const PublicHomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Scaffold(
      body: LatarPelampung(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Nama aplikasi sudah dibacakan dari tulisan di bawahnya.
                  Image.asset(
                    'assets/logo/logo.png',
                    width: 96,
                    height: 96,
                    excludeFromSemantics: true,
                  ),
                  const SizedBox(height: 8),
                  Text.rich(
                    TextSpan(
                      children: [
                        const TextSpan(text: 'Food'),
                        TextSpan(
                          text: 'Rescue',
                          style: TextStyle(color: tema.colorScheme.primary),
                        ),
                      ],
                    ),
                    style: tema.textTheme.displaySmall,
                  ),
                  const SizedBox(height: 8),
                  if (context.watch<AuthState>().pesanSesi
                      case final pesan?) ...[
                    Text(pesan, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                  ],
                  const Text(
                    'Selamatkan makanan surplus di sekitarmu.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 28),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 360),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        FilledButton(
                          onPressed: () => context.go('/login'),
                          child: const Text('Masuk'),
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: () => context.go('/daftar'),
                          child: const Text('Daftar sebagai customer'),
                        ),
                        const SizedBox(height: 12),
                        TextButton.icon(
                          onPressed: () => context.go('/mitra'),
                          icon: const Icon(Icons.storefront_outlined, size: 20),
                          label: const Text('Daftar merchant atau driver'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class RoleHomeScreen extends StatelessWidget {
  const RoleHomeScreen({super.key, required this.role});

  final UserRole role;

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthState>().user;

    if (role == UserRole.merchant) {
      return MerchantDashboardScreen(
        nama: user?.nama ?? '',
      );
    }

    final title = switch (role) {
      UserRole.customer => 'Beranda Customer',
      UserRole.merchant => 'Beranda Merchant',
      UserRole.driver => 'Beranda Driver',
    };

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          IconButton(
            tooltip: 'Keluar',
            icon: const Icon(Icons.logout),
            onPressed: () => context.read<AuthState>().logout(),
          ),
        ],
      ),
      body: Center(
        child: Text('Halo, ${user?.nama ?? ''}'),
      ),
    );
  }
}

class MerchantDashboardScreen extends StatefulWidget {
  const MerchantDashboardScreen({
    super.key,
    required this.nama,
  });

  final String nama;

  @override
  State<MerchantDashboardScreen> createState() =>
      _MerchantDashboardScreenState();
}

class _MerchantDashboardScreenState
    extends State<MerchantDashboardScreen> {
  bool _isLoading = true;
  String? _errorMessage;

  int _menuAktif = 0;
  int _totalProduksi = 0;
  int _totalTerjual = 0;
  int _totalSurplus = 0;

  List<Map<String, dynamic>> _activities = [];

  late final ApiClient _api;

  @override
  void initState() {
    super.initState();
    _api = context.read<ApiClient>()..terputus.addListener(_sambungan);
    _loadDashboard();
  }

  // Dashboard gagal dimuat karena server terputus: muat lagi begitu tersambung.
  void _sambungan() {
    if (!_api.terputus.value && _errorMessage != null) _loadDashboard();
  }

  @override
  void dispose() {
    _api.terputus.removeListener(_sambungan);
    super.dispose();
  }

  Future<void> _loadDashboard() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final api = context.read<ApiClient>();
      final response = await api.get('/merchant/dashboard');

      if (response is! Map) {
        throw const FormatException('Format respons dashboard tidak valid.');
      }

      final summary = response['summary'];
      final chart = response['chart'];

      if (summary is! Map || chart is! List) {
        throw const FormatException('Data dashboard tidak lengkap.');
      }

      final activities = <Map<String, dynamic>>[];

      for (final item in chart) {
        if (item is Map) {
          activities.add(Map<String, dynamic>.from(item));
        }
      }

      if (!mounted) return;

      setState(() {
        _menuAktif = _toInt(summary['menu_aktif']);
        _totalProduksi = _toInt(summary['total_produksi']);
        _totalTerjual = _toInt(summary['total_terjual']);
        _totalSurplus = _toInt(summary['total_surplus']);
        _activities = activities;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _errorMessage = error.toString();
        _isLoading = false;
      });
    }
  }

  int _toInt(dynamic value) {
    if (value is num) return value.toInt();
    return int.tryParse(value.toString()) ?? 0;
  }

  Widget _buildSummaryCard(
    BuildContext context,
    String title,
    int value,
    IconData icon,
  ) {
    final tema = Theme.of(context);
    final w = tema.colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: w.primaryContainer,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 22, color: w.onPrimaryContainer),
            ),
            const SizedBox(height: 12),
            Text(value.toString(), style: tema.textTheme.headlineSmall),
            const SizedBox(height: 2),
            Text(
              title,
              style: tema.textTheme.bodyMedium?.copyWith(
                color: w.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNavigationCard(
    BuildContext context, {
    required String title,
    required String description,
    required IconData icon,
    required String route,
  }) {
    final tema = Theme.of(context);
    final w = tema.colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: w.primaryContainer,
          foregroundColor: w.onPrimaryContainer,
          child: Icon(icon),
        ),
        title: Text(title, style: tema.textTheme.titleMedium),
        subtitle: Text(description),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () async {
          await context.push(route);
          // Menu atau catatan produksi mungkin berubah di halaman tadi.
          if (mounted) await _loadDashboard();
        },
      ),
    );
  }

  Widget _buildActivity(
    BuildContext context,
    Map<String, dynamic> activity,
  ) {
    final date = activity['tanggal']?.toString() ?? '-';
    final production = _toInt(activity['produksi']);
    final sold = _toInt(activity['terjual']);

    final percentage =
        production == 0 ? 0.0 : (sold / production).clamp(0.0, 1.0);

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(date),
              Text(
                '$sold dari $production porsi terjual',
                style: const TextStyle(fontSize: 12),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: percentage,
              minHeight: 10,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDashboardContent(BuildContext context) {
    final tema = Theme.of(context);
    return RefreshIndicator(
      onRefresh: _loadDashboard,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Selamat datang, ${widget.nama}!', style: tema.textTheme.headlineSmall),
          const SizedBox(height: 4),
          Text(
            'Pantau menu dan aktivitas surplus tokomu.',
            style: tema.textTheme.bodyMedium?.copyWith(
              color: tema.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 20),
          Text('Ringkasan Toko', style: tema.textTheme.titleLarge),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _buildSummaryCard(
                  context,
                  'Menu Aktif',
                  _menuAktif,
                  Icons.restaurant_menu_rounded,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildSummaryCard(
                  context,
                  'Produksi',
                  _totalProduksi,
                  Icons.restaurant_rounded,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _buildSummaryCard(
                  context,
                  'Terjual',
                  _totalTerjual,
                  Icons.shopping_bag_rounded,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildSummaryCard(
                  context,
                  'Surplus',
                  _totalSurplus,
                  Icons.inventory_2_rounded,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Text('Kelola Toko', style: tema.textTheme.titleLarge),
          const SizedBox(height: 10),
        _buildNavigationCard(
          context,
          title: 'Kelola Menu',
          description: 'Tambah dan lihat menu makanan atau minuman.',
          icon: Icons.restaurant_menu,
          route: '/merchant/menu',
        ),
        _buildNavigationCard(
          context,
          title: 'Pencatatan Produksi',
          description: 'Catat jumlah produksi dan penjualan harian.',
          icon: Icons.edit_note,
          route: '/merchant/produksi',
        ),
        _buildNavigationCard(
          context,
          title: 'Analisis Surplus',
          description: 'Lihat pola surplus dan rekomendasi produksi.',
          icon: Icons.analytics_outlined,
          route: '/merchant/surplus',
        ),
        _buildNavigationCard(
          context,
          title: 'Listing Surplus',
          description: 'Jual makanan surplus.',
          icon: Icons.sell,
          route: '/merchant/listing',
        ),
        _buildNavigationCard(
          context,
          title: 'Pesanan Masuk',
          description: 'Konfirmasi dan verifikasi kode.',
          icon: Icons.receipt_long,
          route: '/merchant/pesanan',
        ),
        _buildNavigationCard(
          context,
          title: 'Lokasi Toko',
          description: 'Atur titik toko di peta.',
          icon: Icons.place,
          route: '/merchant/lokasi',
        ),
        _buildNavigationCard(
          context,
          title: 'Status Pendaftaran',
          description: 'Status akun merchant.',
          icon: Icons.badge,
          route: '/merchant/pendaftaran',
        ),
          const SizedBox(height: 16),
          Text('Aktivitas Produksi', style: tema.textTheme.titleLarge),
          const SizedBox(height: 10),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: _activities.isEmpty
                  ? const Text('Belum ada data aktivitas produksi.')
                  : Column(
                      children: _activities
                          .map((activity) => _buildActivity(context, activity))
                          .toList(),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Dashboard Merchant'),
        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            icon: const Icon(Icons.refresh),
            onPressed: _isLoading ? null : _loadDashboard,
          ),
          IconButton(
            tooltip: 'Keluar',
            icon: const Icon(Icons.logout),
            onPressed: () {
              context.read<AuthState>().logout();
            },
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.error_outline,
                          size: 48,
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Gagal memuat dashboard.',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 18,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _errorMessage!,
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadDashboard,
                  child: _buildDashboardContent(context),
                ),
    );
  }
}
