import 'package:material_ui/material_ui.dart';

/// Konfirmasi dua langkah. Tidak menyebut poin atau sanksi.
Future<bool> konfirmasiBatal(BuildContext context) async {
  Future<bool> tanya(String judul, String isi, String ya) async {
    final jawaban = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(judul),
        content: Text(isi),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Kembali'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(ya),
          ),
        ],
      ),
    );
    return jawaban == true;
  }

  if (!await tanya(
    'Batalkan pesanan?',
    'Pesanan ini akan dibatalkan.',
    'Lanjut',
  )) {
    return false;
  }
  if (!context.mounted) return false;
  return tanya(
    'Yakin batalkan?',
    'Tindakan ini tidak bisa diurungkan.',
    'Ya, batalkan',
  );
}
