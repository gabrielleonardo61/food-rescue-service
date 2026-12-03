
import 'package:material_ui/material_ui.dart';

class MerchantSurplusScreen extends StatelessWidget {
  const MerchantSurplusScreen({super.key});

  // Data simulasi sementara, menunggu API Peran 2.
  static const int totalSurplus = 120;
  static const double rataRataSurplus = 12.0;
  static const int jumlahHari = 10;

  static const List<Map<String, dynamic>> menuSurplus = [
    {
      'nama': 'Nasi Ayam',
      'surplus': 45,
      'rekomendasi': 25,
    },
    {
      'nama': 'Nasi Goreng',
      'surplus': 35,
      'rekomendasi': 20,
    },
    {
      'nama': 'Ayam Geprek',
      'surplus': 25,
      'rekomendasi': 18,
    },
    {
      'nama': 'Es Teh',
      'surplus': 15,
      'rekomendasi': 30,
    },
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Analisis Surplus'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.amber.shade50,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Row(
              children: [
                Icon(Icons.info_outline, color: Colors.orange),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Data simulasi sementara, bukan data produksi asli.',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          const Text(
            'Ringkasan Surplus',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),

          Row(
            children: [
              Expanded(
                child: _SummaryCard(
                  title: 'Total Surplus',
                  value: '$totalSurplus',
                  unit: 'porsi',
                  icon: Icons.inventory_2_outlined,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _SummaryCard(
                  title: 'Rata-rata',
                  value: rataRataSurplus.toStringAsFixed(1),
                  unit: 'porsi/hari',
                  icon: Icons.analytics_outlined,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          _SummaryCard(
            title: 'Hari Pencatatan',
            value: '$jumlahHari',
            unit: 'hari',
            icon: Icons.calendar_month_outlined,
          ),

          const SizedBox(height: 24),

          const Text(
            'Rekomendasi Produksi',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Rekomendasi menggunakan rata-rata penjualan '
            'selama minimal 7 hari ditambah buffer 10%.',
            style: TextStyle(color: Colors.black54),
          ),
          const SizedBox(height: 12),

          ...menuSurplus.map((menu) {
            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                leading: const CircleAvatar(
                  child: Icon(Icons.restaurant),
                ),
                title: Text(menu['nama']),
                subtitle: Text(
                  'Surplus: ${menu['surplus']} porsi',
                ),
                trailing: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text(
                      'Rekomendasi',
                      style: TextStyle(fontSize: 10),
                    ),
                    Text(
                      '${menu['rekomendasi']} porsi',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.green,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),

          const SizedBox(height: 16),
          const Text(
            'Catatan: angka di atas hanya contoh tampilan. '
            'Hasil sebenarnya menunggu integrasi API.',
            style: TextStyle(
              fontSize: 12,
              color: Colors.black54,
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final String title;
  final String value;
  final String unit;
  final IconData icon;

  const _SummaryCard({
    required this.title,
    required this.value,
    required this.unit,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: Colors.blue),
            const SizedBox(height: 12),
            Text(
              title,
              style: const TextStyle(
                fontSize: 12,
                color: Colors.black54,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              unit,
              style: const TextStyle(fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}
