import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../auth/auth_state.dart';
import '../core/api_client.dart';
import '../widgets/formulir.dart';
import '../widgets/keadaan_kosong.dart';
import '../widgets/lencana.dart';
import '../widgets/muat_data.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nama = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _pernahKirim = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _nama.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (!_pernahKirim) setState(() => _pernahKirim = true);
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // Jika berhasil, router otomatis pindah ke beranda customer.
      await context.read<AuthState>().registerCustomer(
        _nama.text,
        _email.text,
        _password.text,
      );
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (error) {
      debugPrint('Pendaftaran gagal: $error');
      if (mounted) setState(() => _error = 'Pendaftaran gagal.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final validasi = _pernahKirim
        ? AutovalidateMode.onUserInteraction
        : AutovalidateMode.onUnfocus;

    return Scaffold(
      appBar: AppBar(title: const Text('Daftar Customer')),
      body: LatarPelampung(
        // Column, bukan ListView: isian yang tergulir keluar layar tetap diperiksa.
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Form(
                key: _formKey,
                autovalidateMode: validasi,
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 16,
                    children: [
                      const KepalaDaftar(
                        gambar: 'customer',
                        lencana: Lencana(
                          'Akun langsung aktif',
                          jenis: JenisLencana.sukses,
                          ikon: Icons.bolt_rounded,
                        ),
                        judul: 'Buat akun customer',
                        isi: 'Selamatkan makanan surplus dengan harga hemat di sekitarmu.',
                      ),
                      KartuBagian(
                        judul: 'Informasi akun',
                        ikon: Icons.person_outline_rounded,
                        isi: [
                          TextFormField(
                            key: const Key('nama'),
                            controller: _nama,
                            textCapitalization: TextCapitalization.words,
                            textInputAction: TextInputAction.next,
                            autofillHints: const [AutofillHints.name],
                            decoration: const InputDecoration(
                              labelText: 'Nama lengkap',
                              hintText: 'Contoh: Budi Santoso',
                              prefixIcon: Icon(Icons.person_rounded),
                            ),
                            validator: (value) =>
                                (value ?? '').trim().isEmpty
                                ? 'Nama wajib diisi.'
                                : null,
                          ),
                          TextFormField(
                            key: const Key('email'),
                            controller: _email,
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.next,
                            autocorrect: false,
                            autofillHints: const [AutofillHints.email],
                            decoration: const InputDecoration(
                              labelText: 'Email',
                              hintText: 'nama@email.com',
                              prefixIcon: Icon(Icons.mail_rounded),
                            ),
                            validator: aturanEmail,
                          ),
                          KolomPassword(
                            key: const Key('password'),
                            controller: _password,
                            onSelesai: _submit,
                          ),
                        ],
                      ),
                      if (_error case final pesan?)
                        KotakPesan(
                          jenis: JenisLencana.galat,
                          isi: TeksError(pesan),
                        ),
                      FilledButton(
                        key: const Key('submit'),
                        onPressed: _busy ? null : _submit,
                        child: Text(_busy ? 'Memproses...' : 'Daftar sekarang'),
                      ),
                      Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'Sudah punya akun?',
                            style: tema.textTheme.bodyMedium?.copyWith(
                              color: tema.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          TextButton(
                            onPressed: _busy
                                ? null
                                : () => context.go('/login'),
                            child: const Text('Masuk'),
                          ),
                        ],
                      ),
                      TextButton.icon(
                        onPressed: _busy ? null : () => context.go('/mitra'),
                        icon: const Icon(Icons.storefront_outlined, size: 18),
                        label: const Text('Ingin berjualan atau jadi driver? Daftar Mitra'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
