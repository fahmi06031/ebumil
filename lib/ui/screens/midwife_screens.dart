import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../app/design_system/app_colors.dart';
import '../../app/design_system/app_typography.dart';
import '../../data/app_database.dart';
import '../../state/app_state.dart';
import '../components/app_components.dart';
import 'advanced_screens.dart';
import 'mother_screens.dart';
import 'role_shell.dart';

final _date = DateFormat('d MMMM yyyy', 'id_ID');
final _dateTime = DateFormat('d MMM yyyy, HH:mm', 'id_ID');

void _trackedPush(BuildContext context, String page, Widget child) {
  context.read<AppState>().trackPage(page);
  Navigator.push(context, MaterialPageRoute(builder: (_) => child));
}

class MidwifeShell extends StatelessWidget {
  const MidwifeShell({super.key});
  @override
  Widget build(BuildContext context) => const MobileRoleShell(
    pages: [
      MidwifeDashboard(),
      MidwifeMothers(),
      MidwifeCheckups(),
      MidwifeAppointments(),
      MidwifeProfile(),
    ],
    items: [
      NavigationDestination(
        icon: Icon(Icons.home_outlined),
        selectedIcon: Icon(Icons.home_rounded),
        label: 'Beranda',
      ),
      NavigationDestination(
        icon: Icon(Icons.people_outline_rounded),
        selectedIcon: Icon(Icons.people_rounded),
        label: 'Ibu Hamil',
      ),
      NavigationDestination(
        icon: Icon(Icons.fact_check_outlined),
        selectedIcon: Icon(Icons.fact_check_rounded),
        label: 'Periksa',
      ),
      NavigationDestination(
        icon: Icon(Icons.calendar_month_outlined),
        selectedIcon: Icon(Icons.calendar_month_rounded),
        label: 'Janji',
      ),
      NavigationDestination(
        icon: Icon(Icons.person_outline_rounded),
        selectedIcon: Icon(Icons.person_rounded),
        label: 'Profil',
      ),
    ],
  );
}

class MidwifeDashboard extends StatelessWidget {
  const MidwifeDashboard({super.key});
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final user = app.currentUser!;
    final repo = app.repository;
    return RefreshIndicator(
      onRefresh: app.refresh,
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 30),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  AppColors.softBlue,
                  AppColors.lavenderBackground,
                  AppColors.softPink,
                ],
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    AppInitialAvatar(name: user.name),
                    const Spacer(),
                    AppRoundedIconButton(
                      icon: Icons.grid_view_rounded,
                      tooltip: 'Pusat layanan',
                      onPressed: () => _trackedPush(
                        context,
                        'Pusat Layanan',
                        const AdvancedServicesScreen(),
                      ),
                    ),
                    const SizedBox(width: 10),
                    AppRoundedIconButton(
                      icon: Icons.refresh_rounded,
                      tooltip: 'Muat ulang dashboard',
                      onPressed: app.refresh,
                    ),
                  ],
                ),
                const SizedBox(height: 28),
                const Text('Selamat datang,', style: AppTypography.display),
                Text(
                  user.name,
                  style: AppTypography.display.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Layanan ibu dan bayi',
                  style: AppTypography.caption,
                ),
                const SizedBox(height: 24),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      AppPillChip(
                        label: 'Dashboard',
                        selected: true,
                        onTap: () {},
                      ),
                      const SizedBox(width: 8),
                      AppPillChip(
                        label: 'Data Ibu',
                        selected: false,
                        onTap: () => app.selectTab(1),
                      ),
                      const SizedBox(width: 8),
                      AppPillChip(
                        label: 'Pemeriksaan',
                        selected: false,
                        onTap: () => app.selectTab(2),
                      ),
                      const SizedBox(width: 8),
                      AppPillChip(
                        label: 'Janji Temu',
                        selected: false,
                        onTap: () => app.selectTab(3),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          AppRoleCarousel(
            items: [
              AppCarouselItem(
                asset: 'assets/images/carousel/bidan_dampingan.webp',
                title: 'Ibu dampingan',
                subtitle: 'Pantau kebutuhan ibu yang Anda dampingi.',
                actionLabel: 'Lihat data ibu',
                onTap: () => app.selectTab(1),
              ),
              AppCarouselItem(
                asset: 'assets/images/carousel/bidan_pemeriksaan.webp',
                title: 'Pemeriksaan hari ini',
                subtitle: 'Catat pemeriksaan dengan mudah dan teratur.',
                actionLabel: 'Buka pemeriksaan',
                onTap: () => app.selectTab(2),
              ),
              AppCarouselItem(
                asset: 'assets/images/carousel/bidan_tindak_lanjut.webp',
                title: 'Tindak lanjut',
                subtitle: 'Atur kunjungan dan tugas berikutnya.',
                actionLabel: 'Lihat tugas',
                onTap: () => app.selectTab(3),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: 142,
                  child: FutureBuilder<List<Object>>(
                    future: Future.wait([
                      repo.mothersFor(user),
                      repo.appointmentsFor(user),
                    ]),
                    builder: (_, snap) {
                      if (!snap.hasData) return const AppLoadingState();
                      final mothers = snap.data![0] as List<User>;
                      final appts = snap.data![1] as List<Appointment>;
                      final pending = appts
                          .where((a) => a.status == 'PENDING')
                          .length;
                      final upcoming = appts
                          .where(
                            (a) =>
                                a.requestedAt.isAfter(DateTime.now()) &&
                                a.status != 'REJECTED',
                          )
                          .length;
                      return ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          AppStatCard(
                            label: 'Ibu dampingan aktif',
                            value: '${mothers.length}',
                            icon: Icons.people_rounded,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 12),
                          AppStatCard(
                            label: 'Janji menunggu',
                            value: '$pending',
                            icon: Icons.hourglass_top_rounded,
                            color: AppColors.warning,
                          ),
                          const SizedBox(width: 12),
                          AppStatCard(
                            label: 'Janji mendatang',
                            value: '$upcoming',
                            icon: Icons.event_available_rounded,
                            color: AppColors.success,
                          ),
                        ],
                      );
                    },
                  ),
                ),
                const SizedBox(height: 24),
                const AppSectionHeader(title: 'Akses cepat'),
                const SizedBox(height: 10),
                GridView.count(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisCount: 2,
                  childAspectRatio: 1.65,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  children: [
                    _Quick(
                      icon: Icons.people_rounded,
                      label: 'Data Ibu Hamil',
                      onTap: () => app.selectTab(1),
                    ),
                    _Quick(
                      icon: Icons.fact_check_rounded,
                      label: 'Pemeriksaan',
                      onTap: () => app.selectTab(2),
                    ),
                    _Quick(
                      icon: Icons.calendar_month_rounded,
                      label: 'Janji Temu',
                      onTap: () => app.selectTab(3),
                    ),
                    _Quick(
                      icon: Icons.person_rounded,
                      label: 'Profil',
                      onTap: () => app.selectTab(4),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                AppSectionHeader(
                  title: 'Janji temu mendatang',
                  action: 'Lihat Semua',
                  onAction: () => app.selectTab(3),
                ),
                const SizedBox(height: 10),
                FutureBuilder<List<Appointment>>(
                  future: repo.appointmentsFor(user),
                  builder: (_, snap) {
                    final items = (snap.data ?? [])
                        .where(
                          (a) =>
                              a.requestedAt.isAfter(DateTime.now()) &&
                              a.status != 'REJECTED',
                        )
                        .take(3)
                        .toList();
                    return _AppointmentList(
                      items: items,
                      empty: 'Belum ada janji temu mendatang.',
                    );
                  },
                ),
                const SizedBox(height: 24),
                AppSectionHeader(
                  title: 'Pengajuan menunggu',
                  action: 'Lihat Semua',
                  onAction: () => app.selectTab(3),
                ),
                const SizedBox(height: 10),
                FutureBuilder<List<Appointment>>(
                  future: repo.appointmentsFor(user),
                  builder: (_, snap) {
                    final items = (snap.data ?? [])
                        .where((a) => a.status == 'PENDING')
                        .take(3)
                        .toList();
                    return _AppointmentList(
                      items: items,
                      empty: 'Tidak ada pengajuan yang menunggu.',
                    );
                  },
                ),
                const SizedBox(height: 24),
                AppSectionHeader(
                  title: 'Pemeriksaan terbaru',
                  action: 'Lihat Semua',
                  onAction: () => app.selectTab(2),
                ),
                const SizedBox(height: 10),
                FutureBuilder<List<Checkup>>(
                  future: repo.checkupsFor(user),
                  builder: (_, snap) {
                    final list = (snap.data ?? []).take(3).toList();
                    if (list.isEmpty)
                      return const AppEmptyState(
                        icon: Icons.fact_check_outlined,
                        message: 'Belum ada pemeriksaan terbaru.',
                      );
                    return Column(
                      children: [
                        for (final c in list)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: AppListTileCard(
                              icon: Icons.monitor_heart_outlined,
                              title: _date.format(c.checkedAt),
                              subtitle:
                                  'Ibu Hamil • ${c.gestationalWeeks} minggu',
                              trailing: AppStatusBadge(label: c.status),
                            ),
                          ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 24),
                const AppSectionHeader(title: 'Konsultasi terbaru'),
                const SizedBox(height: 10),
                FutureBuilder<List<User>>(
                  future: repo.mothersFor(app.currentUser!),
                  builder: (_, snap) {
                    final list = (snap.data ?? []).take(3).toList();
                    if (list.isEmpty)
                      return const AppEmptyState(
                        icon: Icons.chat_bubble_outline,
                        message: 'Belum ada percakapan terbaru.',
                      );
                    return Column(
                      children: [
                        for (final m in list)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: AppListTileCard(
                              icon: Icons.chat_bubble_outline_rounded,
                              title: m.name,
                              subtitle: 'Buka percakapan pelayanan',
                              onTap: () => _trackedPush(
                                context,
                                'Konsultasi',
                                ChatScreen(peerId: m.id),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 14),
                const AppSurfaceCard(
                  color: AppColors.lavenderSurface,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.shield_outlined, color: AppColors.primary),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Data kesehatan hanya digunakan untuk pelayanan ibu hamil. Pastikan setiap perubahan sesuai hasil pemeriksaan.',
                          style: AppTypography.caption,
                        ),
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
  }
}

class _Quick extends StatelessWidget {
  const _Quick({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => AppSurfaceCard(
    onTap: onTap,
    child: Row(
      children: [
        CircleAvatar(
          backgroundColor: AppColors.lavenderSurface,
          child: Icon(icon, color: AppColors.primary),
        ),
        const SizedBox(width: 10),
        Expanded(child: Text(label, style: AppTypography.cardTitle)),
      ],
    ),
  );
}

class _AppointmentList extends StatelessWidget {
  const _AppointmentList({required this.items, required this.empty});
  final List<Appointment> items;
  final String empty;
  @override
  Widget build(BuildContext context) {
    if (items.isEmpty)
      return AppEmptyState(
        icon: Icons.event_available_outlined,
        message: empty,
      );
    return Column(
      children: [
        for (final a in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: AppListTileCard(
              icon: Icons.calendar_month_rounded,
              title: _dateTime.format(a.requestedAt),
              subtitle: a.purpose,
              trailing: AppStatusBadge(label: a.status),
            ),
          ),
      ],
    );
  }
}

class MidwifeMothers extends StatelessWidget {
  const MidwifeMothers({super.key});
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return Column(
      children: [
        const AppPageHeader(
          title: 'Data Ibu Hamil',
          subtitle: 'Ibu yang terdaftar dalam pelayanan Desa Wabula.',
          leading: Icon(
            Icons.people_rounded,
            size: 34,
            color: AppColors.primary,
          ),
        ),
        Expanded(
          child: FutureBuilder<List<User>>(
            future: app.repository.mothersFor(app.currentUser!),
            builder: (_, snap) {
              if (!snap.hasData) return const AppLoadingState();
              final list = snap.data!;
              if (list.isEmpty)
                return const Padding(
                  padding: EdgeInsets.all(20),
                  child: AppEmptyState(
                    icon: Icons.people_outline,
                    message: 'Data ibu hamil akan ditampilkan di halaman ini.',
                  ),
                );
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                itemCount: list.length,
                separatorBuilder: (_, __) => const SizedBox(height: 12),
                itemBuilder: (_, i) {
                  final m = list[i];
                  return AppListTileCard(
                    icon: Icons.pregnant_woman_rounded,
                    title: m.name,
                    subtitle: 'Pelayanan ${m.village}',
                    onTap: () => _trackedPush(
                      context,
                      'Detail Ibu Hamil',
                      MidwifeMotherDetail(mother: m),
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

class MidwifeMotherDetail extends StatelessWidget {
  const MidwifeMotherDetail({super.key, required this.mother});
  final User mother;
  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    return Scaffold(
      backgroundColor: AppColors.lavenderBackground,
      body: SafeArea(
        child: FutureBuilder<Pregnancy?>(
          future: app.repository.pregnancyFor(app.currentUser!, mother.id),
          builder: (_, snap) {
            final p = snap.data;
            return ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Row(
                  children: [
                    AppRoundedIconButton(
                      icon: Icons.arrow_back_rounded,
                      tooltip: 'Kembali',
                      onPressed: () => Navigator.pop(context),
                    ),
                    const Spacer(),
                    AppRoundedIconButton(
                      icon: Icons.chat_bubble_outline_rounded,
                      tooltip: 'Buka percakapan',
                      onPressed: () => _trackedPush(
                        context,
                        'Konsultasi',
                        ChatScreen(peerId: mother.id),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 26),
                Center(
                  child: AppInitialAvatar(
                    name: mother.name,
                    size: 112,
                    large: true,
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  mother.name,
                  textAlign: TextAlign.center,
                  style: AppTypography.pageTitle,
                ),
                const Text(
                  'Ibu Hamil • Desa Wabula',
                  textAlign: TextAlign.center,
                  style: AppTypography.caption,
                ),
                const SizedBox(height: 24),
                AppSurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Informasi kehamilan',
                        style: AppTypography.sectionTitle,
                      ),
                      const SizedBox(height: 18),
                      _DetailRow(
                        label: 'HPL',
                        value: p == null
                            ? 'Belum diatur'
                            : _date.format(p.dueDate),
                      ),
                      _DetailRow(
                        label: 'Usia tersimpan',
                        value: p == null ? '—' : '${p.gestationalWeeks} minggu',
                      ),
                      _DetailRow(
                        label: 'Risiko',
                        value: p?.riskLevel ?? 'Belum dinilai',
                      ),
                      _DetailRow(
                        label: 'Status',
                        value: p?.status ?? 'Belum tersedia',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                AppPillButton(
                  label: 'Catat Pemeriksaan',
                  icon: Icons.fact_check_rounded,
                  onPressed: () => _trackedPush(
                    context,
                    'Form Pemeriksaan',
                    MidwifeCheckupForm(mother: mother),
                  ),
                ),
                const SizedBox(height: 12),
                AppPillButton(
                  label: 'Mulai Konsultasi',
                  icon: Icons.chat_bubble_outline_rounded,
                  secondary: true,
                  onPressed: () => _trackedPush(
                    context,
                    'Konsultasi',
                    ChatScreen(peerId: mother.id),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});
  final String label, value;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Row(
      children: [
        Expanded(child: Text(label, style: AppTypography.caption)),
        Text(value, style: AppTypography.cardTitle),
      ],
    ),
  );
}

class MidwifeCheckups extends StatefulWidget {
  const MidwifeCheckups({super.key});

  @override
  State<MidwifeCheckups> createState() => _MidwifeCheckupsState();
}

class _MidwifeCheckupsState extends State<MidwifeCheckups> {
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return Column(
      children: [
        const AppPageHeader(
          title: 'Pemeriksaan',
          subtitle: 'Riwayat catatan pelayanan kehamilan.',
          leading: Icon(
            Icons.fact_check_rounded,
            size: 34,
            color: AppColors.primary,
          ),
        ),
        Expanded(
          child: FutureBuilder<List<Checkup>>(
            future: app.repository.checkupsFor(app.currentUser!),
            builder: (_, snap) {
              if (!snap.hasData) return const AppLoadingState();
              final list = snap.data!;
              if (list.isEmpty)
                return const Padding(
                  padding: EdgeInsets.all(20),
                  child: AppEmptyState(
                    icon: Icons.fact_check_outlined,
                    message: 'Pemeriksaan akan ditampilkan di halaman ini.',
                  ),
                );
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                itemCount: list.length,
                separatorBuilder: (_, __) => const SizedBox(height: 12),
                itemBuilder: (_, i) {
                  final c = list[i];
                  return AppListTileCard(
                    icon: Icons.monitor_heart_outlined,
                    title: _date.format(c.checkedAt),
                    subtitle:
                        'Usia kehamilan ${c.gestationalWeeks} minggu • '
                        '${c.status}${c.notes?.trim().isNotEmpty == true ? '\n${c.notes}' : ''}',
                    trailing: IconButton(
                      tooltip: 'Koreksi pemeriksaan',
                      onPressed: () => _correctCheckup(c),
                      icon: const Icon(Icons.edit_note_rounded),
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

  Future<void> _correctCheckup(Checkup checkup) async {
    final weeks = TextEditingController(text: '${checkup.gestationalWeeks}');
    final notes = TextEditingController(text: checkup.notes ?? '');
    final reason = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final result = await showDialog<({int weeks, String notes, String reason})>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Koreksi pemeriksaan'),
        content: SizedBox(
          width: 480,
          child: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: weeks,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Usia kehamilan (minggu)',
                    ),
                    validator: (value) {
                      final parsed = int.tryParse(value ?? '');
                      return parsed == null || parsed < 0 || parsed > 45
                          ? 'Masukkan usia 0–45 minggu.'
                          : null;
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: notes,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      labelText: 'Catatan hasil pemeriksaan',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: reason,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Alasan koreksi',
                      helperText: 'Wajib dicatat pada audit pemeriksaan.',
                    ),
                    validator: (value) => (value?.trim().length ?? 0) < 5
                        ? 'Jelaskan alasan koreksi minimal 5 karakter.'
                        : null,
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () {
              if (!formKey.currentState!.validate()) return;
              Navigator.pop(dialogContext, (
                weeks: int.parse(weeks.text),
                notes: notes.text.trim(),
                reason: reason.text.trim(),
              ));
            },
            child: const Text('Simpan Koreksi'),
          ),
        ],
      ),
    );
    weeks.dispose();
    notes.dispose();
    reason.dispose();
    if (result == null || !mounted) return;
    try {
      final app = context.read<AppState>();
      await app.repository.correctCheckup(
        actor: app.currentUser!,
        checkup: checkup,
        weeks: result.weeks,
        notes: result.notes,
        reason: result.reason,
      );
      if (!mounted) return;
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Koreksi pemeriksaan tersimpan.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error is StateError
                ? error.message
                : 'Koreksi pemeriksaan gagal disimpan.',
          ),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }
}

class MidwifeCheckupForm extends StatefulWidget {
  const MidwifeCheckupForm({super.key, required this.mother});
  final User mother;
  @override
  State<MidwifeCheckupForm> createState() => _MidwifeCheckupFormState();
}

class _MidwifeCheckupFormState extends State<MidwifeCheckupForm> {
  final form = GlobalKey<FormState>();
  final weeks = TextEditingController();
  final notes = TextEditingController();
  @override
  void dispose() {
    weeks.dispose();
    notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          AppRoundedIconButton(
            icon: Icons.arrow_back_rounded,
            tooltip: 'Kembali',
            onPressed: () => Navigator.pop(context),
          ),
          const SizedBox(height: 24),
          const Text('Catat pemeriksaan', style: AppTypography.pageTitle),
          const SizedBox(height: 6),
          Text(widget.mother.name, style: AppTypography.caption),
          const SizedBox(height: 24),
          AppSurfaceCard(
            child: Form(
              key: form,
              child: Column(
                children: [
                  TextFormField(
                    controller: weeks,
                    keyboardType: TextInputType.number,
                    validator: (v) {
                      final n = int.tryParse(v ?? '');
                      return n == null || n < 0 || n > 45
                          ? 'Masukkan usia 0–45 minggu.'
                          : null;
                    },
                    decoration: const InputDecoration(
                      labelText: 'Usia kehamilan (minggu)',
                      prefixIcon: Icon(Icons.date_range_rounded),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: notes,
                    maxLines: 5,
                    decoration: const InputDecoration(
                      labelText: 'Catatan hasil pemeriksaan',
                    ),
                  ),
                  const SizedBox(height: 18),
                  AppPillButton(
                    label: 'Simpan Pemeriksaan',
                    onPressed: () async {
                      if (!form.currentState!.validate()) return;
                      final app = context.read<AppState>();
                      await app.repository.addCheckup(
                        actor: app.currentUser!,
                        motherId: widget.mother.id,
                        midwifeId: app.currentUser!.id,
                        weeks: int.parse(weeks.text),
                        notes: notes.text.trim(),
                      );
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Pemeriksaan berhasil disimpan.'),
                          ),
                        );
                        Navigator.pop(context);
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          const AppSurfaceCard(
            color: AppColors.lavenderSurface,
            child: Text(
              'Catat hanya informasi yang sesuai dengan hasil pemeriksaan. Aplikasi tidak membuat diagnosis atau penilaian risiko otomatis.',
              style: AppTypography.caption,
            ),
          ),
        ],
      ),
    ),
  );
}

class MidwifeAppointments extends StatefulWidget {
  const MidwifeAppointments({super.key});
  @override
  State<MidwifeAppointments> createState() => _MidwifeAppointmentsState();
}

class _MidwifeAppointmentsState extends State<MidwifeAppointments> {
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return Column(
      children: [
        const AppPageHeader(
          title: 'Janji Temu',
          subtitle: 'Tinjau permintaan dan status jadwal pelayanan.',
          leading: Icon(
            Icons.calendar_month_rounded,
            size: 34,
            color: AppColors.primary,
          ),
        ),
        Expanded(
          child: FutureBuilder<List<Appointment>>(
            future: app.repository.appointmentsFor(app.currentUser!),
            builder: (_, snap) {
              if (!snap.hasData) return const AppLoadingState();
              final list = snap.data!;
              if (list.isEmpty)
                return const Padding(
                  padding: EdgeInsets.all(20),
                  child: AppEmptyState(
                    icon: Icons.event_note_outlined,
                    message: 'Janji temu akan ditampilkan di halaman ini.',
                  ),
                );
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                itemCount: list.length,
                separatorBuilder: (_, __) => const SizedBox(height: 12),
                itemBuilder: (_, i) {
                  final a = list[i];
                  return AppSurfaceCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                _dateTime.format(a.requestedAt),
                                style: AppTypography.cardTitle,
                              ),
                            ),
                            AppStatusBadge(label: a.status),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(a.purpose, style: AppTypography.body),
                        if (a.status == 'PENDING') ...[
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: () =>
                                      _update(app, a.id, 'REJECTED'),
                                  child: const Text('Tolak'),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: FilledButton(
                                  onPressed: () =>
                                      _update(app, a.id, 'APPROVED'),
                                  child: const Text('Setujui'),
                                ),
                              ),
                            ],
                          ),
                        ],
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

  Future<void> _update(AppState app, int id, String status) async {
    String? reason;
    if (status == 'REJECTED') {
      final controller = TextEditingController();
      reason = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Alasan Penolakan'),
          content: TextField(
            controller: controller,
            decoration: const InputDecoration(labelText: 'Alasan wajib'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () {
                if (controller.text.trim().length >= 3) {
                  Navigator.pop(dialogContext, controller.text.trim());
                }
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      );
      controller.dispose();
      if (reason == null) return;
    }
    try {
      await app.repository.updateAppointment(
        actor: app.currentUser!,
        id: id,
        status: status,
        reason: reason,
      );
      if (!mounted) return;
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Janji temu berhasil diproses.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error is StateError ? error.message : 'Janji temu gagal diproses.',
          ),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }
}

class MidwifeProfile extends StatelessWidget {
  const MidwifeProfile({super.key});
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final u = app.currentUser!;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const SizedBox(height: 16),
        const Text('Profil Bidan', style: AppTypography.pageTitle),
        const SizedBox(height: 26),
        Center(child: AppInitialAvatar(name: u.name, size: 96, large: true)),
        const SizedBox(height: 14),
        Text(
          u.name,
          textAlign: TextAlign.center,
          style: AppTypography.sectionTitle,
        ),
        const Text(
          'Bidan Desa Wabula',
          textAlign: TextAlign.center,
          style: AppTypography.caption,
        ),
        const SizedBox(height: 26),
        const AppSurfaceCard(
          child: Row(
            children: [
              Icon(
                Icons.admin_panel_settings_outlined,
                color: AppColors.primary,
              ),
              SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Profil akun dikelola administrator. Hubungi administrator jika ada informasi yang perlu diperbarui.',
                  style: AppTypography.body,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        AppPillButton(
          label: 'Keluar',
          icon: Icons.logout_rounded,
          secondary: true,
          onPressed: () => _logout(context),
        ),
      ],
    );
  }
}

Future<void> _logout(BuildContext context) async {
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
  if (ok == true && context.mounted) {
    await context.read<AppState>().logout();
  }
}
