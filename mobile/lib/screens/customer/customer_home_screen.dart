import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../auth/auth_state.dart';
import '../../core/lokasi.dart';
import '../../customer/beranda.dart';

class CustomerHomeScreen extends StatefulWidget {
  const CustomerHomeScreen({super.key});

  @override
  State<CustomerHomeScreen> createState() => _CustomerHomeScreenState();
}

class _CustomerHomeScreenState extends State<CustomerHomeScreen> {
  late final Beranda _beranda = berandaContoh();
  bool _adaLokasi = false;
  String? _errorLokasi;

  Future<void> _izinkanLokasi() async {
    try {
      await posisiSaya();
      if (mounted) {
        setState(() {
          _adaLokasi = true;
          _errorLokasi = null;
        });
      }
    } on LokasiException catch (e) {
      if (mounted) setState(() => _errorLokasi = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final nama = context.watch<AuthState>().user?.nama ?? '';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Beranda Customer'),
        actions: [
          IconButton(
            tooltip: 'Pesanan saya',
            icon: const Icon(Icons.receipt_long),
            onPressed: () => context.push('/customer/pesanan'),
          ),
          IconButton(
            tooltip: 'Keluar',
            icon: const Icon(Icons.logout),
            onPressed: () => context.read<AuthState>().logout(),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Halo, $nama',
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const Text('Data contoh, belum terhubung ke server.'),
          ..._bagian('Diskon Terbesar', _beranda.diskonTerbesar),
          ..._bagian('Segera Berakhir', _beranda.segeraBerakhir),
          if (_adaLokasi)
            ..._bagian('Terdekat', _beranda.terdekat)
          else ...[
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: _izinkanLokasi,
              icon: const Icon(Icons.my_location),
              label: const Text('Izinkan lokasi untuk melihat Terdekat'),
            ),
            if (_errorLokasi != null) Text(_errorLokasi!),
          ],
          ..._bagian('Untukmu', _beranda.untukmu),
        ],
      ),
    );
  }

  List<Widget> _bagian(String judul, List<ListingBeranda> daftar) => [
    const SizedBox(height: 20),
    Text(
      judul,
      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
    ),
    const SizedBox(height: 8),
    if (daftar.isEmpty)
      const Text('Belum ada makanan.')
    else
      ...daftar.map(_kartu),
  ];

  Widget _kartu(ListingBeranda item) {
    final jam = item.batasPengambilan.hour.toString().padLeft(2, '0');
    final menit = item.batasPengambilan.minute.toString().padLeft(2, '0');
    final jarak = item.jarakMeter;
    final jarakTeks = jarak == null
        ? ''
        : ' - ${(jarak / 1000).toStringAsFixed(1)} km';

    return Card(
      child: ListTile(
        onTap: () => context.push('/customer/pesan/${item.listingId}'),
        title: Text(item.namaMenu),
        subtitle: Text(
          '${item.namaMerchant}$jarakTeks\n'
          'Stok ${item.stok}, ambil sebelum $jam.$menit',
        ),
        isThreeLine: true,
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              'Rp${item.hargaKhusus}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            Text('Hemat ${item.diskonPersen}%'),
          ],
        ),
      ),
    );
  }
}
