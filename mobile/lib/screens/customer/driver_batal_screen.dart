import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../customer/pesanan.dart';
import '../../widgets/formulir.dart';
import '../../widgets/lencana.dart';
import '../../widgets/muat_data.dart';
import 'batal_pesanan.dart';

/// Pilihan saat driver membatalkan sebelum mengambil makanan.
class DriverBatalScreen extends StatelessWidget {
  const DriverBatalScreen({super.key, required this.pesananId});

  final int pesananId;

  Future<void> _kirim(BuildContext context, String aksi) async {
    final api = context.read<ApiClient>();
    final berhasil = await jalankanAksi(
      context,
      () => api.post('/pesanan/$pesananId/$aksi'),
    );
    if (berhasil && context.mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final api = context.read<ApiClient>();

    return Scaffold(
      appBar: AppBar(title: const Text('Driver Membatalkan')),
      body: MuatData<List<Pesanan>>(
        ambil: () => ambilPesanan(api, '/pesanan'),
        selang: const Duration(seconds: 10),
        isi: (context, daftar, _) {
          final menunggu = daftar.any(
            (p) => p.id == pesananId && p.status == 'menunggu_customer',
          );
          if (!menunggu) {
            return const [
              KotakPesan(
                jenis: JenisLencana.netral,
                isi: Text('Pesanan ini sudah tidak menunggu jawaban.'),
              ),
            ];
          }
          return [
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 14,
                  children: [
                    const KotakPesan(
                      jenis: JenisLencana.peringatan,
                      isi: Text(
                        'Lanjutkan mencari driver lain? Tanpa jawaban dalam '
                        '5 menit, pesanan dibatalkan.',
                      ),
                    ),
                    TombolAksi(
                      label: 'Lanjutkan cari driver',
                      aksi: () => _kirim(context, 'lanjutkan'),
                    ),
                    TombolAksi(
                      label: 'Batalkan pesanan',
                      utama: false,
                      aksi: () async {
                        if (!await konfirmasiBatal(context) ||
                            !context.mounted) {
                          return;
                        }
                        await _kirim(context, 'batal');
                      },
                    ),
                  ],
                ),
              ),
            ),
          ];
        },
      ),
    );
  }
}
