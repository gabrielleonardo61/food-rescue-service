import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../merchant/toko.dart';
import '../../widgets/formulir.dart';
import '../../widgets/keadaan_kosong.dart';
import '../../widgets/lencana.dart';
import '../../widgets/muat_data.dart';

class MerchantListingScreen extends StatefulWidget {
  const MerchantListingScreen({super.key});

  @override
  State<MerchantListingScreen> createState() => _MerchantListingScreenState();
}

class _MerchantListingScreenState extends State<MerchantListingScreen> {
  final _harga = TextEditingController();
  final _stok = TextEditingController();
  List<Map<String, dynamic>> _menus = [];
  int? _menuId;
  int _jam = 3;
  bool _memuat = true;
  String? _error;

  late final ApiClient _api;

  @override
  void initState() {
    super.initState();
    _api = context.read<ApiClient>()..terputus.addListener(_sambungan);
    _muat();
  }

  // Menu gagal dimuat karena server terputus: muat lagi begitu tersambung.
  void _sambungan() {
    if (!_api.terputus.value && _error != null) _muat();
  }

  @override
  void dispose() {
    _api.terputus.removeListener(_sambungan);
    _harga.dispose();
    _stok.dispose();
    super.dispose();
  }

  Future<void> _muat() async {
    setState(() {
      _memuat = true;
      _error = null;
    });
    try {
      final data = await context.read<ApiClient>().get('/merchant/menu');
      if (data is! List) {
        throw const ApiException('Format data menu tidak sesuai.');
      }
      final menus = data
          .map((m) => Map<String, dynamic>.from(m as Map))
          .where((m) => m['aktif'] == 1 || m['aktif'] == true)
          .toList();
      if (mounted) setState(() => _menus = menus);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _memuat = false);
    }
  }

  void _pesan(String teks) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(teks)));

  Future<void> _simpan(Future<void> Function() muatUlang) async {
    final cocok = _menus.where((m) => m['id'] == _menuId);
    final harga = int.tryParse(_harga.text.trim());
    final stok = int.tryParse(_stok.text.trim());
    if (cocok.isEmpty) return _pesan('Pilih menu terlebih dahulu.');
    final menu = cocok.first;
    if (harga == null || harga < 0) return _pesan('Harga khusus tidak valid.');
    if (harga > (menu['harga_normal'] as int)) {
      return _pesan('Harga khusus tidak boleh melebihi harga normal.');
    }
    if (stok == null || stok < 1) return _pesan('Stok minimal 1.');

    final api = context.read<ApiClient>();
    final berhasil = await jalankanAksi(
      context,
      () => api.post('/merchant/listing', {
        'food_item_id': menu['id'],
        'harga_khusus': harga,
        'stok': stok,
        'batas_waktu_pengambilan': DateTime.now()
            .add(Duration(hours: _jam))
            .toIso8601String(),
      }),
      sukses: 'Listing diterbitkan.',
    );
    if (!berhasil || !mounted) return;
    _harga.clear();
    _stok.clear();
    await muatUlang();
  }

  @override
  Widget build(BuildContext context) {
    final api = context.read<ApiClient>();
    final tema = Theme.of(context);
    final w = tema.colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Listing Surplus')),
      body: _memuat
          ? const Center(child: CircularProgressIndicator())
          : MuatData<List<ListingToko>>(
              ambil: () => ambilListingToko(api),
              isi: (context, listing, muatUlang) => [
                if (_error != null) ...[
                  KotakPesan(jenis: JenisLencana.galat, isi: Text(_error!)),
                  const SizedBox(height: 12),
                ],
                KartuBagian(
                  judul: 'Terbitkan listing surplus',
                  ikon: Icons.sell_rounded,
                  isi: [
                    DropdownButtonFormField<int>(
                      style: tema.textTheme.bodyLarge,
                      initialValue: _menuId,
                      decoration: const InputDecoration(labelText: 'Menu'),
                      items: [
                        for (final m in _menus)
                          DropdownMenuItem<int>(
                            value: m['id'] as int,
                            child: Text(
                              '${m['nama_menu']} '
                              '(${rupiah(m['harga_normal'] as int)})',
                            ),
                          ),
                      ],
                      onChanged: (v) => setState(() => _menuId = v),
                    ),
                    TextField(
                      controller: _harga,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Harga khusus',
                        prefixText: 'Rp ',
                      ),
                    ),
                    TextField(
                      controller: _stok,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Stok',
                        helperText:
                            'Saran stok dari rekomendasi menunggu server.',
                      ),
                    ),
                    DropdownButtonFormField<int>(
                      style: tema.textTheme.bodyLarge,
                      initialValue: _jam,
                      decoration: const InputDecoration(
                        labelText: 'Batas ambil',
                      ),
                      items: [
                        for (final j in [1, 2, 3, 5, 8])
                          DropdownMenuItem<int>(
                            value: j,
                            child: Text('$j jam lagi'),
                          ),
                      ],
                      onChanged: (v) => setState(() => _jam = v ?? _jam),
                    ),
                    TombolAksi(
                      label: 'Buat Listing',
                      aksi: () => _simpan(muatUlang),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Text('Listing Toko', style: tema.textTheme.titleLarge),
                const SizedBox(height: 10),
                if (listing.isEmpty)
                  const KeadaanKosong('Belum ada listing.'),
                for (final l in listing)
                  Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: ListTile(
                      title: Text(l.namaMenu, style: tema.textTheme.titleMedium),
                      subtitle: Text(
                        '${l.status} - stok ${l.stok}, sampai '
                        '${tanggalIso(l.batas)} ${l.batas.hour}.'
                        '${l.batas.minute.toString().padLeft(2, '0')}',
                      ),
                      trailing: Text(
                        rupiah(l.hargaKhusus),
                        style: tema.textTheme.titleMedium?.copyWith(
                          color: w.primary,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}
