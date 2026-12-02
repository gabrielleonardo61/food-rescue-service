
import 'package:material_ui/material_ui.dart';

class MerchantMenuScreen extends StatefulWidget {
  const MerchantMenuScreen({super.key});

  @override
  State<MerchantMenuScreen> createState() => _MerchantMenuScreenState();
}

class _MerchantMenuScreenState extends State<MerchantMenuScreen> {
  final List<FoodMenu> _menus = [];

  void _showAddMenuDialog() {
    final formKey = GlobalKey<FormState>();
    final namaController = TextEditingController();
    final hargaController = TextEditingController();
    final beratController = TextEditingController();

    String kategori = 'Makanan';

    showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Tambah Menu'),
              content: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextFormField(
                        controller: namaController,
                        decoration: const InputDecoration(
                          labelText: 'Nama menu',
                          hintText: 'Contoh: Nasi Ayam',
                          border: OutlineInputBorder(),
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Nama menu wajib diisi';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        initialValue: kategori,
                        decoration: const InputDecoration(
                          labelText: 'Kategori',
                          border: OutlineInputBorder(),
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'Makanan',
                            child: Text('Makanan'),
                          ),
                          DropdownMenuItem(
                            value: 'Minuman',
                            child: Text('Minuman'),
                          ),
                          DropdownMenuItem(
                            value: 'Snack',
                            child: Text('Snack'),
                          ),
                        ],
                        onChanged: (value) {
                          if (value != null) {
                            setDialogState(() => kategori = value);
                          }
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: hargaController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Harga normal (Rp)',
                          border: OutlineInputBorder(),
                        ),
                        validator: (value) {
                          final harga = int.tryParse(value ?? '');
                          if (harga == null || harga <= 0) {
                            return 'Masukkan harga yang valid';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: beratController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Berat per porsi (gram)',
                          border: OutlineInputBorder(),
                        ),
                        validator: (value) {
                          final berat = int.tryParse(value ?? '');
                          if (berat == null || berat <= 0) {
                            return 'Masukkan berat yang valid';
                          }
                          return null;
                        },
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Batal'),
                ),
                FilledButton(
                  onPressed: () {
                    if (!formKey.currentState!.validate()) return;

                    setState(() {
                      _menus.add(
                        FoodMenu(
                          nama: namaController.text.trim(),
                          kategori: kategori,
                          harga: int.parse(hargaController.text),
                          beratGram: int.parse(beratController.text),
                        ),
                      );
                    });

                    Navigator.pop(dialogContext);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Menu berhasil ditambahkan sementara'),
                      ),
                    );
                  },
                  child: const Text('Simpan'),
                ),
              ],
            );
          },
        );
      },
    ).then((_) {
      namaController.dispose();
      hargaController.dispose();
      beratController.dispose();
    });
  }

  String _formatRupiah(int value) {
    final digits = value.toString();
    final buffer = StringBuffer();

    for (var i = 0; i < digits.length; i++) {
      buffer.write(digits[i]);
      final remaining = digits.length - i - 1;
      if (remaining > 0 && remaining % 3 == 0) {
        buffer.write('.');
      }
    }

    return 'Rp$buffer';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Kelola Menu'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddMenuDialog,
        icon: const Icon(Icons.add),
        label: const Text('Tambah Menu'),
      ),
      body: _menus.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.restaurant_menu,
                      size: 64,
                      color: Theme.of(context).colorScheme.outline,
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Belum ada menu',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Tambahkan menu makanan atau minuman '
                      'yang tersedia di tokomu.',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: _menus.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final menu = _menus[index];

                return Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      child: Icon(
                        menu.kategori == 'Minuman'
                            ? Icons.local_drink
                            : Icons.restaurant,
                      ),
                    ),
                    title: Text(
                      menu.nama,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    subtitle: Text(
                      '${menu.kategori} • ${menu.beratGram} gram/porsi',
                    ),
                    trailing: Text(
                      _formatRupiah(menu.harga),
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}

class FoodMenu {
  const FoodMenu({
    required this.nama,
    required this.kategori,
    required this.harga,
    required this.beratGram,
  });

  final String nama;
  final String kategori;
  final int harga;
  final int beratGram;
}
