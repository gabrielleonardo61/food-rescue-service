import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../auth/auth_state.dart';
import '../../core/api_client.dart';
import '../../core/lokasi.dart';
import '../../customer/beranda.dart';
import '../../widgets/muat_data.dart';

class CustomerHomeScreen extends StatefulWidget {
  const CustomerHomeScreen({super.key});

  @override
  State<CustomerHomeScreen> createState() => _CustomerHomeScreenState();
}

class _CustomerHomeScreenState extends State<CustomerHomeScreen> {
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
    final api = context.read<ApiClient>();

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
      body: MuatData<List<ListingBeranda>>(
        ambil: () => ambilListing(api),
        isi: (context, semua, muatUlang) => [
          Text(
            'Halo, $nama',
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          ..._bagian('Diskon Terbesar', diskonTerbesar(semua), muatUlang),
          // GET /listing sudah urut dari batas pengambilan terdekat.
          ..._bagian('Segera Berakhir', semua.take(10).toList(), muatUlang),
          const SizedBox(height: 20),
          if (_adaLokasi)
            const Text('Terdekat: menunggu endpoint beranda di server.')
          else
            OutlinedButton.icon(
              onPressed: _izinkanLokasi,
              icon: const Icon(Icons.my_location),
              label: const Text('Izinkan lokasi untuk melihat Terdekat'),
            ),
          if (_errorLokasi != null) Text(_errorLokasi!),
          const SizedBox(height: 12),
          const Text('Untukmu: menunggu endpoint beranda di server.'),
        ],
      ),
    );
  }

  List<Widget> _bagian(
    String judul,
    List<ListingBeranda> daftar,
    Future<void> Function() muatUlang,
  ) => [
    const SizedBox(height: 20),
    Text(
      judul,
      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
    ),
    const SizedBox(height: 8),
    if (daftar.isEmpty)
      const Text('Belum ada makanan.')
    else
      ...daftar.map((item) => _kartu(item, muatUlang)),
  ];

  Widget _kartu(ListingBeranda item, Future<void> Function() muatUlang) {
    final jam = item.batasPengambilan.hour.toString().padLeft(2, '0');
    final menit = item.batasPengambilan.minute.toString().padLeft(2, '0');
    final jarak = item.jarakMeter;
    final jarakTeks = jarak == null
        ? ''
        : ' - ${(jarak / 1000).toStringAsFixed(1)} km';

    return Card(
      child: ListTile(
        onTap: () async {
          await context.push('/customer/pesan/${item.listingId}');
          if (mounted) await muatUlang(); // stok bisa sudah berubah
        },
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
