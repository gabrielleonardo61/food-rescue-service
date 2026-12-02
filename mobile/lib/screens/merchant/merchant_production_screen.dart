
import 'package:material_ui/material_ui.dart';

class MerchantProductionScreen extends StatefulWidget {
  const MerchantProductionScreen({super.key});

  @override
  State<MerchantProductionScreen> createState() =>
      _MerchantProductionScreenState();
}

class _MerchantProductionScreenState
    extends State<MerchantProductionScreen> {
  // Data menu sementara.
  // Nantinya daftar ini akan diambil dari API menu milik Peran 1.
  final List<ProductionMenu> _menus = [
    const ProductionMenu(
      id: 1,
      nama: 'Nasi Ayam',
      kategori: 'Makanan',
    ),
    const ProductionMenu(
      id: 2,
      nama: 'Es Teh',
      kategori: 'Minuman',
    ),
    const ProductionMenu(
      id: 3,
      nama: 'Roti Cokelat',
      kategori: 'Snack',
    ),
  ];

  final List<ProductionRecord> _records = [];

  ProductionMenu? _selectedMenu;
  DateTime _selectedDate = DateTime.now();

  final _productionController = TextEditingController();
  final _soldController = TextEditingController();

  int get _totalProduction =>
      _records.fold(0, (total, record) => total + record.production);

  int get _totalSold =>
      _records.fold(0, (total, record) => total + record.sold);

  int get _totalSurplus =>
      _records.fold(0, (total, record) => total + record.surplus);

  @override
  void dispose() {
    _productionController.dispose();
    _soldController.dispose();
    super.dispose();
  }

  String _formatDate(DateTime date) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    return '$day/$month/${date.year}';
  }

  Future<void> _selectDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );

    if (date != null) {
      setState(() {
        _selectedDate = date;
      });
    }
  }

  void _saveRecord() {
    if (_selectedMenu == null) {
      _showMessage('Pilih menu terlebih dahulu.');
      return;
    }

    final production = int.tryParse(_productionController.text);
    final sold = int.tryParse(_soldController.text);

    if (production == null || production < 0) {
      _showMessage('Jumlah produksi harus berupa bilangan bulat nol atau lebih.');
      return;
    }

    if (sold == null || sold < 0) {
      _showMessage('Jumlah terjual harus berupa bilangan bulat nol atau lebih.');
      return;
    }

    if (sold > production) {
      _showMessage('Jumlah terjual tidak boleh melebihi jumlah produksi.');
      return;
    }

    final alreadyExists = _records.any(
      (record) =>
          record.menu.id == _selectedMenu!.id &&
          record.date.year == _selectedDate.year &&
          record.date.month == _selectedDate.month &&
          record.date.day == _selectedDate.day,
    );

    if (alreadyExists) {
      _showMessage('Catatan menu ini untuk tanggal tersebut sudah ada.');
      return;
    }

    setState(() {
      _records.insert(
        0,
        ProductionRecord(
          menu: _selectedMenu!,
          date: _selectedDate,
          production: production,
          sold: sold,
        ),
      );

      _productionController.clear();
      _soldController.clear();
    });

    _showMessage('Catatan produksi berhasil ditambahkan sementara.');
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Widget _buildSummaryCard(
    String title,
    int value,
    IconData icon,
  ) {
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 22),
              const SizedBox(height: 8),
              Text(
                value.toString(),
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                title,
                style: const TextStyle(fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRecordCard(ProductionRecord record) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    record.menu.nama,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ),
                Text(
                  _formatDate(record.date),
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.outline,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _recordValue('Diproduksi', record.production),
                _recordValue('Terjual', record.sold),
                _recordValue('Surplus', record.surplus),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _recordValue(String label, int value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 12),
        ),
        const SizedBox(height: 4),
        Text(
          '$value porsi',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pencatatan Produksi'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Ringkasan Produksi',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _buildSummaryCard(
                'Diproduksi',
                _totalProduction,
                Icons.restaurant,
              ),
              _buildSummaryCard(
                'Terjual',
                _totalSold,
                Icons.shopping_bag,
              ),
              _buildSummaryCard(
                'Surplus',
                _totalSurplus,
                Icons.inventory_2,
              ),
            ],
          ),
          const SizedBox(height: 24),
          const Text(
            'Tambah Catatan Produksi',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<ProductionMenu>(
            initialValue: _selectedMenu,
            decoration: const InputDecoration(
              labelText: 'Pilih menu',
              border: OutlineInputBorder(),
            ),
            items: _menus.map((menu) {
              return DropdownMenuItem(
                value: menu,
                child: Text(menu.nama),
              );
            }).toList(),
            onChanged: (value) {
              setState(() {
                _selectedMenu = value;
              });
            },
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _selectDate,
            icon: const Icon(Icons.calendar_month),
            label: Text('Tanggal: ${_formatDate(_selectedDate)}'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _productionController,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Jumlah produksi (porsi)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _soldController,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Jumlah terjual (porsi)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _saveRecord,
            icon: const Icon(Icons.save),
            label: const Text('Simpan Catatan'),
          ),
          const SizedBox(height: 28),
          const Text(
            'Riwayat Produksi',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          if (_records.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(
                child: Text(
                  'Belum ada catatan produksi.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          else
            ..._records.map(_buildRecordCard),
        ],
      ),
    );
  }
}

class ProductionMenu {
  const ProductionMenu({
    required this.id,
    required this.nama,
    required this.kategori,
  });

  final int id;
  final String nama;
  final String kategori;
}

class ProductionRecord {
  const ProductionRecord({
    required this.menu,
    required this.date,
    required this.production,
    required this.sold,
  });

  final ProductionMenu menu;
  final DateTime date;
  final int production;
  final int sold;

  int get surplus => production - sold;
}
