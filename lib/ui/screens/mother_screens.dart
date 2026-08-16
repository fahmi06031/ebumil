import 'package:flutter/material.dart' hide Notification;
import 'dart:async';

import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../app/design_system/app_colors.dart';
import '../../app/design_system/app_typography.dart';
import '../../data/app_database.dart';
import '../../state/app_state.dart';
import '../components/app_components.dart';
import 'advanced_screens.dart';
import 'role_shell.dart';

final _date = DateFormat('d MMMM yyyy', 'id_ID');
final _dateTime = DateFormat('d MMM yyyy, HH:mm', 'id_ID');

void _trackedPush(BuildContext context, String page, Widget child) {
  context.read<AppState>().trackPage(page);
  Navigator.push(context, MaterialPageRoute(builder: (_) => child));
}

class MotherShell extends StatelessWidget {
  const MotherShell({super.key});
  @override
  Widget build(BuildContext context) => const MobileRoleShell(
    pages: [
      MotherDashboard(),
      MotherCheckups(),
      MotherAppointments(),
      MotherEducation(),
      MotherProfile(),
    ],
    items: [
      NavigationDestination(
        icon: Icon(Icons.home_outlined),
        selectedIcon: Icon(Icons.home_rounded),
        label: 'Beranda',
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
        icon: Icon(Icons.menu_book_outlined),
        selectedIcon: Icon(Icons.menu_book_rounded),
        label: 'Edukasi',
      ),
      NavigationDestination(
        icon: Icon(Icons.person_outline_rounded),
        selectedIcon: Icon(Icons.person_rounded),
        label: 'Profil',
      ),
    ],
  );
}

class MotherDashboard extends StatelessWidget {
  const MotherDashboard({super.key});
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
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 28),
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
                      icon: Icons.notifications_none_rounded,
                      tooltip: 'Notifikasi',
                      badge: true,
                      onPressed: () => _trackedPush(
                        context,
                        'Notifikasi',
                        const MotherNotifications(),
                      ),
                    ),
                    const SizedBox(width: 10),
                    AppRoundedIconButton(
                      icon: Icons.chat_bubble_outline_rounded,
                      tooltip: 'Konsultasi',
                      onPressed: () => _trackedPush(
                        context,
                        'Konsultasi',
                        const ChatScreen(),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 30),
                const Text('Selamat datang,', style: AppTypography.display),
                Text(
                  user.name,
                  style: AppTypography.display.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 24),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      AppPillChip(
                        label: 'Kehamilan',
                        selected: true,
                        icon: Icons.pregnant_woman,
                        onTap: () {},
                      ),
                      const SizedBox(width: 8),
                      AppPillChip(
                        label: 'Pemeriksaan',
                        selected: false,
                        icon: Icons.fact_check_outlined,
                        onTap: () => app.selectTab(1),
                      ),
                      const SizedBox(width: 8),
                      AppPillChip(
                        label: 'Janji Temu',
                        selected: false,
                        icon: Icons.calendar_month_outlined,
                        onTap: () => app.selectTab(2),
                      ),
                      const SizedBox(width: 8),
                      AppPillChip(
                        label: 'Konsultasi',
                        selected: false,
                        icon: Icons.chat_bubble_outline,
                        onTap: () => _trackedPush(
                          context,
                          'Konsultasi',
                          const ChatScreen(),
                        ),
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
                asset: 'assets/images/carousel/ibu_kehamilan.webp',
                title: 'Pantau kehamilan',
                subtitle: 'Simpan informasi penting kehamilan Anda.',
                actionLabel: 'Lihat profil',
                onTap: () => app.selectTab(4),
              ),
              AppCarouselItem(
                asset: 'assets/images/carousel/ibu_pemeriksaan.webp',
                title: 'Jadwal pemeriksaan',
                subtitle: 'Lihat jadwal kunjungan berikutnya.',
                actionLabel: 'Lihat jadwal',
                onTap: () => app.selectTab(2),
              ),
              AppCarouselItem(
                asset: 'assets/images/carousel/ibu_chat.webp',
                title: 'Bidan siap membantu',
                subtitle: 'Kirim pertanyaan kepada bidan pendamping.',
                actionLabel: 'Buka chat',
                onTap: () =>
                    _trackedPush(context, 'Konsultasi', const ChatScreen()),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FutureBuilder<Pregnancy?>(
                  future: repo.pregnancyFor(user, user.id),
                  builder: (_, snap) {
                    final p = snap.data;
                    return AppSurfaceCard(
                      color: AppColors.lavenderSurface,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const CircleAvatar(
                                backgroundColor: Colors.white,
                                foregroundColor: AppColors.primary,
                                child: Icon(Icons.favorite_outline_rounded),
                              ),
                              const SizedBox(width: 12),
                              const Expanded(
                                child: Text(
                                  'Kehamilan Saya',
                                  style: AppTypography.cardTitle,
                                ),
                              ),
                              if (p != null) AppStatusBadge(label: p.status),
                            ],
                          ),
                          const SizedBox(height: 18),
                          Row(
                            children: [
                              Expanded(
                                child: _Info(
                                  label: 'HPL',
                                  value: p == null
                                      ? 'Belum diatur'
                                      : _date.format(p.dueDate),
                                ),
                              ),
                              Expanded(
                                child: _Info(
                                  label: 'Usia tersimpan',
                                  value: p == null
                                      ? '—'
                                      : '${p.gestationalWeeks} minggu',
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          _Info(
                            label: 'Tingkat risiko',
                            value: p?.riskLevel ?? 'Belum dinilai',
                            badge: p != null,
                          ),
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(height: 18),
                const AppSectionHeader(title: 'Janji temu berikutnya'),
                const SizedBox(height: 10),
                FutureBuilder<List<Appointment>>(
                  future: repo.appointmentsFor(user),
                  builder: (_, snap) {
                    final list = (snap.data ?? [])
                        .where(
                          (a) =>
                              a.requestedAt.isAfter(DateTime.now()) &&
                              a.status != 'REJECTED',
                        )
                        .toList();
                    if (list.isEmpty)
                      return const AppEmptyState(
                        icon: Icons.event_available_rounded,
                        message: 'Belum ada janji temu mendatang.',
                      );
                    final a = list.first;
                    return AppListTileCard(
                      icon: Icons.calendar_month_rounded,
                      title: _dateTime.format(a.requestedAt),
                      subtitle: a.purpose,
                      trailing: AppStatusBadge(label: a.status),
                      onTap: () => app.selectTab(2),
                    );
                  },
                ),
                const SizedBox(height: 22),
                AppSectionHeader(
                  title: 'Pemeriksaan terbaru',
                  action: 'Lihat semua',
                  onAction: () => app.selectTab(1),
                ),
                const SizedBox(height: 10),
                FutureBuilder<List<Checkup>>(
                  future: repo.checkupsFor(user),
                  builder: (_, snap) {
                    final list = snap.data ?? [];
                    if (list.isEmpty)
                      return const AppEmptyState(
                        icon: Icons.fact_check_outlined,
                        message: 'Belum ada pemeriksaan yang tercatat.',
                      );
                    final c = list.first;
                    return AppListTileCard(
                      icon: Icons.monitor_heart_outlined,
                      title: _date.format(c.checkedAt),
                      subtitle: 'Usia kehamilan ${c.gestationalWeeks} minggu',
                      trailing: AppStatusBadge(label: c.status),
                      onTap: () => _showCheckup(context, c),
                    );
                  },
                ),
                const SizedBox(height: 22),
                AppSurfaceCard(
                  color: AppColors.softBlue,
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.shield_outlined, color: AppColors.info),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Informasi dalam aplikasi mendukung pelayanan dan tidak menggantikan pemeriksaan tenaga kesehatan.',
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

class _Info extends StatelessWidget {
  const _Info({required this.label, required this.value, this.badge = false});
  final String label, value;
  final bool badge;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: AppTypography.caption),
      const SizedBox(height: 4),
      badge
          ? AppStatusBadge(label: value)
          : Text(value, style: AppTypography.cardTitle),
    ],
  );
}

class MotherCheckups extends StatelessWidget {
  const MotherCheckups({super.key});
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return Column(
      children: [
        const AppPageHeader(
          title: 'Pemeriksaan',
          subtitle: 'Riwayat hasil pemeriksaan yang telah dicatat.',
          leading: Icon(
            Icons.fact_check_rounded,
            color: AppColors.primary,
            size: 34,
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
                    message: 'Belum ada pemeriksaan yang tercatat.',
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
                    subtitle: 'Usia kehamilan ${c.gestationalWeeks} minggu',
                    trailing: AppStatusBadge(label: c.status),
                    onTap: () => _showCheckup(context, c),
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

void _showCheckup(BuildContext context, Checkup c) {
  context.read<AppState>().trackPage('Detail Pemeriksaan');
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: AppRoundedIconButton(
                  icon: Icons.arrow_back_rounded,
                  tooltip: 'Kembali',
                  onPressed: () => Navigator.pop(context),
                ),
              ),
              const SizedBox(height: 24),
              const Text('Detail pemeriksaan', style: AppTypography.pageTitle),
              const SizedBox(height: 8),
              Text(_date.format(c.checkedAt), style: AppTypography.caption),
              const SizedBox(height: 22),
              AppSurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Info(
                      label: 'Usia kehamilan',
                      value: '${c.gestationalWeeks} minggu',
                    ),
                    const Divider(height: 28),
                    _Info(label: 'Status', value: c.status, badge: true),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              AppSurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Catatan pelayanan',
                      style: AppTypography.cardTitle,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      c.notes ?? 'Tidak ada catatan tambahan.',
                      style: AppTypography.body,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              const AppSurfaceCard(
                color: AppColors.lavenderSurface,
                child: Text(
                  'Catatan ini bukan diagnosis otomatis. Hubungi bidan untuk penjelasan sesuai hasil pemeriksaan.',
                  style: AppTypography.caption,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class MotherAppointments extends StatefulWidget {
  const MotherAppointments({super.key});
  @override
  State<MotherAppointments> createState() => _MotherAppointmentsState();
}

class _MotherAppointmentsState extends State<MotherAppointments> {
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return Column(
      children: [
        AppPageHeader(
          title: 'Janji Temu',
          subtitle: 'Ajukan waktu kunjungan yang Anda perlukan.',
          leading: const Icon(
            Icons.calendar_month_rounded,
            color: AppColors.primary,
            size: 34,
          ),
          actions: [
            AppRoundedIconButton(
              icon: Icons.add_rounded,
              tooltip: 'Ajukan janji temu',
              onPressed: () => _request(context),
            ),
          ],
        ),
        Expanded(
          child: FutureBuilder<List<Appointment>>(
            future: app.repository.appointmentsFor(app.currentUser!),
            builder: (_, snap) {
              if (!snap.hasData) return const AppLoadingState();
              final list = snap.data!;
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                itemCount: list.length,
                separatorBuilder: (_, __) => const SizedBox(height: 12),
                itemBuilder: (_, i) {
                  final a = list[i];
                  return AppListTileCard(
                    icon: Icons.event_note_rounded,
                    title: _dateTime.format(a.requestedAt),
                    subtitle: a.purpose,
                    trailing: AppStatusBadge(label: a.status),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _request(BuildContext context) async {
    final app = context.read<AppState>();
    DateTime selected = DateTime.now().add(const Duration(days: 1));
    final purpose = TextEditingController();
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          24,
          20,
          MediaQuery.viewInsetsOf(ctx).bottom + 24,
        ),
        child: StatefulBuilder(
          builder: (_, setModal) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Ajukan Janji Temu',
                style: AppTypography.sectionTitle,
              ),
              const SizedBox(height: 8),
              const Text(
                'Waktu merupakan permintaan dan akan dikonfirmasi bidan.',
                style: AppTypography.caption,
              ),
              const SizedBox(height: 18),
              AppPillChip(
                label: _dateTime.format(selected),
                selected: true,
                icon: Icons.schedule_rounded,
                onTap: () async {
                  final d = await showDatePicker(
                    context: ctx,
                    firstDate: DateTime.now(),
                    lastDate: DateTime.now().add(const Duration(days: 90)),
                    initialDate: selected,
                  );
                  if (d != null) {
                    if (!ctx.mounted) return;
                    final t = await showTimePicker(
                      context: ctx,
                      initialTime: TimeOfDay.fromDateTime(selected),
                    );
                    if (t != null)
                      setModal(
                        () => selected = DateTime(
                          d.year,
                          d.month,
                          d.day,
                          t.hour,
                          t.minute,
                        ),
                      );
                  }
                },
              ),
              const SizedBox(height: 16),
              TextField(
                controller: purpose,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Tujuan kunjungan',
                ),
              ),
              const SizedBox(height: 18),
              AppPillButton(
                label: 'Kirim Pengajuan',
                onPressed: () =>
                    Navigator.pop(ctx, purpose.text.trim().isNotEmpty),
              ),
            ],
          ),
        ),
      ),
    );
    if (ok == true) {
      final midwives = await app.repository.midwivesForMother(app.currentUser!);
      await app.repository.addAppointment(
        actor: app.currentUser!,
        motherId: app.currentUser!.id,
        midwifeId: midwives.first.id,
        at: selected,
        purpose: purpose.text.trim(),
      );
      if (mounted) setState(() {});
    }
    purpose.dispose();
  }
}

class MotherEducation extends StatelessWidget {
  const MotherEducation({super.key});
  @override
  Widget build(BuildContext context) {
    final repo = context.read<AppState>().repository;
    return Column(
      children: [
        const AppPageHeader(
          title: 'Edukasi',
          subtitle: 'Bacaan ringkas untuk mendampingi perjalanan kehamilan.',
          leading: Icon(
            Icons.menu_book_rounded,
            color: AppColors.primary,
            size: 34,
          ),
        ),
        Expanded(
          child: FutureBuilder<List<Article>>(
            future: repo.articlesAll(),
            builder: (_, snap) {
              if (!snap.hasData) return const AppLoadingState();
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                itemCount: snap.data!.length,
                separatorBuilder: (_, __) => const SizedBox(height: 12),
                itemBuilder: (_, i) {
                  final a = snap.data![i];
                  return AppSurfaceCard(
                    onTap: () => _trackedPush(
                      context,
                      'Detail Artikel',
                      ArticleDetail(article: a),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AppStatusBadge(label: a.trimester),
                        const SizedBox(height: 12),
                        Text(a.title, style: AppTypography.sectionTitle),
                        const SizedBox(height: 8),
                        Text(
                          a.summary,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.body,
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Text(
                              '${a.author} • ${_date.format(a.publishedAt)}',
                              style: AppTypography.caption,
                            ),
                            const Spacer(),
                            const Icon(
                              Icons.arrow_forward_rounded,
                              color: AppColors.primary,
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
}

class ArticleDetail extends StatelessWidget {
  const ArticleDetail({super.key, required this.article});
  final Article article;
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.lavenderBackground,
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: AppRoundedIconButton(
              icon: Icons.arrow_back_rounded,
              tooltip: 'Kembali',
              onPressed: () => Navigator.pop(context),
            ),
          ),
          const SizedBox(height: 26),
          AppStatusBadge(label: article.trimester),
          const SizedBox(height: 12),
          Text(article.title, style: AppTypography.pageTitle),
          const SizedBox(height: 8),
          Text(
            '${article.author} • ${_date.format(article.publishedAt)}',
            style: AppTypography.caption,
          ),
          const SizedBox(height: 24),
          AppSurfaceCard(
            child: Text(
              article.content,
              style: AppTypography.body.copyWith(height: 1.7),
            ),
          ),
          const SizedBox(height: 16),
          const AppSurfaceCard(
            color: AppColors.lavenderSurface,
            child: Text(
              'Materi ini bersifat edukatif dan tidak menggantikan konsultasi dengan tenaga kesehatan.',
              style: AppTypography.caption,
            ),
          ),
        ],
      ),
    ),
  );
}

class MotherNotifications extends StatefulWidget {
  const MotherNotifications({super.key});
  @override
  State<MotherNotifications> createState() => _MotherNotificationsState();
}

class _MotherNotificationsState extends State<MotherNotifications> {
  String type = 'Semua';

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            AppPageHeader(
              title: 'Notifikasi',
              subtitle: 'Pembaruan pelayanan dan pengingat Anda.',
              leading: AppRoundedIconButton(
                icon: Icons.arrow_back_rounded,
                tooltip: 'Kembali',
                onPressed: () => Navigator.pop(context),
              ),
              actions: [
                TextButton(
                  onPressed: () async {
                    await app.repository.markAllRead(actor: app.currentUser!);
                    setState(() {});
                  },
                  child: const Text('Tandai Semua Dibaca'),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
              child: DropdownButtonFormField<String>(
                initialValue: type,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Filter notifikasi',
                ),
                items:
                    const [
                          'Semua',
                          'APPOINTMENT',
                          'ANC',
                          'CHAT',
                          'REFERRAL',
                          'ARTICLE',
                          'SYSTEM',
                        ]
                        .map(
                          (value) => DropdownMenuItem(
                            value: value,
                            child: Text(value),
                          ),
                        )
                        .toList(),
                onChanged: (value) => setState(() => type = value!),
              ),
            ),
            Expanded(
              child: FutureBuilder<List<Notification>>(
                future: app.repository.notificationsFor(
                  app.currentUser!.id,
                  type: type == 'Semua' ? null : type,
                ),
                builder: (_, snap) {
                  if (!snap.hasData) return const AppLoadingState();
                  final list = snap.data!;
                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                    itemCount: list.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (_, i) {
                      final n = list[i];
                      return AppSurfaceCard(
                        onTap: n.isRead
                            ? null
                            : () async {
                                await app.repository.markNotificationRead(
                                  actor: app.currentUser!,
                                  item: n,
                                );
                                if (mounted) setState(() {});
                              },
                        color: n.isRead
                            ? Colors.white
                            : AppColors.lavenderSurface,
                        child: Row(
                          children: [
                            CircleAvatar(
                              backgroundColor: Colors.white,
                              child: Icon(
                                n.isRead
                                    ? Icons.notifications_none
                                    : Icons.notifications_active_outlined,
                                color: AppColors.primary,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(n.title, style: AppTypography.cardTitle),
                                  const SizedBox(height: 4),
                                  Text(n.message, style: AppTypography.caption),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              DateFormat('HH:mm').format(n.createdAt),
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
        ),
      ),
    );
  }
}

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, this.peerId});
  final int? peerId;
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final input = TextEditingController();
  final search = TextEditingController();
  bool searching = false;
  int? markedPeer;
  int messageLimit = 50;
  Timer? typingTimer;
  AppState? _app;
  Future<List<User>>? _peersFuture;
  Future<List<Message>>? _messagesFuture;
  int? _peersActorId;
  int? _messageActorId;
  int? _messagePeerId;
  int? _peersSyncStamp;
  int? _messageSyncStamp;
  int? _messageLimit;
  String? _messageQuery;

  Future<List<User>> _loadPeers(AppState app, User me) {
    final syncStamp = app.syncStatus.lastSyncAt?.microsecondsSinceEpoch;
    if (_peersFuture == null ||
        _peersActorId != me.id ||
        _peersSyncStamp != syncStamp) {
      _peersActorId = me.id;
      _peersSyncStamp = syncStamp;
      _peersFuture = me.role == 'BIDAN'
          ? app.repository.mothersFor(me)
          : app.repository.midwivesForMother(me);
    }
    return _peersFuture!;
  }

  Future<List<Message>> _loadMessages(AppState app, User me, User peer) {
    final syncStamp = app.syncStatus.lastSyncAt?.microsecondsSinceEpoch;
    if (_messagesFuture == null ||
        _messageActorId != me.id ||
        _messagePeerId != peer.id ||
        _messageSyncStamp != syncStamp ||
        _messageLimit != messageLimit ||
        _messageQuery != search.text) {
      _messageActorId = me.id;
      _messagePeerId = peer.id;
      _messageSyncStamp = syncStamp;
      _messageLimit = messageLimit;
      _messageQuery = search.text;
      _messagesFuture = app.repository.messagesFor(
        me,
        peer.id,
        query: search.text,
        limit: messageLimit,
      );
    }
    return _messagesFuture!;
  }

  void _invalidateMessages() {
    _messagesFuture = null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _app = context.read<AppState>();
  }

  @override
  void dispose() {
    typingTimer?.cancel();
    unawaited(_app?.closeRealtimeConversation() ?? Future.value());
    input.dispose();
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final me = app.currentUser!;
    return FutureBuilder<List<User>>(
      future: _loadPeers(app, me),
      builder: (_, peers) {
        if (peers.hasError) {
          return Scaffold(
            appBar: AppBar(title: const Text('Konsultasi')),
            body: AppErrorState(
              message: 'Data pasangan konsultasi belum dapat dimuat.',
              onRetry: () => setState(() => _peersFuture = null),
            ),
          );
        }
        if (!peers.hasData) return const Scaffold(body: AppLoadingState());
        if (peers.data!.isEmpty) {
          return Scaffold(
            appBar: AppBar(title: const Text('Konsultasi')),
            body: const AppEmptyState(
              icon: Icons.chat_bubble_outline_rounded,
              message:
                  'Belum ada pasangan pendampingan aktif untuk percakapan.',
            ),
          );
        }
        final peer = peers.data!.firstWhere(
          (u) => u.id == widget.peerId,
          orElse: () => peers.data!.first,
        );
        if (markedPeer != peer.id) {
          markedPeer = peer.id;
          app.repository.markConversationRead(me, peer.id);
          app.openRealtimeConversation(peer);
        }
        return Scaffold(
          resizeToAvoidBottomInset: true,
          backgroundColor: AppColors.lavenderBackground,
          body: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      AppRoundedIconButton(
                        icon: Icons.arrow_back_rounded,
                        tooltip: 'Kembali',
                        onPressed: () => Navigator.pop(context),
                      ),
                      const SizedBox(width: 12),
                      AppInitialAvatar(name: peer.name),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(peer.name, style: AppTypography.cardTitle),
                            Text(
                              app.peerTyping
                                  ? 'sedang mengetik...'
                                  : app.peerOnline
                                  ? 'Online'
                                  : peer.role == 'BIDAN'
                                  ? 'Bidan Desa Wabula'
                                  : 'Ibu Hamil',
                              style: AppTypography.caption,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Cari pesan',
                        onPressed: () => setState(() => searching = !searching),
                        icon: const Icon(Icons.search_rounded),
                      ),
                    ],
                  ),
                ),
                if (searching)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                    child: TextField(
                      controller: search,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        hintText: 'Cari isi pesan',
                        prefixIcon: Icon(Icons.search_rounded),
                      ),
                    ),
                  ),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  decoration: const BoxDecoration(
                    color: AppColors.surface,
                    border: Border(bottom: BorderSide(color: AppColors.border)),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.info_outline_rounded, size: 18),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Pesan tersimpan offline dan disinkronkan antarperangkat saat koneksi tersedia. Chat bukan layanan darurat; hubungi 119 atau fasilitas terdekat.',
                          style: AppTypography.caption,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: FutureBuilder<List<Message>>(
                    future: _loadMessages(app, me, peer),
                    builder: (_, snap) {
                      if (snap.hasError) {
                        debugPrint(
                          'Gagal memuat chat dari Drift: ${snap.error}\n'
                          '${snap.stackTrace}',
                        );
                        return AppErrorState(
                          message: 'Pesan belum dapat dimuat dari cache lokal.',
                          onRetry: () => setState(_invalidateMessages),
                        );
                      }
                      if (!snap.hasData) return const AppLoadingState();
                      final messages = snap.data!;
                      final hasOlder =
                          messages.length >= messageLimit && messageLimit < 200;
                      return ListView.builder(
                        padding: const EdgeInsets.all(18),
                        itemCount: messages.length + (hasOlder ? 1 : 0),
                        itemBuilder: (_, i) {
                          if (hasOlder && i == 0) {
                            return Center(
                              child: TextButton.icon(
                                onPressed: () => setState(() {
                                  messageLimit = (messageLimit + 50).clamp(
                                    1,
                                    200,
                                  );
                                  _invalidateMessages();
                                }),
                                icon: const Icon(Icons.history_rounded),
                                label: const Text('Muat pesan lebih lama'),
                              ),
                            );
                          }
                          final m = messages[i - (hasOlder ? 1 : 0)];
                          final mine = m.senderId == me.id;
                          final system = m.messageType == 'SYSTEM';
                          return Align(
                            alignment: system
                                ? Alignment.center
                                : mine
                                ? Alignment.centerRight
                                : Alignment.centerLeft,
                            child: Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              constraints: const BoxConstraints(maxWidth: 300),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                color: system
                                    ? AppColors.lavenderSurface
                                    : mine
                                    ? AppColors.primary
                                    : Colors.white,
                                borderRadius: BorderRadius.circular(20),
                                border: mine
                                    ? null
                                    : Border.all(color: AppColors.border),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    m.body,
                                    style: TextStyle(
                                      color: system
                                          ? AppColors.textPrimary
                                          : mine
                                          ? Colors.white
                                          : AppColors.textPrimary,
                                      height: 1.4,
                                    ),
                                  ),
                                  if (mine && m.status == 'FAILED')
                                    TextButton(
                                      onPressed: () async {
                                        await app.retryChatMessage(m.id);
                                        if (mounted) {
                                          setState(_invalidateMessages);
                                        }
                                      },
                                      child: const Text('Coba lagi'),
                                    ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${DateFormat('HH:mm').format(m.sentAt)}${mine ? ' • ${m.status}' : ''}',
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: mine
                                          ? Colors.white70
                                          : AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
                if (me.role == 'BIDAN')
                  SizedBox(
                    height: 46,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      children: [
                        for (final reply in const [
                          'Baik, terima kasih informasinya.',
                          'Silakan datang sesuai jadwal.',
                          'Untuk kondisi darurat, segera hubungi layanan kesehatan.',
                        ])
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ActionChip(
                              label: Text(reply),
                              onPressed: () => input.text = reply,
                            ),
                          ),
                      ],
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: input,
                          onChanged: (value) {
                            app.sendTyping(value.trim().isNotEmpty);
                            typingTimer?.cancel();
                            typingTimer = Timer(
                              const Duration(seconds: 2),
                              () => app.sendTyping(false),
                            );
                          },
                          minLines: 1,
                          maxLines: 4,
                          decoration: const InputDecoration(
                            hintText: 'Tulis pesan...',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      AppRoundedIconButton(
                        icon: Icons.send_rounded,
                        tooltip: 'Kirim pesan',
                        onPressed: () async {
                          final text = input.text.trim();
                          if (text.isEmpty) return;
                          await app.sendChat(peer: peer, body: text);
                          input.clear();
                          await app.sendTyping(false);
                          setState(_invalidateMessages);
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class MotherProfile extends StatelessWidget {
  const MotherProfile({super.key});
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final u = app.currentUser!;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const SizedBox(height: 16),
        const Text('Profil Ibu', style: AppTypography.pageTitle),
        const SizedBox(height: 24),
        Center(child: AppInitialAvatar(name: u.name, size: 92, large: true)),
        const SizedBox(height: 14),
        Text(
          u.name,
          textAlign: TextAlign.center,
          style: AppTypography.sectionTitle,
        ),
        Text(
          u.email,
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
                  'Data profil pelayanan dikelola bersama administrator sesuai prosedur yang berlaku.',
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
          onPressed: () => _confirmLogout(context),
        ),
      ],
    );
  }
}

Future<void> _confirmLogout(BuildContext context) async {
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
