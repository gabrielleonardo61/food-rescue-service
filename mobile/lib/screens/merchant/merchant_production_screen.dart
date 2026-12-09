
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';

class MerchantProductionScreen extends StatefulWidget {
  const MerchantProductionScreen({super.key});

  @override
  State<MerchantProductionScreen> createState() =>
      _MerchantProductionScreenState();
}

class _MerchantProductionScreenState
    extends State<MerchantProductionScreen> {
  late final ApiClient _api;

  List<ProductionMenu> _menus = [];
  List<ProductionRecord> _records = [];

  ProductionMenu? _selectedMenu;
  DateTime _selectedDate = DateTime.now();

  final _productionController = TextEditingController();
  final _soldController = TextEditingController();

  int _totalProduction = 0;
  int _totalSold = 0;
  int _totalSurplus = 0;

  bool _isLoading = true;
  bool _isSaving = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _api = context.read<ApiClient>()..terputus.addListener(_sambungan);
    _loadData();
  }

  // Tersambung lagi: muat ulang, supaya hasil simpan yang tadi gagal dikirim juga
  // terlihat. Menu, tanggal, dan isian yang dipilih tetap.
  void _sambungan() {
    if (!_api.terputus.value) _loadData();
  }

  @override
  void dispose() {
    _api.terputus.removeListener(_sambungan);
    _productionController.dispose();
    _soldController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final results = await Future.wait([
        _api.get('/merchant/menu'),
        _api.get('/merchant/produksi'),
        _api.get('/merchant/dashboard'),
      ]);

      final menuData = results[0] as List;
      final recordData = results[1] as List;
      final dashboardData = Map<String, dynamic>.from(
        results[2] as Map,
      );
      final summary = Map<String, dynamic>.from(
        dashboardData['summary'] as Map,
      );

      final menus = menuData
          .map(
            (item) => ProductionMenu.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .where((menu) => menu.aktif)
          .toList();

      final records = recordData
          .map(
            (item) => ProductionRecord.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList();

      if (!mounted) return;

      setState(() {
        _menus = menus;
        _records = records;

        _totalProduction =
            (summary['total_produksi'] as num?)?.toInt() ?? 0;
        _totalSold =
            (summary['total_terjual'] as num?)?.toInt() ?? 0;
        _totalSurplus =
            (summary['total_surplus'] as num?)?.toInt() ?? 0;

        if (_selectedMenu != null) {
          final matchingMenus = menus.where(
            (menu) => menu.id == _selectedMenu!.id,
          );
          _selectedMenu =
              matchingMenus.isEmpty ? null : matchingMenus.first;
        }
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _errorMessage = error.toString();
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  String _formatDate(DateTime date) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    return '$day/$month/${date.year}';
  }

  String _toApiDate(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }

  Future<void> _selectDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );

    if (date != null && mounted) {
      setState(() {
        _selectedDate = date;
      });
    }
  }

  Future<void> _saveRecord() async {
    if (_selectedMenu == null) {
      _showMessage('Pilih menu terlebih dahulu.');
      return;
    }

    final production = int.tryParse(_productionController.text.trim());
    final sold = int.tryParse(_soldController.text.trim());

    if (production == null || production < 0) {
      _showMessage(
        'Jumlah produksi harus berupa bilangan bulat nol atau lebih.',
      );
      return;
    }

    if (sold == null || sold < 0) {
      _showMessage(
        'Jumlah terjual harus berupa bilangan bulat nol atau lebih.',
      );
      return;
    }

    if (sold > production) {
      _showMessage(
        'Jumlah terjual tidak boleh melebihi jumlah produksi.',
      );
      return;
    }

    final alreadyExists = _records.any(
      (record) =>
          record.menuId == _selectedMenu!.id &&
          record.date.year == _selectedDate.year &&
          record.date.month == _selectedDate.month &&
          record.date.day == _selectedDate.day,
    );

    if (alreadyExists) {
      _showMessage(
        'Catatan menu ini untuk tanggal tersebut sudah ada.',
      );
      return;
    }

    final messenger = ScaffoldMessenger.of(context);

    setState(() {
      _isSaving = true;
    });

    try {
      await _api.post('/merchant/produksi', {
        'food_item_id': _selectedMenu!.id,
        'tanggal': _toApiDate(_selectedDate),
        'jumlah_produksi': production,
        'jumlah_terjual': sold,
      });

      if (!mounted) return;

      _productionController.clear();
      _soldController.clear();

      await _loadData();

      if (!mounted) return;

      messenger.showSnackBar(
        const SnackBar(
          content: Text('Catatan produksi berhasil disimpan.'),
        ),
      );
    } catch (error) {
      if (!mounted) return;

      messenger.showSnackBar(
        SnackBar(
          content: Text('Gagal menyimpan catatan: $error'),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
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
                    record.menuName,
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

  Widget _buildContent() {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    }

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 40),
              const SizedBox(height: 12),
              const Text(
                'Gagal memuat data produksi.',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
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
          if (_menus.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Belum ada menu aktif. Tambahkan menu terlebih dahulu '
                  'sebelum mencatat produksi.',
                ),
              ),
            )
          else
            DropdownButtonFormField<ProductionMenu>(
              style: Theme.of(context).textTheme.bodyLarge,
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
              onChanged: _isSaving
                  ? null
                  : (value) {
                      setState(() {
                        _selectedMenu = value;
                      });
                    },
            ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _isSaving ? null : _selectDate,
            icon: const Icon(Icons.calendar_month),
            label: Text(
              'Tanggal: ${_formatDate(_selectedDate)}',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _productionController,
            enabled: !_isSaving,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Jumlah produksi (porsi)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _soldController,
            enabled: !_isSaving,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Jumlah terjual (porsi)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _isSaving || _menus.isEmpty
                ? null
                : _saveRecord,
            icon: _isSaving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                    ),
                  )
                : const Icon(Icons.save),
            label: Text(
              _isSaving ? 'Menyimpan...' : 'Simpan Catatan',
            ),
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pencatatan Produksi'),
      ),
      body: _buildContent(),
    );
  }
}

class ProductionMenu {
  const ProductionMenu({
    required this.id,
    required this.nama,
    required this.kategori,
    required this.aktif,
  });

  final int id;
  final String nama;
  final String kategori;
  final bool aktif;

  factory ProductionMenu.fromJson(Map<String, dynamic> json) {
    return ProductionMenu(
      id: (json['id'] as num).toInt(),
      nama: json['nama_menu'] as String,
      kategori: json['kategori'] as String? ?? '',
      aktif: json['aktif'] == true || json['aktif'] == 1,
    );
  }
}

class ProductionRecord {
  const ProductionRecord({
    required this.id,
    required this.menuId,
    required this.menuName,
    required this.date,
    required this.production,
    required this.sold,
    required this.surplus,
  });

  final int id;
  final int menuId;
  final String menuName;
  final DateTime date;
  final int production;
  final int sold;
  final int surplus;

  factory ProductionRecord.fromJson(Map<String, dynamic> json) {
    return ProductionRecord(
      id: (json['id'] as num).toInt(),
      menuId: (json['food_item_id'] as num?)?.toInt() ?? 0,
      menuName: json['nama_menu'] as String,
      date: DateTime.parse(json['tanggal'] as String),
      production: (json['jumlah_produksi'] as num).toInt(),
      sold: (json['jumlah_terjual'] as num).toInt(),
      surplus: (json['surplus'] as num).toInt(),
    );
  }
}
