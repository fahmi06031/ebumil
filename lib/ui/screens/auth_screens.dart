import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../app/design_system/app_colors.dart';
import '../../app/design_system/app_typography.dart';
import '../../state/app_state.dart';
import '../components/app_components.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final email = TextEditingController();
  final password = TextEditingController();
  bool obscure = true;
  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: AutofillGroup(
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(bottom: 42),
                child: Column(
                  children: [
                    Image.asset(
                      'assets/images/auth/login_hero_reference.png',
                      width: double.infinity,
                      fit: BoxFit.fitWidth,
                      semanticLabel:
                          'SIP BUMIL Wabula, pendampingan ibu hamil oleh bidan',
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 30),
                      child: Column(
                        children: [
                          const SizedBox(height: 18),
                          const Text(
                            'Selamat Datang',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Color(0xFF4E2CD1),
                              fontSize: 36,
                              height: 1.12,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.8,
                            ),
                          ),
                          const SizedBox(height: 10),
                          const Text(
                            'Masuk untuk melanjutkan pendampingan kehamilan',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Color(0xFF292638),
                              fontSize: 16,
                              height: 1.4,
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                          const SizedBox(height: 34),
                          _ReferenceLoginField(
                            controller: email,
                            hintText: 'Email',
                            icon: 'mail_outline_rounded',
                            semanticLabel: 'Alamat email',
                            keyboardType: TextInputType.emailAddress,
                            autofillHints: const [AutofillHints.email],
                          ),
                          const SizedBox(height: 18),
                          _ReferenceLoginField(
                            controller: password,
                            hintText: 'Kata Sandi',
                            icon: 'lock_outline_rounded',
                            semanticLabel: 'Kata sandi',
                            obscureText: obscure,
                            autofillHints: const [AutofillHints.password],
                            onSubmitted: (_) => _submit(),
                            suffix: IconButton(
                              tooltip: obscure
                                  ? 'Tampilkan kata sandi'
                                  : 'Sembunyikan kata sandi',
                              onPressed: () =>
                                  setState(() => obscure = !obscure),
                              icon: AppSvgIcon(
                                obscure
                                    ? 'visibility_outlined'
                                    : 'visibility_off_outlined',
                                size: 29,
                              ),
                            ),
                          ),
                          if (app.authNotice != null) ...[
                            const SizedBox(height: 10),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                app.authNotice!,
                                style: AppTypography.caption,
                              ),
                            ),
                          ],
                          if (app.error != null) ...[
                            const SizedBox(height: 12),
                            AppInlineError(message: app.error!),
                          ],
                          if (app.pendingVerificationEmail != null) ...[
                            const SizedBox(height: 8),
                            TextButton.icon(
                              onPressed: app.busy
                                  ? null
                                  : () =>
                                        app.resendEmailVerification(email.text),
                              icon: const AppSvgIcon(
                                'mark_email_unread_outlined',
                              ),
                              label: const Text('Kirim ulang verifikasi'),
                            ),
                          ],
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              style: TextButton.styleFrom(
                                foregroundColor: const Color(0xFF4E2CD1),
                                padding: const EdgeInsets.fromLTRB(
                                  8,
                                  12,
                                  0,
                                  14,
                                ),
                                minimumSize: const Size(48, 48),
                                textStyle: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              onPressed: app.onlineAuth?.configured == true
                                  ? () => context.push('/forgot-password')
                                  : null,
                              child: const Text('Lupa kata sandi?'),
                            ),
                          ),
                          _ReferenceLoginButton(
                            label: app.busy ? 'Memproses...' : 'Masuk',
                            loading: app.busy,
                            onPressed: app.busy ? null : _submit,
                          ),
                          const SizedBox(height: 22),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Text(
                                'Belum memiliki akun?',
                                style: TextStyle(
                                  color: Color(0xFF292638),
                                  fontSize: 16,
                                ),
                              ),
                              TextButton(
                                onPressed: () => context.push('/register'),
                                style: TextButton.styleFrom(
                                  foregroundColor: const Color(0xFF4E2CD1),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                  minimumSize: const Size(48, 48),
                                  textStyle: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                child: const Text('Daftar'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 52),
                          const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              AppSvgIcon(
                                'verified_user_outlined',
                                size: 28,
                                semanticLabel: 'Data terlindungi',
                              ),
                              SizedBox(width: 12),
                              Flexible(
                                child: Text(
                                  'Data kesehatan Anda terlindungi',
                                  style: TextStyle(
                                    color: Color(0xFF292638),
                                    fontSize: 15,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _submit() =>
      context.read<AppState>().login(email.text, password.text);
}

class _ReferenceLoginField extends StatelessWidget {
  const _ReferenceLoginField({
    required this.controller,
    required this.hintText,
    required this.icon,
    required this.semanticLabel,
    this.keyboardType,
    this.autofillHints,
    this.obscureText = false,
    this.onSubmitted,
    this.suffix,
  });

  final TextEditingController controller;
  final String hintText;
  final String icon;
  final String semanticLabel;
  final TextInputType? keyboardType;
  final Iterable<String>? autofillHints;
  final bool obscureText;
  final ValueChanged<String>? onSubmitted;
  final Widget? suffix;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 66,
    child: TextField(
      controller: controller,
      keyboardType: keyboardType,
      autofillHints: autofillHints,
      obscureText: obscureText,
      onSubmitted: onSubmitted,
      style: const TextStyle(
        color: Color(0xFF292638),
        fontSize: 17,
        height: 1.2,
      ),
      decoration: InputDecoration(
        hintText: hintText,
        hintStyle: const TextStyle(
          color: Color(0xFF292638),
          fontSize: 17,
          fontWeight: FontWeight.w400,
        ),
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 18),
        prefixIcon: Padding(
          padding: const EdgeInsets.fromLTRB(20, 17, 18, 17),
          child: AppSvgIcon(icon, size: 30, semanticLabel: semanticLabel),
        ),
        prefixIconConstraints: const BoxConstraints(
          minWidth: 68,
          minHeight: 66,
        ),
        suffixIcon: suffix,
        suffixIconConstraints: const BoxConstraints(
          minWidth: 60,
          minHeight: 66,
        ),
        border: _border,
        enabledBorder: _border,
        focusedBorder: _border.copyWith(
          borderSide: const BorderSide(color: Color(0xFF5737D6), width: 1.6),
        ),
      ),
    ),
  );

  static final _border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(8),
    borderSide: const BorderSide(color: Color(0xFFB8B5C2), width: 1.2),
  );
}

class _ReferenceLoginButton extends StatelessWidget {
  const _ReferenceLoginButton({
    required this.label,
    required this.loading,
    required this.onPressed,
    this.height = 64,
  });

  final String label;
  final bool loading;
  final VoidCallback? onPressed;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    height: height,
    child: DecoratedBox(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF5B35DF), Color(0xFF4726C8)],
        ),
        borderRadius: BorderRadius.circular(8),
      ),
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: Colors.transparent,
          disabledBackgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        child: loading
            ? const SizedBox.square(
                dimension: 22,
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 2.4,
                ),
              )
            : Text(label),
      ),
    ),
  );
}

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final email = TextEditingController();

  @override
  void dispose() {
    email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return AppSoftGradientScaffold(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 52, 22, 28),
        child: Column(
          children: [
            const AppSvgIcon('mark_email_read_outlined', size: 58),
            const SizedBox(height: 18),
            AppSurfaceCard(
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Reset kata sandi',
                    style: AppTypography.pageTitle,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Masukkan email akun. Supabase akan mengirim tautan pemulihan yang aman.',
                    style: AppTypography.caption,
                  ),
                  const SizedBox(height: 22),
                  TextField(
                    controller: email,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    decoration: const InputDecoration(
                      labelText: 'Email',
                      prefixIcon: AppSvgIcon('mail_outline_rounded'),
                    ),
                  ),
                  if (app.error != null) ...[
                    const SizedBox(height: 12),
                    AppInlineError(message: app.error!),
                  ],
                  if (app.authNotice != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      app.authNotice!,
                      style: const TextStyle(color: AppColors.success),
                    ),
                  ],
                  const SizedBox(height: 20),
                  AppPillButton(
                    label: app.busy ? 'Mengirim...' : 'Kirim tautan reset',
                    icon: 'send_rounded',
                    loading: app.busy,
                    onPressed: app.busy
                        ? null
                        : () => context.read<AppState>().requestPasswordReset(
                            email.text,
                          ),
                  ),
                  const SizedBox(height: 8),
                  Center(
                    child: TextButton.icon(
                      onPressed: () => context.go('/login'),
                      icon: const AppSvgIcon('arrow_back_rounded'),
                      label: const Text('Kembali ke login'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({super.key});

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final password = TextEditingController();
  final confirmation = TextEditingController();
  bool obscure = true;

  @override
  void dispose() {
    password.dispose();
    confirmation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return AppSoftGradientScaffold(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 52, 22, 28),
        child: AppSurfaceCard(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const AppSvgIcon('password_rounded', size: 52),
              const SizedBox(height: 16),
              const Text(
                'Buat kata sandi baru',
                style: AppTypography.pageTitle,
              ),
              const SizedBox(height: 8),
              const Text(
                'Tautan pemulihan telah diverifikasi. Gunakan minimal 8 karakter.',
                style: AppTypography.caption,
              ),
              const SizedBox(height: 22),
              TextField(
                controller: password,
                obscureText: obscure,
                autofillHints: const [AutofillHints.newPassword],
                decoration: InputDecoration(
                  labelText: 'Kata sandi baru',
                  prefixIcon: const AppSvgIcon('lock_outline_rounded'),
                  suffixIcon: IconButton(
                    onPressed: () => setState(() => obscure = !obscure),
                    icon: AppSvgIcon(
                      obscure
                          ? 'visibility_outlined'
                          : 'visibility_off_outlined',
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: confirmation,
                obscureText: obscure,
                onSubmitted: (_) => _submit(),
                decoration: const InputDecoration(
                  labelText: 'Ulangi kata sandi baru',
                  prefixIcon: AppSvgIcon('verified_user_outlined'),
                ),
              ),
              if (app.error != null) ...[
                const SizedBox(height: 12),
                AppInlineError(message: app.error!),
              ],
              const SizedBox(height: 20),
              AppPillButton(
                label: app.busy ? 'Memperbarui...' : 'Simpan kata sandi',
                icon: 'check_rounded',
                loading: app.busy,
                onPressed: app.busy ? null : _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _submit() async {
    if (password.text != confirmation.text) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Konfirmasi kata sandi tidak sama.')),
      );
      return;
    }
    final ok = await context.read<AppState>().completePasswordReset(
      password.text,
    );
    if (ok && mounted) context.go('/login');
  }
}

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});
  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final formKey = GlobalKey<FormState>();
  final name = TextEditingController();
  final email = TextEditingController();
  final phone = TextEditingController();
  final password = TextEditingController();
  bool consent = false;
  bool obscure = true;

  @override
  void dispose() {
    name.dispose();
    email.dispose();
    phone.dispose();
    password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 6, 24, 40),
              child: Form(
                key: formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      height: 78,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Align(
                            alignment: Alignment.centerLeft,
                            child: IconButton(
                              tooltip: 'Kembali ke login',
                              onPressed: () => context.go('/login'),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints.tightFor(
                                width: 48,
                                height: 48,
                              ),
                              icon: const AppSvgIcon(
                                'arrow_back_rounded',
                                size: 30,
                                semanticLabel: 'Kembali',
                              ),
                            ),
                          ),
                          Image.asset(
                            'assets/images/auth/register_logo_reference.png',
                            width: 175,
                            fit: BoxFit.contain,
                            semanticLabel: 'SIP BUMIL Wabula',
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Buat Akun',
                      style: TextStyle(
                        color: Color(0xFF4E2CD1),
                        fontSize: 32,
                        height: 1.12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.8,
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Lengkapi data untuk memulai pendampingan',
                      style: TextStyle(
                        color: Color(0xFF292638),
                        fontSize: 16,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 18),
                    _ReferenceRegisterField(
                      controller: name,
                      hintText: 'Nama Lengkap',
                      icon: 'person_outline_rounded',
                      semanticLabel: 'Nama lengkap',
                      textCapitalization: TextCapitalization.words,
                      autofillHints: const [AutofillHints.name],
                      validator: (value) => (value?.trim().length ?? 0) < 3
                          ? 'Masukkan nama lengkap.'
                          : null,
                    ),
                    const SizedBox(height: 18),
                    _ReferenceRegisterField(
                      controller: email,
                      hintText: 'Email',
                      icon: 'mail_outline_rounded',
                      semanticLabel: 'Alamat email',
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      validator: (value) => !(value?.contains('@') ?? false)
                          ? 'Masukkan email yang valid.'
                          : null,
                    ),
                    const SizedBox(height: 18),
                    _ReferenceRegisterField(
                      controller: phone,
                      hintText: 'Nomor HP',
                      icon: 'call_outlined',
                      semanticLabel: 'Nomor HP',
                      keyboardType: TextInputType.phone,
                      autofillHints: const [AutofillHints.telephoneNumber],
                    ),
                    const SizedBox(height: 18),
                    _ReferenceRegisterField(
                      controller: password,
                      hintText: 'Kata Sandi',
                      icon: 'lock_outline_rounded',
                      semanticLabel: 'Kata sandi',
                      obscureText: obscure,
                      autofillHints: const [AutofillHints.newPassword],
                      validator: (value) => (value?.length ?? 0) < 8
                          ? 'Minimal 8 karakter.'
                          : null,
                      suffix: IconButton(
                        tooltip: obscure
                            ? 'Tampilkan kata sandi'
                            : 'Sembunyikan kata sandi',
                        onPressed: () => setState(() => obscure = !obscure),
                        icon: AppSvgIcon(
                          obscure
                              ? 'visibility_outlined'
                              : 'visibility_off_outlined',
                          size: 29,
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    InkWell(
                      onTap: () => setState(() => consent = !consent),
                      borderRadius: BorderRadius.circular(6),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            SizedBox.square(
                              dimension: 30,
                              child: Checkbox(
                                value: consent,
                                onChanged: (value) =>
                                    setState(() => consent = value ?? false),
                                side: const BorderSide(
                                  color: Color(0xFF4E2CD1),
                                  width: 1.8,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            const Expanded(
                              child: Text.rich(
                                TextSpan(
                                  style: TextStyle(
                                    color: Color(0xFF292638),
                                    fontSize: 15.5,
                                    height: 1.35,
                                  ),
                                  children: [
                                    TextSpan(text: 'Saya menyetujui '),
                                    TextSpan(
                                      text: 'Kebijakan Privasi',
                                      style: TextStyle(
                                        color: Color(0xFF4E2CD1),
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (app.error != null) ...[
                      const SizedBox(height: 12),
                      AppInlineError(message: app.error!),
                    ],
                    if (app.authNotice != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        app.authNotice!,
                        style: const TextStyle(color: AppColors.success),
                      ),
                    ],
                    if (app.pendingVerificationEmail != null) ...[
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: app.busy
                            ? null
                            : () => app.resendEmailVerification(email.text),
                        icon: const AppSvgIcon('mark_email_unread_outlined'),
                        label: const Text('Kirim ulang verifikasi'),
                      ),
                    ],
                    const SizedBox(height: 18),
                    _ReferenceLoginButton(
                      label: app.busy ? 'Menyimpan...' : 'Daftar',
                      loading: app.busy,
                      height: 58,
                      onPressed: app.busy ? null : _submit,
                    ),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Text(
                          'Sudah memiliki akun?',
                          style: TextStyle(
                            color: Color(0xFF292638),
                            fontSize: 16,
                          ),
                        ),
                        TextButton(
                          onPressed: () => context.go('/login'),
                          style: TextButton.styleFrom(
                            foregroundColor: const Color(0xFF4E2CD1),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            minimumSize: const Size(48, 48),
                            textStyle: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          child: const Text('Masuk'),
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
    );
  }

  Future<void> _submit() async {
    if (!formKey.currentState!.validate()) return;
    if (!consent) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Persetujuan akun wajib diberikan.')),
      );
      return;
    }
    final ok = await context.read<AppState>().register(
      name.text,
      email.text,
      password.text,
    );
    if (ok && mounted) context.go('/login');
  }
}

class _ReferenceRegisterField extends StatelessWidget {
  const _ReferenceRegisterField({
    required this.controller,
    required this.hintText,
    required this.icon,
    required this.semanticLabel,
    this.keyboardType,
    this.autofillHints,
    this.textCapitalization = TextCapitalization.none,
    this.obscureText = false,
    this.validator,
    this.suffix,
  });

  final TextEditingController controller;
  final String hintText;
  final String icon;
  final String semanticLabel;
  final TextInputType? keyboardType;
  final Iterable<String>? autofillHints;
  final TextCapitalization textCapitalization;
  final bool obscureText;
  final FormFieldValidator<String>? validator;
  final Widget? suffix;

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: controller,
    keyboardType: keyboardType,
    autofillHints: autofillHints,
    textCapitalization: textCapitalization,
    obscureText: obscureText,
    validator: validator,
    style: const TextStyle(color: Color(0xFF292638), fontSize: 17, height: 1.2),
    decoration: InputDecoration(
      hintText: hintText,
      hintStyle: const TextStyle(
        color: Color(0xFF292638),
        fontSize: 17,
        fontWeight: FontWeight.w400,
      ),
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
      prefixIcon: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 18, 14),
        child: AppSvgIcon(icon, size: 30, semanticLabel: semanticLabel),
      ),
      prefixIconConstraints: const BoxConstraints(minWidth: 68, minHeight: 60),
      suffixIcon: suffix,
      suffixIconConstraints: const BoxConstraints(minWidth: 60, minHeight: 60),
      border: _border,
      enabledBorder: _border,
      focusedBorder: _border.copyWith(
        borderSide: const BorderSide(color: Color(0xFF5737D6), width: 1.6),
      ),
      errorBorder: _border.copyWith(
        borderSide: const BorderSide(color: AppColors.error, width: 1.4),
      ),
      focusedErrorBorder: _border.copyWith(
        borderSide: const BorderSide(color: AppColors.error, width: 1.6),
      ),
    ),
  );

  static final _border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(8),
    borderSide: const BorderSide(color: Color(0xFFB8B5C2), width: 1.2),
  );
}
