import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/lokasi.dart';
import '../../widgets/muat_data.dart';
import '../../widgets/peta.dart';

class MerchantLocationScreen extends StatefulWidget {
  const MerchantLocationScreen({super.key});

  @override
  State<MerchantLocationScreen> createState() => _MerchantLocationScreenState();
}

class _MerchantLocationScreenState extends State<MerchantLocationScreen> {
  Titik? _baru;
  // Sengaja kosong: pindah >= 1 km berarti alamat tulisannya ikut berubah.
  final _alamat = TextEditingController();

  @override
  void dispose() {
    _alamat.dispose();
    super.dispose();
  }

  Future<void> _pindah(Titik titik, Future<void> Function() muatUlang) async {
    final api = context.read<ApiClient>();
    final berhasil = await jalankanAksi(
      context,
      () => api.put('/merchant/lokasi', {
        'lat': titik.lat,
        'lng': titik.lng,
        'alamat': _alamat.text.trim(),
      }),
      sukses: 'Lokasi toko dipindahkan.',
    );
    if (!berhasil || !mounted) return;
    setState(() => _baru = null);
    _alamat.clear();
    await muatUlang();
  }

  @override
  Widget build(BuildContext context) {
    final api = context.read<ApiClient>();
    final baru = _baru;

    return Scaffold(
      appBar: AppBar(title: const Text('Lokasi Toko')),
      body: MuatData<Map<String, dynamic>>(
        ambil: () async =>
            Map<String, dynamic>.from(await api.get('/merchant/lokasi') as Map),
        isi: (context, toko, muatUlang) {
          final lat = toko['lat'] as num?;
          final lng = toko['lng'] as num?;
          // Null jika toko sekarang sudah boleh pindah.
          final mulai = toko['bisa_pindah_mulai'] as String?;
          return [
            Text(
              toko['alamat'] as String? ?? '-',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            Text(
              lat == null || lng == null
                  ? 'Titik toko belum diatur. Pesanan antar tidak bisa '
                        'ditawarkan ke driver.'
                  : '${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}',
            ),
            const SizedBox(height: 24),
            const Text(
              'Pindah lokasi: paling sering sekali per 180 hari, titik baru '
              'minimal 1 km dari titik sekarang, bersama alamat barunya. Tidak '
              'bisa selama masih ada pesanan antar yang berjalan.',
            ),
            if (mulai != null)
              Text(
                'Lokasi toko baru bisa dipindah lagi mulai $mulai.',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () async {
                final titik = await pilihLokasi(context);
                if (titik != null && mounted) setState(() => _baru = titik);
              },
              icon: const Icon(Icons.place),
              label: Text(baru?.nama ?? 'Pilih titik baru'),
            ),
            TextField(
              controller: _alamat,
              decoration: const InputDecoration(
                labelText: 'Alamat baru',
                hintText: 'Jalan, nomor, kelurahan',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 16),
            if (mulai != null || baru == null || _alamat.text.trim().isEmpty)
              const FilledButton(
                onPressed: null,
                child: Text('Simpan lokasi baru'),
              )
            else
              TombolAksi(
                label: 'Simpan lokasi baru',
                aksi: () => _pindah(baru, muatUlang),
              ),
          ];
        },
      ),
    );
  }
}
