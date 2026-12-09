import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../auth/auth_state.dart';
import '../core/api_client.dart';
import '../widgets/formulir.dart';
import '../widgets/keadaan_kosong.dart';
import '../widgets/lencana.dart';
import '../widgets/muat_data.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _tampilPassword = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // Jika berhasil, router otomatis pindah ke beranda sesuai role.
      await context.read<AuthState>().login(_email.text, _password.text);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (error) {
      debugPrint('Login gagal: $error');
      if (mounted) setState(() => _error = 'Login gagal.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Masuk')),
      body: LatarPelampung(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Form(
                key: _formKey,
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 16,
                    children: [
                      Image.asset(
                        'assets/logo/logo.png',
                        height: 76,
                        excludeFromSemantics: true,
                      ),
                      Text(
                        'Selamat datang kembali',
                        style: tema.textTheme.headlineSmall,
                        textAlign: TextAlign.center,
                      ),
                      KartuBagian(
                        judul: 'Masuk ke akun Anda',
                        ikon: Icons.login_rounded,
                        isi: [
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
                            validator: (value) => (value ?? '').trim().isEmpty
                                ? 'Email wajib diisi.'
                                : null,
                          ),
                          TextFormField(
                            key: const Key('password'),
                            controller: _password,
                            obscureText: !_tampilPassword,
                            autocorrect: false,
                            enableSuggestions: false,
                            autofillHints: const [AutofillHints.password],
                            decoration: InputDecoration(
                              labelText: 'Password',
                              prefixIcon: const Icon(Icons.lock_rounded),
                              suffixIcon: IconButton(
                                tooltip: _tampilPassword
                                    ? 'Sembunyikan password'
                                    : 'Lihat password',
                                icon: Icon(
                                  _tampilPassword
                                      ? Icons.visibility_off_rounded
                                      : Icons.visibility_rounded,
                                ),
                                onPressed: () => setState(
                                  () => _tampilPassword = !_tampilPassword,
                                ),
                              ),
                            ),
                            validator: (value) => (value ?? '').isEmpty
                                ? 'Password wajib diisi.'
                                : null,
                            onFieldSubmitted: (_) => _submit(),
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
                        child: Text(_busy ? 'Memproses...' : 'Masuk'),
                      ),
                      Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'Belum punya akun?',
                            style: tema.textTheme.bodyMedium?.copyWith(
                              color: tema.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          TextButton(
                            onPressed: _busy
                                ? null
                                : () => context.go('/daftar'),
                            child: const Text('Daftar Customer'),
                          ),
                        ],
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
