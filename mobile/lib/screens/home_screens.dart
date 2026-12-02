
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../auth/auth_state.dart';
import '../auth/session.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(child: CircularProgressIndicator()),
    );
  }
}

class PublicHomeScreen extends StatelessWidget {
  const PublicHomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('FoodRescue')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Selamatkan makanan surplus di sekitarmu.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: () => context.go('/login'),
                child: const Text('Masuk'),
              ),
            ],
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

class MerchantDashboardScreen extends StatelessWidget {
  const MerchantDashboardScreen({
    super.key,
    required this.nama,
  });

  final String nama;

  // Data contoh sementara. Belum terhubung ke database/API.
  static const int menuAktif = 3;
  static const int totalProduksi = 120;
  static const int totalTerjual = 85;
  static const int totalSurplus = 35;

  Widget _buildSummaryCard(
    BuildContext context,
    String title,
    int value,
    String unit,
    IconData icon,
  ) {
    return SizedBox(
      width: 155,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                icon,
                size: 26,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 12),
              Text(
                value.toString(),
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(title),
              Text(
                unit,
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.outline,
                ),
              ),
            ],
          ),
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
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          child: Icon(icon),
        ),
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text(description),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => context.go(route),
      ),
    );
  }

  Widget _buildActivity(
    BuildContext context,
    String day,
    int production,
    int sold,
  ) {
    final percentage = production == 0 ? 0.0 : sold / production;

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(day),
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Dashboard Merchant'),
        actions: [
          IconButton(
            tooltip: 'Keluar',
            icon: const Icon(Icons.logout),
            onPressed: () {
              context.read<AuthState>().logout();
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Selamat datang, $nama!',
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Pantau menu dan aktivitas surplus tokomu.',
          ),
          const SizedBox(height: 24),

          const Text(
            'Ringkasan Toko',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),

          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _buildSummaryCard(
                context,
                'Menu Aktif',
                menuAktif,
                'menu',
                Icons.restaurant_menu,
              ),
              _buildSummaryCard(
                context,
                'Produksi',
                totalProduksi,
                'porsi',
                Icons.restaurant,
              ),
              _buildSummaryCard(
                context,
                'Terjual',
                totalTerjual,
                'porsi',
                Icons.shopping_bag,
              ),
              _buildSummaryCard(
                context,
                'Surplus',
                totalSurplus,
                'porsi',
                Icons.inventory_2,
              ),
            ],
          ),

          const SizedBox(height: 24),
          const Text(
            'Kelola Toko',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),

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

          const SizedBox(height: 24),
          const Text(
            'Aktivitas Produksi',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),

          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  _buildActivity(context, 'Hari Senin', 30, 25),
                  _buildActivity(context, 'Hari Selasa', 40, 28),
                  _buildActivity(context, 'Hari Rabu', 50, 32),
                ],
              ),
            ),
          ),

          const SizedBox(height: 12),
          Text(
            'Data pada dashboard ini masih berupa contoh sementara.',
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.outline,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
