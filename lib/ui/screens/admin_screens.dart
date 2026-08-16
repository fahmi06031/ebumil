import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../app/design_system/app_colors.dart';
import '../../app/design_system/app_radius.dart';
import '../../app/design_system/app_typography.dart';
import '../../data/app_database.dart';
import '../../state/app_state.dart';
import '../components/app_components.dart';
import 'advanced_screens.dart';

class AdminShell extends StatelessWidget {
  const AdminShell({super.key});
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final pages = [
      const AdminDashboard(),
      const AdminUsers(),
      const AdminArticles(),
      const AdminMasterData(),
      const AdminActivity(),
      const AdminProfile(),
    ];
    return Scaffold(
      backgroundColor: AppColors.softBlue,
      drawer: MediaQuery.sizeOf(context).width < 800
          ? Drawer(
              child: _AdminNav(
                selected: app.selectedTab,
                onSelect: (i) {
                  app.selectTab(i);
                  Navigator.pop(context);
                },
              ),
            )
          : null,
      body: SafeArea(
        child: Row(
          children: [
            if (MediaQuery.sizeOf(context).width >= 800)
              SizedBox(
                width: 254,
                child: _AdminNav(
                  selected: app.selectedTab,
                  onSelect: app.selectTab,
                ),
              ),
            Expanded(
              child: Container(
                margin: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(AppRadius.extraLarge),
                ),
                child: IndexedStack(
                  index: app.selectedTab.clamp(0, 5),
                  children: pages,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AdminNav extends StatelessWidget {
  const _AdminNav({required this.selected, required this.onSelect});
  final int selected;
  final ValueChanged<int> onSelect;
  @override
  Widget build(BuildContext context) {
    const items = [
      ('dashboard_rounded', 'Dashboard'),
      ('manage_accounts_rounded', 'Pengguna'),
      ('article_rounded', 'Artikel'),
      ('hub_rounded', 'Master & Assignment'),
      ('history_rounded', 'Aktivitas'),
      ('person_rounded', 'Profil'),
    ];
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 10),
          const CircleAvatar(
            radius: 27,
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            child: AppSvgIcon('pregnant_woman_rounded', size: 30),
          ),
          const SizedBox(height: 14),
          const Text('SIP BUMIL', style: AppTypography.sectionTitle),
          const Text('Admin Desa Wabula', style: AppTypography.caption),
          const SizedBox(height: 36),
          for (var i = 0; i < items.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Material(
                color: Colors.transparent,
                shape: const StadiumBorder(),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  minTileHeight: 52,
                  selected: selected == i,
                  selectedTileColor: AppColors.lavenderSurface,
                  shape: const StadiumBorder(),
                  leading: AppSvgIcon(
                    items[i].$1,
                    semanticLabel: items[i].$2,
                    opacity: selected == i ? 1 : .56,
                  ),
                  title: Text(items[i].$2),
                  onTap: () => onSelect(i),
                ),
              ),
            ),
          const Spacer(),
          const AppSurfaceCard(
            color: AppColors.lavenderSurface,
            child: Row(
              children: [
                AppSvgIcon('verified_user_outlined', size: 18),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Akses administrator',
                    style: AppTypography.caption,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AdminHeader extends StatelessWidget {
  const _AdminHeader({
    required this.title,
    required this.subtitle,
    this.action,
  });
  final String title, subtitle;
  final Widget? action;
  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 520;
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: AppTypography.pageTitle),
        const SizedBox(height: 4),
        Text(subtitle, style: AppTypography.caption),
      ],
    );
    final menu = Builder(
      builder: (ctx) => AppRoundedIconButton(
        icon: 'menu_rounded',
        tooltip: 'Buka menu',
        onPressed: () => Scaffold.of(ctx).openDrawer(),
      ),
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(
        compact ? 18 : 28,
        compact ? 20 : 26,
        compact ? 18 : 28,
        compact ? 16 : 22,
      ),
      child: compact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    menu,
                    const SizedBox(width: 14),
                    Expanded(child: heading),
                  ],
                ),
                if (action != null) ...[
                  const SizedBox(height: 12),
                  Align(alignment: Alignment.centerRight, child: action!),
                ],
              ],
            )
          : Row(
              children: [
                if (width < 800) ...[menu, const SizedBox(width: 14)],
                Expanded(child: heading),
                if (action != null) action!,
              ],
            ),
    );
  }
}

class AdminDashboard extends StatelessWidget {
  const AdminDashboard({super.key});
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final repo = app.repository;
    return Column(
      children: [
        _AdminHeader(
          title: 'Dashboard Admin',
          subtitle: 'Ringkasan layanan hari ini',
          action: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppRoundedIconButton(
                icon: 'grid_view_rounded',
                tooltip: 'Pusat layanan',
                onPressed: () {
                  app.trackPage('Pusat Layanan');
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const AdvancedServicesScreen(),
                    ),
                  );
                },
              ),
              const SizedBox(width: 10),
              AppRoundedIconButton(
                icon: 'refresh_rounded',
                tooltip: 'Muat ulang',
                onPressed: context.read<AppState>().refresh,
              ),
            ],
          ),
        ),
        Expanded(
          child: FutureBuilder<List<Object>>(
            future: Future.wait([
              repo.allUsers(),
              repo.appointmentsFor(context.read<AppState>().currentUser!),
              repo.articlesAll(),
              repo.activityLogs(limit: 10),
            ]),
            builder: (_, snap) {
              if (!snap.hasData) return const AppLoadingState();
              final users = snap.data![0] as List<User>;
              final appts = snap.data![1] as List<Appointment>;
              final articles = snap.data![2] as List<Article>;
              final activities = snap.data![3] as List<ActivityLog>;
              return LayoutBuilder(
                builder: (_, c) => ListView(
                  padding: const EdgeInsets.fromLTRB(28, 0, 28, 28),
                  children: [
                    const AppSurfaceCard(
                      color: AppColors.lavenderSurface,
                      child: Row(
                        children: [
                          AppSvgIcon('health_and_safety_outlined'),
                          SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Data klinis bersifat read-only untuk Admin. Perubahan hasil medis hanya dilakukan Bidan berwenang sesuai assignment.',
                              style: AppTypography.body,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 14,
                      runSpacing: 14,
                      children: [
                        SizedBox(
                          width: c.maxWidth > 900 ? (c.maxWidth - 42) / 4 : 220,
                          child: AppStatCard(
                            label: 'Total pengguna',
                            value: '${users.length}',
                            icon: 'people_rounded',
                            color: AppColors.primary,
                          ),
                        ),
                        SizedBox(
                          width: c.maxWidth > 900 ? (c.maxWidth - 42) / 4 : 220,
                          child: AppStatCard(
                            label: 'Ibu hamil',
                            value:
                                '${users.where((u) => u.role == 'IBU_HAMIL').length}',
                            icon: 'pregnant_woman_rounded',
                            color: AppColors.success,
                          ),
                        ),
                        SizedBox(
                          width: c.maxWidth > 900 ? (c.maxWidth - 42) / 4 : 220,
                          child: AppStatCard(
                            label: 'Janji menunggu',
                            value:
                                '${appts.where((a) => a.status == 'PENDING').length}',
                            icon: 'hourglass_top_rounded',
                            color: AppColors.warning,
                          ),
                        ),
                        SizedBox(
                          width: c.maxWidth > 900 ? (c.maxWidth - 42) / 4 : 220,
                          child: AppStatCard(
                            label: 'Artikel aktif',
                            value: '${articles.length}',
                            icon: 'article_rounded',
                            color: AppColors.info,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 26),
                    const AppSectionHeader(title: 'Aktivitas layanan'),
                    const SizedBox(height: 12),
                    AppSurfaceCard(
                      child: Column(
                        children: [
                          if (activities.isEmpty)
                            const Padding(
                              padding: EdgeInsets.all(18),
                              child: Text('Belum ada aktivitas yang tercatat.'),
                            ),
                          for (final activity in activities.take(8))
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    backgroundColor: AppColors.lavenderSurface,
                                    foregroundColor: AppColors.primary,
                                    child: AppSvgIcon(
                                      _activityIcon(activity.category),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${activity.actorName} • ${activity.action}',
                                          style: AppTypography.cardTitle,
                                        ),
                                        Text(
                                          activity.description,
                                          style: AppTypography.caption,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Text(
                                    DateFormat(
                                      'dd/MM HH:mm',
                                    ).format(activity.occurredAt),
                                    style: AppTypography.caption,
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class AdminUsers extends StatefulWidget {
  const AdminUsers({super.key});
  @override
  State<AdminUsers> createState() => _AdminUsersState();
}

class _AdminUsersState extends State<AdminUsers> {
  String query = '';
  String role = 'Semua';
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final repo = app.repository;
    return Column(
      children: [
        _AdminHeader(
          title: 'Kelola Pengguna',
          subtitle: 'Tambah, lihat, ubah, dan hapus akun berdasarkan peran.',
          action: AppPillButton(
            label: 'Pengguna Baru',
            icon: 'person_add_alt_1_rounded',
            expand: false,
            onPressed: () => _createUser(app),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 0, 28, 18),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  onChanged: (v) => setState(() => query = v.toLowerCase()),
                  decoration: const InputDecoration(
                    hintText: 'Cari nama atau email',
                    prefixIcon: AppSvgIcon('search_rounded'),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              DropdownButton<String>(
                value: role,
                borderRadius: BorderRadius.circular(16),
                items: ['Semua', 'IBU_HAMIL', 'BIDAN', 'ADMIN']
                    .map(
                      (e) => DropdownMenuItem(
                        value: e,
                        child: Text(e.replaceAll('_', ' ')),
                      ),
                    )
                    .toList(),
                onChanged: (v) => setState(() => role = v!),
              ),
            ],
          ),
        ),
        Expanded(
          child: FutureBuilder<List<User>>(
            future: repo.allUsers(),
            builder: (_, snap) {
              if (!snap.hasData) return const AppLoadingState();
              final items = snap.data!
                  .where(
                    (u) =>
                        (role == 'Semua' || u.role == role) &&
                        ('${u.name} ${u.email}'.toLowerCase().contains(query)),
                  )
                  .toList();
              return LayoutBuilder(
                builder: (_, c) => c.maxWidth > 720
                    ? _UsersTable(
                        items: items,
                        currentUserId: app.currentUser!.id,
                        onActivate: (user) => _activateLocalUser(app, user),
                        onEdit: (user) => _editUser(app, user),
                        onDelete: (user) => _deleteUser(app, user),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(28, 0, 28, 28),
                        itemCount: items.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (_, i) {
                          final user = items[i];
                          return AppSurfaceCard(
                            child: Row(
                              children: [
                                AppInitialAvatar(name: user.name),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        user.name,
                                        style: AppTypography.cardTitle,
                                      ),
                                      Text(
                                        '${user.email} • ${_roleLabel(user.role)}',
                                        style: AppTypography.caption,
                                      ),
                                    ],
                                  ),
                                ),
                                PopupMenuButton<String>(
                                  tooltip: 'Aksi pengguna',
                                  onSelected: (value) {
                                    if (value == 'activate') {
                                      _activateLocalUser(app, user);
                                    } else if (value == 'edit') {
                                      _editUser(app, user);
                                    } else {
                                      _deleteUser(app, user);
                                    }
                                  },
                                  itemBuilder: (_) => [
                                    const PopupMenuItem(
                                      value: 'activate',
                                      child: ListTile(
                                        leading: AppSvgIcon(
                                          'mark_email_read_outlined',
                                        ),
                                        title: Text('Aktivasi online'),
                                      ),
                                    ),
                                    const PopupMenuItem(
                                      value: 'edit',
                                      child: ListTile(
                                        leading: AppSvgIcon('edit_outlined'),
                                        title: Text('Ubah'),
                                      ),
                                    ),
                                    if (user.id != app.currentUser!.id)
                                      const PopupMenuItem(
                                        value: 'delete',
                                        child: ListTile(
                                          leading: AppSvgIcon(
                                            'delete_outline',
                                            colorFilter: ColorFilter.mode(
                                              AppColors.error,
                                              BlendMode.srcIn,
                                            ),
                                          ),
                                          title: Text('Hapus'),
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _createUser(AppState app) async {
    final data = await _showUserDialog(context, title: 'Tambah Pengguna');
    if (data == null || !mounted) return;
    try {
      await app.adminCreateUser(
        name: data.name,
        email: data.email,
        password: data.password,
        role: data.role,
      );
      if (!mounted) return;
      setState(() {});
      _message('Pengguna berhasil ditambahkan.');
    } catch (_) {
      _message(
        'Pengguna gagal ditambahkan. Pastikan email belum digunakan.',
        error: true,
      );
    }
  }

  Future<void> _editUser(AppState app, User user) async {
    final data = await _showUserDialog(
      context,
      title: 'Ubah Pengguna',
      user: user,
    );
    if (data == null || !mounted) return;
    try {
      final updated = await app.adminUpdateUser(
        target: user,
        name: data.name,
        email: data.email,
        role: data.role,
        newPassword: data.password.isEmpty ? null : data.password,
      );
      if (user.id == app.currentUser!.id) app.currentUser = updated;
      if (!mounted) return;
      setState(() {});
      _message('Pengguna berhasil diperbarui.');
    } catch (error) {
      _message(
        error is StateError
            ? error.message
            : 'Perubahan gagal disimpan. Pastikan email belum digunakan.',
        error: true,
      );
    }
  }

  Future<void> _activateLocalUser(AppState app, User user) async {
    try {
      await app.adminActivateLocalUser(user);
      if (!mounted) return;
      _message('Undangan aktivasi online telah dikirim.');
    } catch (error) {
      _message(
        error is StateError
            ? error.message
            : 'Undangan aktivasi online gagal dikirim.',
        error: true,
      );
    }
  }

  Future<void> _deleteUser(AppState app, User user) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Pengguna?'),
        content: Text('Akun ${user.name} akan dinonaktifkan dan diarsipkan.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await app.adminDeleteUser(user);
      if (!mounted) return;
      setState(() {});
      _message('Pengguna berhasil dihapus.');
    } catch (error) {
      _message(
        error is StateError ? error.message : 'Pengguna gagal dihapus.',
        error: true,
      );
    }
  }

  void _message(String message, {bool error = false}) =>
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: error ? AppColors.error : AppColors.success,
        ),
      );
}

class _UsersTable extends StatelessWidget {
  const _UsersTable({
    required this.items,
    required this.currentUserId,
    required this.onActivate,
    required this.onEdit,
    required this.onDelete,
  });
  final List<User> items;
  final int currentUserId;
  final ValueChanged<User> onActivate;
  final ValueChanged<User> onEdit;
  final ValueChanged<User> onDelete;
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(28, 0, 28, 28),
    child: AppSurfaceCard(
      child: SizedBox(
        width: double.infinity,
        child: DataTable(
          columns: const [
            DataColumn(label: Text('Nama')),
            DataColumn(label: Text('Email')),
            DataColumn(label: Text('Peran')),
            DataColumn(label: Text('Status')),
            DataColumn(label: Text('Aksi')),
          ],
          rows: items
              .map(
                (u) => DataRow(
                  cells: [
                    DataCell(Text(u.name)),
                    DataCell(Text(u.email)),
                    DataCell(Text(u.role.replaceAll('_', ' '))),
                    const DataCell(AppStatusBadge(label: 'Aktif')),
                    DataCell(
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Kirim aktivasi online',
                            onPressed: () => onActivate(u),
                            icon: const AppSvgIcon('mark_email_read_outlined'),
                          ),
                          IconButton(
                            tooltip: 'Ubah pengguna',
                            onPressed: () => onEdit(u),
                            icon: const AppSvgIcon('edit_outlined'),
                          ),
                          IconButton(
                            tooltip: u.id == currentUserId
                                ? 'Akun aktif tidak dapat dihapus'
                                : 'Hapus pengguna',
                            onPressed: u.id == currentUserId
                                ? null
                                : () => onDelete(u),
                            icon: const AppSvgIcon(
                              'delete_outline',
                              colorFilter: ColorFilter.mode(
                                AppColors.error,
                                BlendMode.srcIn,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              )
              .toList(),
        ),
      ),
    ),
  );
}

class _UserFormData {
  const _UserFormData(this.name, this.email, this.password, this.role);
  final String name, email, password, role;
}

Future<_UserFormData?> _showUserDialog(
  BuildContext context, {
  required String title,
  User? user,
}) {
  final name = TextEditingController(text: user?.name ?? '');
  final email = TextEditingController(text: user?.email ?? '');
  final password = TextEditingController();
  var selectedRole = user?.role ?? 'IBU_HAMIL';
  final formKey = GlobalKey<FormState>();
  return showDialog<_UserFormData>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (_, setDialog) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 520,
          child: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: name,
                    textCapitalization: TextCapitalization.words,
                    validator: (v) => (v?.trim().length ?? 0) < 3
                        ? 'Masukkan nama lengkap.'
                        : null,
                    decoration: const InputDecoration(
                      labelText: 'Nama lengkap',
                      prefixIcon: AppSvgIcon('person_outline'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: email,
                    keyboardType: TextInputType.emailAddress,
                    validator: (v) => !(v?.contains('@') ?? false)
                        ? 'Masukkan email valid.'
                        : null,
                    decoration: const InputDecoration(
                      labelText: 'Email',
                      prefixIcon: AppSvgIcon('mail_outline'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: password,
                    obscureText: true,
                    validator: (v) {
                      if (user == null && (v?.length ?? 0) < 6)
                        return 'Minimal 6 karakter.';
                      if ((v?.isNotEmpty ?? false) && (v?.length ?? 0) < 6)
                        return 'Minimal 6 karakter.';
                      return null;
                    },
                    decoration: InputDecoration(
                      labelText: user == null
                          ? 'Kata sandi'
                          : 'Kata sandi baru (opsional)',
                      prefixIcon: const AppSvgIcon('lock_outline'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: selectedRole,
                    decoration: const InputDecoration(
                      labelText: 'Peran',
                      prefixIcon: AppSvgIcon('badge_outlined'),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'IBU_HAMIL',
                        child: Text('Ibu Hamil'),
                      ),
                      DropdownMenuItem(value: 'BIDAN', child: Text('Bidan')),
                      DropdownMenuItem(
                        value: 'ADMIN',
                        child: Text('Administrator'),
                      ),
                    ],
                    onChanged: (value) =>
                        setDialog(() => selectedRole = value!),
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () {
              if (!formKey.currentState!.validate()) return;
              Navigator.pop(
                ctx,
                _UserFormData(
                  name.text.trim(),
                  email.text.trim(),
                  password.text,
                  selectedRole,
                ),
              );
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    ),
  ).whenComplete(() {
    name.dispose();
    email.dispose();
    password.dispose();
  });
}

class AdminArticles extends StatefulWidget {
  const AdminArticles({super.key});
  @override
  State<AdminArticles> createState() => _AdminArticlesState();
}

class _AdminArticlesState extends State<AdminArticles> {
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final repo = app.repository;
    return Column(
      children: [
        _AdminHeader(
          title: 'Kelola Artikel',
          subtitle: 'Konten edukasi yang tersedia di aplikasi ibu.',
          action: AppPillButton(
            label: 'Artikel Baru',
            icon: 'add_rounded',
            expand: false,
            onPressed: () => _add(app),
          ),
        ),
        Expanded(
          child: FutureBuilder<List<Article>>(
            future: repo.articlesAll(),
            builder: (_, snap) {
              if (!snap.hasData) return const AppLoadingState();
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(28, 0, 28, 28),
                itemCount: snap.data!.length,
                separatorBuilder: (_, __) => const SizedBox(height: 12),
                itemBuilder: (_, i) {
                  final a = snap.data![i];
                  return AppSurfaceCard(
                    child: Row(
                      children: [
                        const CircleAvatar(
                          backgroundColor: AppColors.lavenderSurface,
                          foregroundColor: AppColors.primary,
                          child: AppSvgIcon('article_outlined'),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(a.title, style: AppTypography.cardTitle),
                              const SizedBox(height: 4),
                              Text(
                                a.summary,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.caption,
                              ),
                            ],
                          ),
                        ),
                        AppStatusBadge(label: a.trimester),
                        const SizedBox(width: 8),
                        PopupMenuButton<String>(
                          tooltip: 'Aksi artikel',
                          onSelected: (value) =>
                              value == 'edit' ? _edit(app, a) : _delete(app, a),
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: 'edit',
                              child: ListTile(
                                leading: AppSvgIcon('edit_outlined'),
                                title: Text('Ubah'),
                              ),
                            ),
                            PopupMenuItem(
                              value: 'delete',
                              child: ListTile(
                                leading: AppSvgIcon(
                                  'delete_outline',
                                  colorFilter: ColorFilter.mode(
                                    AppColors.error,
                                    BlendMode.srcIn,
                                  ),
                                ),
                                title: Text('Hapus'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _add(AppState app) async {
    final repository = app.repository;
    final title = TextEditingController();
    final summary = TextEditingController();
    final content = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Artikel Baru'),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: title,
                  decoration: const InputDecoration(labelText: 'Judul'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: summary,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Ringkasan'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: content,
                  maxLines: 5,
                  decoration: const InputDecoration(labelText: 'Isi artikel'),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(
              ctx,
              title.text.trim().isNotEmpty && content.text.trim().isNotEmpty,
            ),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await repository.addArticle(
        actor: app.currentUser!,
        title: title.text.trim(),
        summary: summary.text.trim(),
        content: content.text.trim(),
        trimester: 'Semua',
      );
      if (!mounted) return;
      setState(() {});
    }
    title.dispose();
    summary.dispose();
    content.dispose();
  }

  Future<void> _edit(AppState app, Article article) async {
    final data = await _showArticleDialog(
      context,
      title: 'Ubah Artikel',
      article: article,
    );
    if (data == null || !mounted) return;
    await app.repository.updateArticle(
      actor: app.currentUser!,
      article: article,
      title: data.title,
      summary: data.summary,
      content: data.content,
      trimester: data.trimester,
    );
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Artikel berhasil diperbarui.')),
    );
  }

  Future<void> _delete(AppState app, Article article) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Artikel?'),
        content: Text('Artikel “${article.title}” akan diarsipkan.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await app.repository.deleteArticle(
      actor: app.currentUser!,
      article: article,
    );
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Artikel berhasil dihapus.')));
  }
}

class _ArticleFormData {
  const _ArticleFormData(
    this.title,
    this.summary,
    this.content,
    this.trimester,
  );
  final String title, summary, content, trimester;
}

Future<_ArticleFormData?> _showArticleDialog(
  BuildContext context, {
  required String title,
  Article? article,
}) {
  final titleController = TextEditingController(text: article?.title ?? '');
  final summary = TextEditingController(text: article?.summary ?? '');
  final content = TextEditingController(text: article?.content ?? '');
  var trimester = article?.trimester ?? 'Semua';
  final formKey = GlobalKey<FormState>();
  return showDialog<_ArticleFormData>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (_, setDialog) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 560,
          child: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: titleController,
                    validator: (v) => (v?.trim().length ?? 0) < 5
                        ? 'Judul minimal 5 karakter.'
                        : null,
                    decoration: const InputDecoration(labelText: 'Judul'),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: summary,
                    maxLines: 2,
                    validator: (v) => (v?.trim().length ?? 0) < 10
                        ? 'Ringkasan minimal 10 karakter.'
                        : null,
                    decoration: const InputDecoration(labelText: 'Ringkasan'),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: content,
                    maxLines: 6,
                    validator: (v) => (v?.trim().length ?? 0) < 20
                        ? 'Isi artikel minimal 20 karakter.'
                        : null,
                    decoration: const InputDecoration(labelText: 'Isi artikel'),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: trimester,
                    decoration: const InputDecoration(labelText: 'Kategori'),
                    items:
                        const [
                              'Semua',
                              'Trimester 1',
                              'Trimester 2',
                              'Trimester 3',
                            ]
                            .map(
                              (value) => DropdownMenuItem(
                                value: value,
                                child: Text(value),
                              ),
                            )
                            .toList(),
                    onChanged: (value) => setDialog(() => trimester = value!),
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () {
              if (!formKey.currentState!.validate()) return;
              Navigator.pop(
                ctx,
                _ArticleFormData(
                  titleController.text.trim(),
                  summary.text.trim(),
                  content.text.trim(),
                  trimester,
                ),
              );
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    ),
  ).whenComplete(() {
    titleController.dispose();
    summary.dispose();
    content.dispose();
  });
}

class AdminMasterData extends StatefulWidget {
  const AdminMasterData({super.key});

  @override
  State<AdminMasterData> createState() => _AdminMasterDataState();
}

class _AdminMasterDataState extends State<AdminMasterData> {
  bool showAssignments = true;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return Column(
      children: [
        _AdminHeader(
          title: 'Master & Assignment',
          subtitle: showAssignments
              ? 'Kelola hubungan ibu hamil dan Bidan pendamping.'
              : 'Kelola konfigurasi operasional aplikasi yang tervalidasi.',
          action: AppPillButton(
            label: showAssignments ? 'Assignment Baru' : 'Data Master Baru',
            icon: 'add_rounded',
            expand: false,
            onPressed: () => showAssignments
                ? _createAssignment(app)
                : _createMasterSetting(app),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 0, 28, 18),
          child: SegmentedButton<bool>(
            segments: const [
              ButtonSegment(
                value: true,
                icon: AppSvgIcon('assignment_ind_outlined'),
                label: Text('Assignment'),
              ),
              ButtonSegment(
                value: false,
                icon: AppSvgIcon('tune_rounded'),
                label: Text('Data Master'),
              ),
            ],
            selected: {showAssignments},
            onSelectionChanged: (value) =>
                setState(() => showAssignments = value.single),
          ),
        ),
        Expanded(
          child: showAssignments
              ? _assignmentList(app)
              : _masterSettingList(app),
        ),
      ],
    );
  }

  Widget _assignmentList(AppState app) => FutureBuilder<List<Object>>(
    future: Future.wait<Object>([
      app.repository.assignmentsForAdmin(app.currentUser!),
      app.repository.allUsers(),
      app.repository.db.select(app.repository.db.pregnancies).get(),
    ]),
    builder: (_, snapshot) {
      if (!snapshot.hasData) return const AppLoadingState();
      final assignments = snapshot.data![0] as List<PregnancyAssignment>;
      final users = snapshot.data![1] as List<User>;
      final pregnancies = snapshot.data![2] as List<Pregnancy>;
      final userById = {for (final user in users) user.id: user};
      final pregnancyById = {
        for (final pregnancy in pregnancies) pregnancy.id: pregnancy,
      };
      if (assignments.isEmpty) {
        return const AppEmptyState(
          icon: 'assignment_ind_outlined',
          message:
              'Belum ada assignment. Tambahkan Bidan pendamping untuk ibu dengan kehamilan aktif.',
        );
      }
      return ListView.separated(
        padding: const EdgeInsets.fromLTRB(28, 0, 28, 28),
        itemCount: assignments.length,
        separatorBuilder: (_, __) => const SizedBox.shrink(),
        itemBuilder: (_, index) {
          final assignment = assignments[index];
          final pregnancy = pregnancyById[assignment.pregnancyId];
          final mother = userById[pregnancy?.motherId];
          final midwife = userById[assignment.midwifeId];
          return AppSurfaceCard(
            child: Row(
              children: [
                AppInitialAvatar(name: mother?.name ?? 'Ibu'),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        mother?.name ?? 'Ibu tidak ditemukan',
                        style: AppTypography.cardTitle,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Bidan: ${midwife?.name ?? 'Tidak ditemukan'} • '
                        'Sejak ${DateFormat('dd MMM yyyy', 'id_ID').format(assignment.assignedAt)}',
                        style: AppTypography.caption,
                      ),
                    ],
                  ),
                ),
                AppStatusBadge(label: assignment.status),
                PopupMenuButton<String>(
                  tooltip: 'Aksi assignment',
                  onSelected: (value) => value == 'end'
                      ? _endAssignment(app, assignment)
                      : _deleteAssignment(app, assignment),
                  itemBuilder: (_) => [
                    if (assignment.status == 'AKTIF')
                      const PopupMenuItem(
                        value: 'end',
                        child: ListTile(
                          leading: AppSvgIcon('stop_circle_outlined'),
                          title: Text('Akhiri'),
                        ),
                      ),
                    const PopupMenuItem(
                      value: 'archive',
                      child: ListTile(
                        leading: AppSvgIcon('archive_outlined'),
                        title: Text('Arsipkan'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      );
    },
  );

  Widget _masterSettingList(AppState app) => FutureBuilder<List<AppSetting>>(
    future: app.repository.masterSettings(app.currentUser!),
    builder: (_, snapshot) {
      if (!snapshot.hasData) return const AppLoadingState();
      final settings = snapshot.data!;
      if (settings.isEmpty) {
        return const AppEmptyState(
          icon: 'tune_rounded',
          message:
              'Belum ada data master. Tambahkan konfigurasi operasional aplikasi.',
        );
      }
      return ListView.separated(
        padding: const EdgeInsets.fromLTRB(28, 0, 28, 28),
        itemCount: settings.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (_, index) {
          final setting = settings[index];
          return AppSurfaceCard(
            child: Row(
              children: [
                const CircleAvatar(
                  backgroundColor: AppColors.lavenderSurface,
                  foregroundColor: AppColors.primary,
                  child: AppSvgIcon('data_object_rounded'),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(setting.key, style: AppTypography.cardTitle),
                      const SizedBox(height: 4),
                      Text(
                        setting.value,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.caption,
                      ),
                    ],
                  ),
                ),
                AppStatusBadge(label: setting.valueType),
                PopupMenuButton<String>(
                  tooltip: 'Aksi data master',
                  onSelected: (value) => value == 'edit'
                      ? _editMasterSetting(app, setting)
                      : _deleteMasterSetting(app, setting),
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'edit',
                      child: ListTile(
                        leading: AppSvgIcon('edit_outlined'),
                        title: Text('Ubah'),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'archive',
                      child: ListTile(
                        leading: AppSvgIcon('archive_outlined'),
                        title: Text('Arsipkan'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      );
    },
  );

  Future<void> _createAssignment(AppState app) async {
    final users = await app.repository.allUsers();
    if (!mounted) return;
    final mothers = users
        .where((user) => user.role == 'IBU_HAMIL' && user.isActive)
        .toList();
    final midwives = users
        .where((user) => user.role == 'BIDAN' && user.isActive)
        .toList();
    if (mothers.isEmpty || midwives.isEmpty) {
      _message('Ibu dan Bidan aktif wajib tersedia.', error: true);
      return;
    }
    var motherId = mothers.first.id;
    var midwifeId = midwives.first.id;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (_, setDialogState) => AlertDialog(
          title: const Text('Assignment Baru'),
          content: SizedBox(
            width: 460,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int>(
                  initialValue: motherId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Ibu hamil'),
                  items: mothers
                      .map(
                        (user) => DropdownMenuItem(
                          value: user.id,
                          child: Text(user.name),
                        ),
                      )
                      .toList(),
                  onChanged: (value) => setDialogState(() => motherId = value!),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  initialValue: midwifeId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Bidan'),
                  items: midwives
                      .map(
                        (user) => DropdownMenuItem(
                          value: user.id,
                          child: Text(user.name),
                        ),
                      )
                      .toList(),
                  onChanged: (value) =>
                      setDialogState(() => midwifeId = value!),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await app.repository.createAssignment(
        actor: app.currentUser!,
        motherId: motherId,
        midwifeId: midwifeId,
      );
      if (!mounted) return;
      setState(() {});
      _message('Assignment berhasil ditambahkan.');
    } catch (error) {
      _message(_errorMessage(error), error: true);
    }
  }

  Future<void> _endAssignment(
    AppState app,
    PregnancyAssignment assignment,
  ) async {
    try {
      await app.repository.endAssignment(
        actor: app.currentUser!,
        assignment: assignment,
      );
      if (!mounted) return;
      setState(() {});
      _message('Assignment berhasil diakhiri.');
    } catch (error) {
      _message(_errorMessage(error), error: true);
    }
  }

  Future<void> _deleteAssignment(
    AppState app,
    PregnancyAssignment assignment,
  ) async {
    final confirmed = await _confirmArchive('assignment ini');
    if (!confirmed || !mounted) return;
    await app.repository.deleteAssignment(
      actor: app.currentUser!,
      assignment: assignment,
    );
    if (!mounted) return;
    setState(() {});
    _message('Assignment berhasil diarsipkan.');
  }

  Future<void> _createMasterSetting(AppState app) async {
    final data = await _showMasterSettingDialog(context);
    if (data == null || !mounted) return;
    try {
      await app.repository.createMasterSetting(
        actor: app.currentUser!,
        key: data.key,
        value: data.value,
        valueType: data.valueType,
      );
      if (!mounted) return;
      setState(() {});
      _message('Data master berhasil ditambahkan.');
    } catch (error) {
      _message(_errorMessage(error), error: true);
    }
  }

  Future<void> _editMasterSetting(AppState app, AppSetting setting) async {
    final data = await _showMasterSettingDialog(context, setting: setting);
    if (data == null || !mounted) return;
    try {
      await app.repository.updateMasterSetting(
        actor: app.currentUser!,
        setting: setting,
        value: data.value,
        valueType: data.valueType,
      );
      if (!mounted) return;
      setState(() {});
      _message('Data master berhasil diperbarui.');
    } catch (error) {
      _message(_errorMessage(error), error: true);
    }
  }

  Future<void> _deleteMasterSetting(AppState app, AppSetting setting) async {
    final confirmed = await _confirmArchive('data master ${setting.key}');
    if (!confirmed || !mounted) return;
    await app.repository.deleteMasterSetting(
      actor: app.currentUser!,
      setting: setting,
    );
    if (!mounted) return;
    setState(() {});
    _message('Data master berhasil diarsipkan.');
  }

  Future<bool> _confirmArchive(String label) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Arsipkan data?'),
          content: Text(
            'Anda akan mengarsipkan $label tanpa menghapus histori.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Arsipkan'),
            ),
          ],
        ),
      ) ??
      false;

  String _errorMessage(Object error) => error is StateError
      ? error.message
      : error is ArgumentError
      ? error.message.toString()
      : 'Operasi gagal disimpan.';

  void _message(String value, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(value),
        backgroundColor: error ? AppColors.error : null,
      ),
    );
  }
}

class _MasterSettingFormData {
  const _MasterSettingFormData(this.key, this.value, this.valueType);

  final String key;
  final String value;
  final String valueType;
}

Future<_MasterSettingFormData?> _showMasterSettingDialog(
  BuildContext context, {
  AppSetting? setting,
}) {
  final keyController = TextEditingController(text: setting?.key ?? '');
  final valueController = TextEditingController(text: setting?.value ?? '');
  var valueType = setting?.valueType ?? 'STRING';
  final formKey = GlobalKey<FormState>();
  return showDialog<_MasterSettingFormData>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (_, setDialogState) => AlertDialog(
        title: Text(setting == null ? 'Data Master Baru' : 'Ubah Data Master'),
        content: SizedBox(
          width: 500,
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: keyController,
                  enabled: setting == null,
                  decoration: const InputDecoration(
                    labelText: 'Key snake_case',
                    hintText: 'contoh: service_phone',
                  ),
                  validator: (value) =>
                      RegExp(
                        r'^[a-z][a-z0-9_]{1,99}$',
                      ).hasMatch(value?.trim().toLowerCase() ?? '')
                      ? null
                      : 'Gunakan snake_case minimal dua karakter.',
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: valueType,
                  decoration: const InputDecoration(labelText: 'Tipe nilai'),
                  items: const ['STRING', 'INTEGER', 'BOOLEAN', 'JSON']
                      .map(
                        (type) =>
                            DropdownMenuItem(value: type, child: Text(type)),
                      )
                      .toList(),
                  onChanged: (value) =>
                      setDialogState(() => valueType = value!),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: valueController,
                  maxLines: valueType == 'JSON' ? 4 : 1,
                  decoration: const InputDecoration(labelText: 'Nilai'),
                  validator: (value) => (value?.trim().isEmpty ?? true)
                      ? 'Nilai wajib diisi.'
                      : null,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () {
              if (!formKey.currentState!.validate()) return;
              Navigator.pop(
                ctx,
                _MasterSettingFormData(
                  keyController.text.trim().toLowerCase(),
                  valueController.text.trim(),
                  valueType,
                ),
              );
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    ),
  ).whenComplete(() {
    keyController.dispose();
    valueController.dispose();
  });
}

class AdminActivity extends StatefulWidget {
  const AdminActivity({super.key});
  @override
  State<AdminActivity> createState() => _AdminActivityState();
}

class _AdminActivityState extends State<AdminActivity> {
  String query = '';
  String category = 'Semua';

  @override
  Widget build(BuildContext context) {
    final repository = context.watch<AppState>().repository;
    return Column(
      children: [
        _AdminHeader(
          title: 'Aktivitas Sistem',
          subtitle: 'Jejak audit seluruh aksi pengguna dan perubahan data.',
          action: AppRoundedIconButton(
            icon: 'refresh_rounded',
            tooltip: 'Muat ulang aktivitas',
            onPressed: () => setState(() {}),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 0, 28, 18),
          child: LayoutBuilder(
            builder: (_, constraints) {
              final search = TextField(
                onChanged: (value) =>
                    setState(() => query = value.toLowerCase()),
                decoration: const InputDecoration(
                  hintText: 'Cari pelaku, aksi, atau deskripsi',
                  prefixIcon: AppSvgIcon('search_rounded'),
                ),
              );
              final filter = DropdownButtonFormField<String>(
                initialValue: category,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Kategori'),
                items:
                    const [
                          'Semua',
                          'Autentikasi',
                          'Pengguna',
                          'Janji Temu',
                          'Pemeriksaan',
                          'Konsultasi',
                          'Notifikasi',
                          'Artikel',
                          'Assignment',
                          'Data Master',
                          'Pengaturan',
                          'Data',
                          'Navigasi',
                          'Sistem',
                        ]
                        .map(
                          (value) => DropdownMenuItem(
                            value: value,
                            child: Text(value),
                          ),
                        )
                        .toList(),
                onChanged: (value) => setState(() => category = value!),
              );
              return constraints.maxWidth > 700
                  ? Row(
                      children: [
                        Expanded(child: search),
                        const SizedBox(width: 12),
                        SizedBox(width: 220, child: filter),
                      ],
                    )
                  : Column(
                      children: [search, const SizedBox(height: 12), filter],
                    );
            },
          ),
        ),
        Expanded(
          child: FutureBuilder<List<ActivityLog>>(
            future: repository.activityLogs(limit: 1000),
            builder: (_, snapshot) {
              if (!snapshot.hasData)
                return const AppLoadingState(message: 'Memuat aktivitas...');
              final items = snapshot.data!.where((activity) {
                final text =
                    '${activity.actorName} ${activity.actorRole} ${activity.action} ${activity.description}'
                        .toLowerCase();
                return (category == 'Semua' || activity.category == category) &&
                    text.contains(query);
              }).toList();
              if (items.isEmpty)
                return const Padding(
                  padding: EdgeInsets.all(28),
                  child: AppEmptyState(
                    icon: 'history_toggle_off_rounded',
                    message: 'Tidak ada aktivitas yang sesuai dengan filter.',
                  ),
                );
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(28, 0, 28, 28),
                itemCount: items.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (_, index) {
                  final activity = items[index];
                  return AppSurfaceCard(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CircleAvatar(
                          backgroundColor: AppColors.lavenderSurface,
                          foregroundColor: AppColors.primary,
                          child: AppSvgIcon(_activityIcon(activity.category)),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    activity.actorName,
                                    style: AppTypography.cardTitle,
                                  ),
                                  AppStatusBadge(
                                    label: _roleLabel(activity.actorRole),
                                  ),
                                  AppStatusBadge(label: activity.category),
                                ],
                              ),
                              const SizedBox(height: 7),
                              Text(
                                activity.action,
                                style: AppTypography.body.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                activity.description,
                                style: AppTypography.caption,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          DateFormat(
                            'dd MMM\nHH:mm',
                            'id_ID',
                          ).format(activity.occurredAt),
                          textAlign: TextAlign.right,
                          style: AppTypography.caption,
                        ),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

String _activityIcon(String category) => switch (category) {
  'Autentikasi' => 'login_rounded',
  'Pengguna' => 'manage_accounts_rounded',
  'Janji Temu' => 'calendar_month_rounded',
  'Pemeriksaan' => 'fact_check_rounded',
  'Konsultasi' => 'chat_bubble_outline_rounded',
  'Notifikasi' => 'notifications_active_outlined',
  'Artikel' => 'article_outlined',
  'Assignment' => 'assignment_ind_outlined',
  'Data Master' => 'data_object_rounded',
  'Pengaturan' => 'tune_rounded',
  'Data' => 'shield_outlined',
  'Navigasi' => 'touch_app_outlined',
  _ => 'settings_suggest_outlined',
};

String _roleLabel(String role) => switch (role) {
  'IBU_HAMIL' => 'Ibu Hamil',
  'BIDAN' => 'Bidan',
  'ADMIN' => 'Admin',
  'SISTEM' => 'Sistem',
  _ => role,
};

class AdminProfile extends StatelessWidget {
  const AdminProfile({super.key});
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final user = app.currentUser!;
    return Column(
      children: [
        const _AdminHeader(
          title: 'Profil Administrator',
          subtitle: 'Akun pengelola SIP BUMIL Wabula',
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(28),
            children: [
              AppSurfaceCard(
                child: Row(
                  children: [
                    AppInitialAvatar(name: user.name, size: 76, large: true),
                    const SizedBox(width: 18),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(user.name, style: AppTypography.sectionTitle),
                          Text(user.email, style: AppTypography.caption),
                          const SizedBox(height: 8),
                          const AppStatusBadge(label: 'Administrator Aktif'),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              AppPillButton(
                label: 'Keluar',
                icon: 'logout_rounded',
                expand: false,
                secondary: true,
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Keluar dari Akun?'),
                      content: const Text(
                        'Anda harus masuk kembali untuk menggunakan aplikasi.',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Batal'),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('Keluar'),
                        ),
                      ],
                    ),
                  );
                  if (ok == true && context.mounted) await app.logout();
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}
