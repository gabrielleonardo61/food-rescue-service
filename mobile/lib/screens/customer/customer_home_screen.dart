import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../auth/auth_state.dart';
import '../../core/api_client.dart';
import '../../core/lokasi.dart';
import '../../customer/beranda.dart';
import '../../widgets/kartu_makanan.dart';
import '../../widgets/muat_data.dart';

class CustomerHomeScreen extends StatefulWidget {
  const CustomerHomeScreen({super.key, this.bacaPosisi = posisiSaya});

  final Future<Titik> Function() bacaPosisi;

  @override
  State<CustomerHomeScreen> createState() => _CustomerHomeScreenState();
}

class _CustomerHomeScreenState extends State<CustomerHomeScreen> {
  Titik? _lokasi; // untuk daftar Terdekat; tidak disimpan di server
  String? _errorLokasi;

  Future<void> _izinkanLokasi() async {
    try {
      final titik = await widget.bacaPosisi();
      if (mounted) {
        setState(() {
          _lokasi = titik;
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
    final tema = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Beranda Customer'),
        actions: [
          IconButton(
            tooltip: 'Pesanan saya',
            icon: const Icon(Icons.receipt_long_rounded),
            onPressed: () => context.push('/customer/pesanan'),
          ),
          IconButton(
            tooltip: 'Dampak saya',
            icon: const Icon(Icons.eco_rounded),
            onPressed: () => context.push('/customer/dampak'),
          ),
          IconButton(
            tooltip: 'Keluar',
            icon: const Icon(Icons.logout_rounded),
            onPressed: () => context.read<AuthState>().logout(),
          ),
        ],
      ),
      body: MuatData<Beranda>(
        // Lokasi baru dipakai: dimuat ulang supaya Terdekat terisi.
        key: ValueKey(_lokasi),
        ambil: () => ambilBeranda(api, _lokasi),
        // "Berakhir N menit lagi" tidak boleh basi, dan listing lewat batas hilang.
        selang: const Duration(minutes: 1),
        isi: (context, beranda, muatUlang) => [
          Text('Halo, $nama', style: tema.textTheme.headlineSmall),
          const SizedBox(height: 4),
          Text(
            'Temukan makanan surplus terbaik di sekitarmu.',
            style: tema.textTheme.bodyMedium?.copyWith(
              color: tema.colorScheme.onSurfaceVariant,
            ),
          ),
          ..._bagian(
            context,
            'Diskon Terbesar',
            beranda.diskonTerbesar,
            muatUlang,
          ),
          ..._bagian(
            context,
            'Segera Berakhir',
            beranda.segeraBerakhir,
            muatUlang,
          ),
          if (_lokasi == null) ...[
            const SizedBox(height: 20),
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 10,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.location_on_rounded,
                          color: tema.colorScheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Cari makanan terdekat dari posisimu',
                            style: tema.textTheme.titleMedium,
                          ),
                        ),
                      ],
                    ),
                    OutlinedButton.icon(
                      onPressed: _izinkanLokasi,
                      icon: const Icon(Icons.my_location_rounded),
                      label: const Text(
                        'Izinkan lokasi untuk melihat Terdekat',
                      ),
                    ),
                    if (_errorLokasi != null)
                      Text(
                        _errorLokasi!,
                        style: TextStyle(color: tema.colorScheme.error),
                      ),
                  ],
                ),
              ),
            ),
          ] else
            ..._bagian(context, 'Terdekat', beranda.terdekat, muatUlang),
          ..._bagian(context, 'Untukmu', beranda.untukmu, muatUlang),
        ],
      ),
    );
  }

  List<Widget> _bagian(
    BuildContext context,
    String judul,
    List<ListingBeranda> daftar,
    Future<void> Function() muatUlang,
  ) {
    final tema = Theme.of(context);
    return [
      const SizedBox(height: 20),
      Text(judul, style: tema.textTheme.titleLarge),
      const SizedBox(height: 8),
      if (daftar.isEmpty)
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Text(
              'Belum ada makanan.',
              style: tema.textTheme.bodyMedium?.copyWith(
                color: tema.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        )
      else
        ...daftar.map((item) => _kartu(item, muatUlang)),
    ];
  }

  Widget _kartu(ListingBeranda item, Future<void> Function() muatUlang) =>
      KartuMakanan(
        item: item,
        sekarang: DateTime.now(),
        onTap: () async {
          await context.push('/customer/pesan/${item.listingId}');
          if (mounted) await muatUlang(); // stok bisa sudah berubah
        },
      );
}
