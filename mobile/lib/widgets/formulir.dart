import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import 'lencana.dart';

/// Kepala layar pendaftaran: ilustrasi, lencana opsional, judul, dan penjelas.
/// [gambar] adalah nama berkas di assets/ilustrasi/.
class KepalaDaftar extends StatelessWidget {
  const KepalaDaftar({
    super.key,
    required this.gambar,
    required this.judul,
    required this.isi,
    this.lencana,
  });

  final String gambar;
  final String judul;
  final String isi;
  final Widget? lencana;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Column(
      children: [
        Container(
          width: 120,
          height: 120,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: tema.colorScheme.primaryContainer.withValues(alpha: 0.45),
            shape: BoxShape.circle,
          ),
          child: Image.asset(
            'assets/ilustrasi/$gambar.png',
            fit: BoxFit.contain,
            excludeFromSemantics: true,
          ),
        ),
        if (lencana != null) ...[const SizedBox(height: 12), lencana!],
        const SizedBox(height: 12),
        Text(judul, style: tema.textTheme.headlineSmall, textAlign: TextAlign.center),
        const SizedBox(height: 6),
        Text(
          isi,
          style: tema.textTheme.bodyMedium?.copyWith(
            color: tema.colorScheme.onSurfaceVariant,
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

/// Kartu putih untuk mengelompokkan satu bagian form dengan judul berikon.
class KartuBagian extends StatelessWidget {
  const KartuBagian({
    super.key,
    required this.judul,
    required this.isi,
    this.ikon,
    this.keterangan,
  });

  final String judul;
  final List<Widget> isi;
  final IconData? ikon;
  final String? keterangan;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (ikon != null) ...[
                  Icon(ikon, size: 20, color: tema.colorScheme.primary),
                  const SizedBox(width: 8),
                ],
                Expanded(child: Text(judul, style: tema.textTheme.titleMedium)),
              ],
            ),
            if (keterangan != null) ...[
              const SizedBox(height: 4),
              Text(
                keterangan!,
                style: tema.textTheme.bodySmall?.copyWith(
                  color: tema.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 14),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 14,
              children: isi,
            ),
          ],
        ),
      ),
    );
  }
}

/// Kotak pesan berwarna sesuai arti (error, peringatan, info, sukses).
class KotakPesan extends StatelessWidget {
  const KotakPesan({
    super.key,
    required this.jenis,
    required this.isi,
    this.ikon,
  });

  final JenisLencana jenis;
  final Widget isi;
  final IconData? ikon;

  @override
  Widget build(BuildContext context) {
    final w = Theme.of(context).colorScheme;
    final (latar, depan, ikonBawaan) = switch (jenis) {
      JenisLencana.galat => (
        w.errorContainer,
        w.onErrorContainer,
        Icons.error_outline_rounded,
      ),
      JenisLencana.peringatan => (
        w.secondaryContainer,
        w.onSecondaryContainer,
        Icons.warning_amber_rounded,
      ),
      JenisLencana.sukses => (
        w.tertiaryContainer,
        w.onTertiaryContainer,
        Icons.check_circle_outline_rounded,
      ),
      JenisLencana.brand => (
        w.primaryContainer,
        w.onPrimaryContainer,
        Icons.info_outline_rounded,
      ),
      _ => (w.surfaceContainerHighest, w.onSurfaceVariant, Icons.info_outline_rounded),
    };
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: latar,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(ikon ?? ikonBawaan, size: 20, color: depan),
          const SizedBox(width: 10),
          Expanded(
            child: DefaultTextStyle.merge(
              style: TextStyle(color: depan),
              child: isi,
            ),
          ),
        ],
      ),
    );
  }
}

// Aturannya sama dengan auth_service.register di backend.
String? aturanPassword(String? value) {
  final password = value ?? '';
  if (password.length < 8) return 'Password minimal 8 karakter.';
  if (utf8.encode(password).length > 72) return 'Password terlalu panjang.';
  return null;
}

final _polaEmail = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
final _polaHp = RegExp(r'^(\+62|0)8\d{8,11}$');
final _polaSim = RegExp(r'^\d{12,16}$');
final _polaPlat = RegExp(r'^[A-Z]{1,2} ?\d{1,4}( ?[A-Z]{1,3})?$');
final _polaNib = RegExp(r'^\d{13}$');

String? aturanEmail(String? value) {
  final teks = (value ?? '').trim();
  if (teks.isEmpty) return 'Email wajib diisi.';
  if (!_polaEmail.hasMatch(teks)) return 'Format email tidak valid.';
  return null;
}

String? aturanHp(String? value) {
  final bersih = (value ?? '').replaceAll(RegExp(r'[\s-]'), '');
  if (bersih.isEmpty) return 'Nomor HP wajib diisi.';
  if (!_polaHp.hasMatch(bersih)) {
    return 'Gunakan nomor HP Indonesia (08... atau +628..., 10–13 digit).';
  }
  return null;
}

String? aturanSim(String? value) {
  final bersih = (value ?? '').replaceAll(RegExp(r'[\s-]'), '');
  if (bersih.isEmpty) return 'Nomor SIM C wajib diisi.';
  if (!_polaSim.hasMatch(bersih)) return 'Nomor SIM C harus 12–16 angka.';
  return null;
}

String? aturanPlat(String? value) {
  final rapi = (value ?? '').trim().toUpperCase().replaceAll(RegExp(r'\s+'), ' ');
  if (rapi.isEmpty) return 'Plat nomor wajib diisi.';
  if (!_polaPlat.hasMatch(rapi)) {
    return 'Format plat tidak valid (contoh: B 1234 KJA).';
  }
  return null;
}

String? aturanNib(String? value) {
  final bersih = (value ?? '').replaceAll(RegExp(r'[\s-]'), '');
  if (bersih.isEmpty) return null; // opsional
  if (!_polaNib.hasMatch(bersih)) return 'NIB harus terdiri dari 13 angka.';
  return null;
}

/// Isian password dengan tombol lihat/sembunyikan.
class KolomPassword extends StatefulWidget {
  const KolomPassword({
    super.key,
    required this.controller,
    this.onSelesai,
    this.textInputAction = TextInputAction.done,
    this.autovalidateMode,
  });

  final TextEditingController controller;
  final VoidCallback? onSelesai;
  final TextInputAction textInputAction;
  final AutovalidateMode? autovalidateMode;

  @override
  State<KolomPassword> createState() => _KolomPasswordState();
}

class _KolomPasswordState extends State<KolomPassword> {
  bool _tampil = false;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: widget.controller,
      obscureText: !_tampil,
      autocorrect: false,
      enableSuggestions: false,
      textInputAction: widget.textInputAction,
      autovalidateMode: widget.autovalidateMode,
      autofillHints: const [AutofillHints.newPassword],
      validator: aturanPassword,
      onFieldSubmitted: (_) => widget.onSelesai?.call(),
      decoration: InputDecoration(
        labelText: 'Password',
        helperText: 'Minimal 8 karakter',
        prefixIcon: const Icon(Icons.lock_rounded),
        suffixIcon: IconButton(
          tooltip: _tampil ? 'Sembunyikan password' : 'Lihat password',
          icon: Icon(
            _tampil ? Icons.visibility_off_rounded : Icons.visibility_rounded,
          ),
          onPressed: () => setState(() => _tampil = !_tampil),
        ),
      ),
    );
  }
}
