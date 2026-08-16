import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../app/design_system/app_colors.dart';
import '../../app/design_system/app_typography.dart';
import '../../state/app_state.dart';
import '../components/app_components.dart';

class _AuthSplitLayout extends StatelessWidget {
  const _AuthSplitLayout({
    required this.title,
    required this.subtitle,
    required this.form,
    required this.visualTitle,
    required this.visualSubtitle,
  });

  final String title;
  final String subtitle;
  final String visualTitle;
  final String visualSubtitle;
  final Widget form;

  @override
  Widget build(BuildContext context) => AppSoftGradientScaffold(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 52, 22, 28),
      child: Column(
        children: [
          Container(
            width: 74,
            height: 74,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white,
            ),
            child: const Icon(
              Icons.pregnant_woman_rounded,
              size: 42,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'SIP BUMIL',
            style: AppTypography.pageTitle.copyWith(
              color: AppColors.primaryDark,
            ),
          ),
          Text(visualSubtitle, style: AppTypography.caption),
          const SizedBox(height: 32),
          AppSurfaceCard(
            padding: const EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppTypography.pageTitle),
                const SizedBox(height: 6),
                Text(subtitle, style: AppTypography.caption),
                const SizedBox(height: 24),
                form,
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final email = TextEditingController(text: 'ibu@sipbumil.id');
  final password = TextEditingController(text: 'demo123');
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
    return _AuthSplitLayout(
      title: 'Selamat datang',
      subtitle: 'Kelola jadwal dan informasi kesehatan Anda.',
      visualTitle: 'SIP BUMIL',
      visualSubtitle: 'Layanan kesehatan ibu dan bayi di Desa Wabula.',
      form: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: email,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
              labelText: 'Email',
              prefixIcon: Icon(Icons.mail_outline_rounded),
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: password,
            obscureText: obscure,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: 'Kata sandi',
              prefixIcon: const Icon(Icons.lock_outline_rounded),
              suffixIcon: IconButton(
                tooltip: obscure
                    ? 'Tampilkan kata sandi'
                    : 'Sembunyikan kata sandi',
                onPressed: () => setState(() => obscure = !obscure),
                icon: Icon(
                  obscure
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
              ),
            ),
          ),
          if (app.authNotice != null) ...[
            const SizedBox(height: 8),
            Text(app.authNotice!, style: AppTypography.caption),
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
                  : () => app.resendEmailVerification(email.text),
              icon: const Icon(Icons.mark_email_unread_outlined),
              label: const Text('Kirim ulang verifikasi'),
            ),
          ],
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: app.onlineAuth?.configured == true
                  ? () => context.push('/forgot-password')
                  : null,
              child: const Text('Lupa kata sandi?'),
            ),
          ),
          const SizedBox(height: 8),
          AppPillButton(
            label: app.busy ? 'Memproses...' : 'Masuk',
            icon: Icons.arrow_forward_rounded,
            loading: app.busy,
            onPressed: app.busy ? null : _submit,
          ),
          const SizedBox(height: 12),
          Center(
            child: TextButton(
              onPressed: () => context.push('/register'),
              child: const Text('Belum punya akun? Daftar'),
            ),
          ),
          if (app.onlineAuth?.configured != true) ...[
            const Divider(height: 24),
            const Text('Akun demo', style: AppTypography.cardTitle),
            _DemoRow(
              role: 'Ibu Hamil',
              email: 'ibu@sipbumil.id',
              onTap: () => setState(() {
                email.text = 'ibu@sipbumil.id';
                password.text = 'demo123';
              }),
            ),
            _DemoRow(
              role: 'Bidan',
              email: 'bidan@sipbumil.id',
              onTap: () => setState(() {
                email.text = 'bidan@sipbumil.id';
                password.text = 'demo123';
              }),
            ),
            _DemoRow(
              role: 'Admin',
              email: 'admin@sipbumil.id',
              onTap: () => setState(() {
                email.text = 'admin@sipbumil.id';
                password.text = 'demo123';
              }),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _submit() =>
      context.read<AppState>().login(email.text, password.text);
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
            const Icon(
              Icons.mark_email_read_outlined,
              size: 58,
              color: AppColors.primary,
            ),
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
                      prefixIcon: Icon(Icons.mail_outline_rounded),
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
                    icon: Icons.send_rounded,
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
                      icon: const Icon(Icons.arrow_back_rounded),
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
              const Icon(
                Icons.password_rounded,
                size: 52,
                color: AppColors.primary,
              ),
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
                  prefixIcon: const Icon(Icons.lock_outline_rounded),
                  suffixIcon: IconButton(
                    onPressed: () => setState(() => obscure = !obscure),
                    icon: Icon(
                      obscure
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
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
                  prefixIcon: Icon(Icons.verified_user_outlined),
                ),
              ),
              if (app.error != null) ...[
                const SizedBox(height: 12),
                AppInlineError(message: app.error!),
              ],
              const SizedBox(height: 20),
              AppPillButton(
                label: app.busy ? 'Memperbarui...' : 'Simpan kata sandi',
                icon: Icons.check_rounded,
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

class _DemoRow extends StatelessWidget {
  const _DemoRow({
    required this.role,
    required this.email,
    required this.onTap,
  });
  final String role;
  final String email;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(12),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          SizedBox(
            width: 78,
            child: Text(
              role,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          Expanded(child: Text(email, style: AppTypography.caption)),
          const Icon(
            Icons.touch_app_rounded,
            size: 18,
            color: AppColors.primary,
          ),
        ],
      ),
    ),
  );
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
  final password = TextEditingController();
  bool consent = false;
  @override
  void dispose() {
    name.dispose();
    email.dispose();
    password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return _AuthSplitLayout(
      title: 'Daftar akun',
      subtitle: 'Buat akun Ibu Hamil Anda.',
      visualTitle: 'Selamat datang',
      visualSubtitle: 'Mulai perjalanan kehamilan Anda bersama SIP BUMIL.',
      form: Form(
        key: formKey,
        child: Column(
          children: [
            TextFormField(
              controller: name,
              textCapitalization: TextCapitalization.words,
              validator: (v) =>
                  (v?.trim().length ?? 0) < 3 ? 'Masukkan nama lengkap.' : null,
              decoration: const InputDecoration(
                labelText: 'Nama lengkap',
                prefixIcon: Icon(Icons.person_outline_rounded),
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: email,
              keyboardType: TextInputType.emailAddress,
              validator: (v) => !(v?.contains('@') ?? false)
                  ? 'Masukkan email yang valid.'
                  : null,
              decoration: const InputDecoration(
                labelText: 'Email',
                prefixIcon: Icon(Icons.mail_outline_rounded),
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: password,
              obscureText: true,
              validator: (v) =>
                  (v?.length ?? 0) < 8 ? 'Minimal 8 karakter.' : null,
              decoration: const InputDecoration(
                labelText: 'Kata sandi',
                prefixIcon: Icon(Icons.lock_outline_rounded),
              ),
            ),
            const SizedBox(height: 8),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: consent,
              onChanged: (value) => setState(() => consent = value ?? false),
              title: const Text('Saya menyetujui kebijakan akun'),
              controlAffinity: ListTileControlAffinity.leading,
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
                icon: const Icon(Icons.mark_email_unread_outlined),
                label: const Text('Kirim ulang verifikasi'),
              ),
            ],
            const SizedBox(height: 16),
            AppPillButton(
              label: app.busy ? 'Menyimpan...' : 'Daftar',
              loading: app.busy,
              onPressed: app.busy
                  ? null
                  : () async {
                      if (!formKey.currentState!.validate()) return;
                      if (!consent) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Persetujuan akun wajib diberikan.'),
                          ),
                        );
                        return;
                      }
                      final ok = await context.read<AppState>().register(
                        name.text,
                        email.text,
                        password.text,
                      );
                      if (ok && context.mounted) context.go('/login');
                    },
            ),
            const SizedBox(height: 10),
            Center(
              child: TextButton(
                onPressed: () => context.go('/login'),
                child: const Text('Sudah punya akun? Masuk'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
