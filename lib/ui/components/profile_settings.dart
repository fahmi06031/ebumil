import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/design_system/app_colors.dart';
import '../../app/design_system/app_typography.dart';
import '../../state/app_state.dart';
import 'app_components.dart';

class ProfileSettingsBody extends StatefulWidget {
  const ProfileSettingsBody({
    super.key,
    required this.title,
    required this.roleLabel,
    required this.onLogout,
  });

  final String title;
  final String roleLabel;
  final Future<void> Function() onLogout;

  @override
  State<ProfileSettingsBody> createState() => _ProfileSettingsBodyState();
}

class _ProfileSettingsBodyState extends State<ProfileSettingsBody> {
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<AppState>().loadProfilePhoto();
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final user = app.currentUser!;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
      children: [
        Text(widget.title, style: AppTypography.pageTitle),
        const SizedBox(height: 28),
        Center(
          child: Semantics(
            button: true,
            label: 'Ubah foto profil',
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: _saving ? null : _pickPhoto,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  AppInitialAvatar(
                    name: user.name,
                    size: 104,
                    large: true,
                    imageBytes: app.profilePhotoBytes,
                  ),
                  Positioned(
                    right: -2,
                    bottom: -2,
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.border),
                      ),
                      alignment: Alignment.center,
                      child: const AppSvgIcon(
                        'edit_outlined',
                        width: 19,
                        height: 19,
                        semanticLabel: 'Ubah foto',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        TextButton(
          onPressed: _saving ? null : _pickPhoto,
          child: const Text('Ubah foto profil'),
        ),
        const SizedBox(height: 22),
        DecoratedBox(
          decoration: BoxDecoration(
            color: AppColors.surface,
            border: Border.all(color: AppColors.border),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              _ProfileInfoRow(
                icon: 'person_outline_rounded',
                label: 'Nama',
                value: user.name,
              ),
              const Divider(height: 1, indent: 56),
              _ProfileInfoRow(
                icon: 'mail_outline_rounded',
                label: 'Email',
                value: user.email,
              ),
              const Divider(height: 1, indent: 56),
              _ProfileInfoRow(
                icon: 'badge_outlined',
                label: 'Peran',
                value: widget.roleLabel,
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        const Text('Pengaturan akun', style: AppTypography.cardTitle),
        const SizedBox(height: 8),
        DecoratedBox(
          decoration: BoxDecoration(
            color: AppColors.surface,
            border: Border.all(color: AppColors.border),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              _ProfileActionRow(
                icon: 'edit_outlined',
                title: 'Ubah nama',
                onTap: _saving ? null : _changeName,
              ),
              const Divider(height: 1, indent: 56),
              _ProfileActionRow(
                icon: 'lock_outline_rounded',
                title: 'Ubah kata sandi',
                onTap: _saving ? null : _changePassword,
              ),
            ],
          ),
        ),
        if (_saving) ...[
          const SizedBox(height: 18),
          const LinearProgressIndicator(minHeight: 2),
        ],
        const SizedBox(height: 30),
        OutlinedButton.icon(
          onPressed: _saving ? null : widget.onLogout,
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.error,
            side: const BorderSide(color: AppColors.error),
            minimumSize: const Size.fromHeight(50),
          ),
          icon: const AppSvgIcon(
            'logout_rounded',
            width: 20,
            height: 20,
            colorFilter: ColorFilter.mode(AppColors.error, BlendMode.srcIn),
          ),
          label: const Text('Keluar'),
        ),
      ],
    );
  }

  Future<void> _pickPhoto() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp'],
      withData: true,
      allowMultiple: false,
    );
    if (!mounted || result == null || result.files.isEmpty) return;
    final file = result.files.single;
    final bytes = file.bytes;
    if (bytes == null) {
      _showMessage('Foto tidak dapat dibaca. Pilih file lain.', error: true);
      return;
    }
    final extension = (file.extension ?? '').toLowerCase();
    final mimeType = switch (extension) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => '',
    };
    await _run(
      () => context.read<AppState>().updateOwnProfilePhoto(
        bytes: Uint8List.fromList(bytes),
        mimeType: mimeType,
      ),
      success: 'Foto profil berhasil diperbarui.',
    );
  }

  Future<void> _changeName() async {
    final app = context.read<AppState>();
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _NameDialog(initialName: app.currentUser!.name),
    );
    if (!mounted || name == null) return;
    await _run(
      () => context.read<AppState>().updateOwnProfileName(name),
      success: 'Nama berhasil diperbarui.',
    );
  }

  Future<void> _changePassword() async {
    final values = await showDialog<({String current, String next})>(
      context: context,
      builder: (_) => const _PasswordDialog(),
    );
    if (!mounted || values == null) return;
    await _run(
      () => context.read<AppState>().changeOwnPassword(
        currentPassword: values.current,
        newPassword: values.next,
      ),
      success: 'Kata sandi berhasil diperbarui.',
    );
  }

  Future<void> _run(
    Future<void> Function() action, {
    required String success,
  }) async {
    setState(() => _saving = true);
    try {
      await action();
      if (mounted) _showMessage(success);
    } catch (exception) {
      if (mounted) _showMessage(_errorMessage(exception), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _showMessage(String message, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: error ? AppColors.error : AppColors.success,
      ),
    );
  }
}

class _ProfileInfoRow extends StatelessWidget {
  const _ProfileInfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final String icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
    child: Row(
      children: [
        AppSvgIcon(icon, width: 22, height: 22, semanticLabel: label),
        const SizedBox(width: 18),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: AppTypography.caption),
              const SizedBox(height: 2),
              Text(value, style: AppTypography.body),
            ],
          ),
        ),
      ],
    ),
  );
}

class _ProfileActionRow extends StatelessWidget {
  const _ProfileActionRow({
    required this.icon,
    required this.title,
    required this.onTap,
  });

  final String icon;
  final String title;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 58),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            AppSvgIcon(icon, width: 22, height: 22, semanticLabel: title),
            const SizedBox(width: 18),
            Expanded(child: Text(title, style: AppTypography.body)),
            const AppSvgIcon(
              'chevron_right_rounded',
              width: 20,
              height: 20,
              opacity: .55,
            ),
          ],
        ),
      ),
    ),
  );
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.initialName});
  final String initialName;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Ubah Nama'),
    content: Form(
      key: _formKey,
      child: TextFormField(
        controller: _controller,
        autofocus: true,
        textCapitalization: TextCapitalization.words,
        maxLength: 120,
        decoration: const InputDecoration(
          labelText: 'Nama lengkap',
          prefixIcon: Padding(
            padding: EdgeInsets.all(13),
            child: AppSvgIcon('person_outline_rounded', width: 20, height: 20),
          ),
        ),
        validator: (value) {
          final length = value?.trim().length ?? 0;
          return length < 2 ? 'Masukkan minimal 2 karakter.' : null;
        },
        onFieldSubmitted: (_) => _submit(),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Batal'),
      ),
      FilledButton(onPressed: _submit, child: const Text('Simpan')),
    ],
  );

  void _submit() {
    if (_formKey.currentState?.validate() != true) return;
    Navigator.pop(context, _controller.text.trim());
  }
}

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog();

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _formKey = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirmation = TextEditingController();
  bool _obscure = true;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Ubah Kata Sandi'),
    content: Form(
      key: _formKey,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _passwordField(_current, 'Kata sandi saat ini'),
            const SizedBox(height: 12),
            _passwordField(
              _next,
              'Kata sandi baru',
              validator: (value) => (value?.length ?? 0) < 8
                  ? 'Gunakan minimal 8 karakter.'
                  : value == _current.text
                  ? 'Harus berbeda dari kata sandi lama.'
                  : null,
            ),
            const SizedBox(height: 12),
            _passwordField(
              _confirmation,
              'Ulangi kata sandi baru',
              validator: (value) => value != _next.text
                  ? 'Konfirmasi kata sandi tidak sama.'
                  : null,
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Batal'),
      ),
      FilledButton(onPressed: _submit, child: const Text('Simpan')),
    ],
  );

  Widget _passwordField(
    TextEditingController controller,
    String label, {
    String? Function(String?)? validator,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: AppTypography.caption),
      const SizedBox(height: 6),
      Semantics(
        label: label,
        textField: true,
        child: TextFormField(
          controller: controller,
          obscureText: _obscure,
          enableSuggestions: false,
          autocorrect: false,
          decoration: InputDecoration(
            hintText: 'Masukkan kata sandi',
            suffixIcon: IconButton(
              tooltip: _obscure
                  ? 'Tampilkan kata sandi'
                  : 'Sembunyikan kata sandi',
              onPressed: () => setState(() => _obscure = !_obscure),
              icon: AppSvgIcon(
                _obscure ? 'visibility_outlined' : 'visibility_off_outlined',
                width: 21,
                height: 21,
              ),
            ),
          ),
          validator:
              validator ??
              (value) =>
                  (value?.isEmpty ?? true) ? 'Kolom ini wajib diisi.' : null,
        ),
      ),
    ],
  );

  void _submit() {
    if (_formKey.currentState?.validate() != true) return;
    Navigator.pop(context, (current: _current.text, next: _next.text));
  }
}

String _errorMessage(Object error) {
  if (error is StateError) return error.message;
  if (error is ArgumentError && error.message != null) {
    return error.message.toString();
  }
  final message = error.toString();
  return message.isEmpty ? 'Perubahan belum dapat disimpan.' : message;
}
