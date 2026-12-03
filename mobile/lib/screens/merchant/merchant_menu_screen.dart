
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';

class MerchantMenuScreen extends StatefulWidget {
  const MerchantMenuScreen({super.key});

  @override
  State<MerchantMenuScreen> createState() => _MerchantMenuScreenState();
}

class _MerchantMenuScreenState extends State<MerchantMenuScreen> {
  late final ApiClient _apiClient;

  List<FoodMenu> _menus = [];
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _apiClient = context.read<ApiClient>();
    _loadMenus();
  }

  Future<void> _loadMenus() async {
    if (!mounted) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final response = await _apiClient.get('/merchant/menu');

      if (response is! List) {
        throw const ApiException(
          'Format data menu dari server tidak sesuai.',
        );
      }

      final menus = response
          .map(
            (item) => FoodMenu.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList();

      if (!mounted) return;

      setState(() {
        _menus = menus;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _errorMessage = error is ApiException
            ? error.message
            : 'Gagal memuat menu. Periksa koneksi dan coba lagi.';
        _isLoading = false;
      });
    }
  }

  Future<void> _showMenuDialog({FoodMenu? menu}) async {
    final messenger = ScaffoldMessenger.of(context);
    final isEditing = menu != null;

    final namaController = TextEditingController(
      text: menu?.nama ?? '',
    );
    final hargaController = TextEditingController(
      text: menu == null ? '' : menu.harga.toString(),
    );
    final beratController = TextEditingController(
      text: menu?.beratGram?.toString() ?? '',
    );

    String kategori = menu?.kategori.isNotEmpty == true
        ? menu!.kategori
        : 'Makanan';

    String? formError;
    bool isSaving = false;

    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) {
          return StatefulBuilder(
            builder: (context, setDialogState) {
              final kategoriItems = <String>[
                'Makanan',
                'Minuman',
                'Snack',
              ];

              if (!kategoriItems.contains(kategori)) {
                kategoriItems.add(kategori);
              }

              return AlertDialog(
                title: Text(
                  isEditing ? 'Edit Menu' : 'Tambah Menu',
                ),
                content: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        controller: namaController,
                        decoration: const InputDecoration(
                          labelText: 'Nama Menu',
                          hintText: 'Contoh: Nasi Goreng',
                        ),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        initialValue: kategori,
                        decoration: const InputDecoration(
                          labelText: 'Kategori',
                          border: OutlineInputBorder(),
                        ),
                        items: kategoriItems.map((item) {
                          return DropdownMenuItem<String>(
                            value: item,
                            child: Text(item),
                          );
                        }).toList(),
                        onChanged: (value) {
                          if (value != null) {
                            setDialogState(() {
                              kategori = value;
                            });
                          }
                        },
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: hargaController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Harga Normal (Rp)',
                          hintText: 'Contoh: 15000',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: beratController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Berat per Porsi (gram)',
                          hintText: 'Opsional, contoh: 250',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      if (formError != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          formError!,
                          style: const TextStyle(
                            color: Colors.red,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: isSaving
                        ? null
                        : () => Navigator.pop(dialogContext),
                    child: const Text('Batal'),
                  ),
                  FilledButton(
                    onPressed: isSaving
                        ? null
                        : () async {
                            final navigator =
                                Navigator.of(dialogContext);

                            final nama = namaController.text.trim();
                            final hargaText =
                                hargaController.text.trim();
                            final beratText =
                                beratController.text.trim();

                            final harga = int.tryParse(hargaText);
                            final berat = beratText.isEmpty
                                ? null
                                : int.tryParse(beratText);

                            if (nama.isEmpty) {
                              setDialogState(() {
                                formError = 'Nama menu wajib diisi.';
                              });
                              return;
                            }

                            if (harga == null || harga < 0) {
                              setDialogState(() {
                                formError =
                                    'Harga harus berupa angka nol atau lebih.';
                              });
                              return;
                            }

                            if (beratText.isNotEmpty &&
                                (berat == null || berat <= 0)) {
                              setDialogState(() {
                                formError =
                                    'Berat harus berupa angka lebih dari 0.';
                              });
                              return;
                            }

                            setDialogState(() {
                              isSaving = true;
                              formError = null;
                            });

                            final body = <String, dynamic>{
                              'nama_menu': nama,
                              'kategori': kategori,
                              'harga_normal': harga,
                              'berat_gram': berat,
                              'foto_url': menu?.fotoUrl,
                            };

                            try {
                              if (isEditing) {
                                await _apiClient.put(
                                  '/merchant/menu/${menu.id}',
                                  body,
                                );
                              } else {
                                await _apiClient.post(
                                  '/merchant/menu',
                                  body,
                                );
                              }

                              if (!mounted || !navigator.mounted) {
                                return;
                              }

                              navigator.pop();

                              await _loadMenus();

                              if (!mounted) return;

                              messenger.showSnackBar(
                                SnackBar(
                                  content: Text(
                                    isEditing
                                        ? 'Menu berhasil diperbarui.'
                                        : 'Menu berhasil ditambahkan.',
                                  ),
                                ),
                              );
                            } catch (error) {
                              if (!navigator.mounted) return;

                              setDialogState(() {
                                isSaving = false;
                                formError = error is ApiException
                                    ? error.message
                                    : 'Gagal menyimpan menu. Coba lagi.';
                              });
                            }
                          },
                    child: isSaving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                            ),
                          )
                        : Text(
                            isEditing
                                ? 'Simpan Perubahan'
                                : 'Simpan',
                          ),
                  ),
                ],
              );
            },
          );
        },
      );
    } finally {
      namaController.dispose();
      hargaController.dispose();
      beratController.dispose();
    }
  }

  Future<void> _deactivateMenu(FoodMenu menu) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Nonaktifkan Menu?'),
          content: Text(
            'Menu "${menu.nama}" tidak akan ditampilkan '
            'sebagai menu aktif. Data historisnya tetap tersimpan.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Nonaktifkan'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);

    try {
      await _apiClient.delete('/merchant/menu/${menu.id}');

      if (!mounted) return;

      await _loadMenus();

      if (!mounted) return;

      messenger.showSnackBar(
        const SnackBar(
          content: Text('Menu berhasil dinonaktifkan.'),
        ),
      );
    } catch (error) {
      if (!mounted) return;

      messenger.showSnackBar(
        SnackBar(
          content: Text(
            error is ApiException
                ? error.message
                : 'Gagal menonaktifkan menu.',
          ),
        ),
      );
    }
  }

  String _formatRupiah(int harga) {
    final value = harga.toString();
    final buffer = StringBuffer();

    for (int i = 0; i < value.length; i++) {
      buffer.write(value[i]);

      final remaining = value.length - i - 1;

      if (remaining > 0 && remaining % 3 == 0) {
        buffer.write('.');
      }
    }

    return 'Rp$buffer';
  }

  @override
  Widget build(BuildContext context) {
    final activeMenus = _menus
        .where((menu) => menu.aktif)
        .toList();

    final inactiveMenus = _menus
        .where((menu) => !menu.aktif)
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Kelola Menu'),
        actions: [
          IconButton(
            onPressed: _isLoading ? null : _loadMenus,
            icon: const Icon(Icons.refresh),
            tooltip: 'Muat ulang',
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showMenuDialog(),
        icon: const Icon(Icons.add),
        label: const Text('Tambah Menu'),
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(),
            )
          : _errorMessage != null
              ? _buildErrorState()
              : RefreshIndicator(
                  onRefresh: _loadMenus,
                  child: _menus.isEmpty
                      ? _buildEmptyState()
                      : ListView(
                          padding: const EdgeInsets.fromLTRB(
                            16,
                            16,
                            16,
                            100,
                          ),
                          children: [
                            _buildSectionTitle(
                              'Menu Aktif',
                              activeMenus.length,
                            ),
                            if (activeMenus.isEmpty)
                              const Padding(
                                padding: EdgeInsets.symmetric(
                                  vertical: 20,
                                ),
                                child: Text(
                                  'Belum ada menu aktif.',
                                ),
                              ),
                            ...activeMenus.map(_buildMenuCard),
                            if (inactiveMenus.isNotEmpty) ...[
                              const SizedBox(height: 24),
                              _buildSectionTitle(
                                'Menu Nonaktif',
                                inactiveMenus.length,
                              ),
                              ...inactiveMenus.map(_buildMenuCard),
                            ],
                          ],
                        ),
                ),
    );
  }

  Widget _buildSectionTitle(String title, int count) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(width: 8),
          CircleAvatar(
            radius: 12,
            child: Text(
              '$count',
              style: const TextStyle(fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMenuCard(FoodMenu menu) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    menu.nama,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (!menu.aktif)
                  const Chip(
                    label: Text('Nonaktif'),
                    visualDensity: VisualDensity.compact,
                  ),
                if (menu.aktif)
                  PopupMenuButton<String>(
                    onSelected: (value) {
                      if (value == 'edit') {
                        _showMenuDialog(menu: menu);
                      } else if (value == 'deactivate') {
                        _deactivateMenu(menu);
                      }
                    },
                    itemBuilder: (context) => [
                      const PopupMenuItem<String>(
                        value: 'edit',
                        child: Text('Edit Menu'),
                      ),
                      const PopupMenuItem<String>(
                        value: 'deactivate',
                        child: Text('Nonaktifkan'),
                      ),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(menu.kategori),
            const SizedBox(height: 8),
            Text(
              _formatRupiah(menu.harga),
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 15,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              menu.beratGram == null
                  ? 'Berat per porsi: Belum diisi'
                  : 'Berat per porsi: ${menu.beratGram} gram',
              style: TextStyle(
                color: Colors.grey.shade700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off,
              size: 48,
            ),
            const SizedBox(height: 12),
            Text(
              _errorMessage!,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _loadMenus,
              icon: const Icon(Icons.refresh),
              label: const Text('Coba Lagi'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: const [
        SizedBox(height: 140),
        Icon(
          Icons.restaurant_menu,
          size: 64,
          color: Colors.grey,
        ),
        SizedBox(height: 16),
        Center(
          child: Text(
            'Belum ada menu.',
            style: TextStyle(fontSize: 16),
          ),
        ),
        SizedBox(height: 8),
        Center(
          child: Text(
            'Tambahkan menu pertamamu untuk mulai berjualan.',
          ),
        ),
      ],
    );
  }
}

class FoodMenu {
  final int id;
  final String nama;
  final String kategori;
  final int harga;
  final int? beratGram;
  final bool aktif;
  final String? fotoUrl;

  const FoodMenu({
    required this.id,
    required this.nama,
    required this.kategori,
    required this.harga,
    required this.beratGram,
    required this.aktif,
    required this.fotoUrl,
  });

  factory FoodMenu.fromJson(Map<String, dynamic> json) {
    return FoodMenu(
      id: (json['id'] as num).toInt(),
      nama: json['nama_menu'] as String? ?? '',
      kategori: json['kategori'] as String? ?? '',
      harga: (json['harga_normal'] as num?)?.toInt() ?? 0,
      beratGram: (json['berat_gram'] as num?)?.toInt(),
      aktif: json['aktif'] == true || json['aktif'] == 1,
      fotoUrl: json['foto_url'] as String?,
    );
  }
}
