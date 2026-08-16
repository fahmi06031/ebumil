import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../app/design_system/app_colors.dart';
import '../../app/design_system/app_typography.dart';
import '../../data/app_database.dart';
import '../../state/app_state.dart';
import '../components/app_components.dart';
import '../components/profile_settings.dart';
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
    flatNavigation: true,
    pages: [
      MidwifeHomeScreen(),
      MidwifeMothers(),
      MidwifeCheckups(),
      MidwifeAppointments(),
      MidwifeProfile(),
    ],
    items: [
      NavigationDestination(
        icon: AppSvgIcon('home_outlined', opacity: .56),
        selectedIcon: AppSvgIcon('home_rounded'),
        label: 'Beranda',
      ),
      NavigationDestination(
        icon: AppSvgIcon('people_outline_rounded', opacity: .56),
        selectedIcon: AppSvgIcon('people_rounded'),
        label: 'Ibu Hamil',
      ),
      NavigationDestination(
        icon: AppSvgIcon('fact_check_outlined', opacity: .56),
        selectedIcon: AppSvgIcon('fact_check_rounded'),
        label: 'Periksa',
      ),
      NavigationDestination(
        icon: AppSvgIcon('calendar_month_outlined', opacity: .56),
        selectedIcon: AppSvgIcon('calendar_month_rounded'),
        label: 'Janji',
      ),
      NavigationDestination(
        icon: AppSvgIcon('person_outline_rounded', opacity: .56),
        selectedIcon: AppSvgIcon('person_rounded'),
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
                    AppInitialAvatar(
                      name: user.name,
                      imageBytes: app.profilePhotoBytes,
                    ),
                    const Spacer(),
                    AppRoundedIconButton(
                      icon: 'grid_view_rounded',
                      tooltip: 'Pusat layanan',
                      onPressed: () => _trackedPush(
                        context,
                        'Pusat Layanan',
                        const AdvancedServicesScreen(),
                      ),
                    ),
                    const SizedBox(width: 10),
                    AppRoundedIconButton(
                      icon: 'refresh_rounded',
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
                            icon: 'people_rounded',
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 12),
                          AppStatCard(
                            label: 'Janji menunggu',
                            value: '$pending',
                            icon: 'hourglass_top_rounded',
                            color: AppColors.warning,
                          ),
                          const SizedBox(width: 12),
                          AppStatCard(
                            label: 'Janji mendatang',
                            value: '$upcoming',
                            icon: 'event_available_rounded',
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
                      icon: 'people_rounded',
                      label: 'Data Ibu Hamil',
                      onTap: () => app.selectTab(1),
                    ),
                    _Quick(
                      icon: 'fact_check_rounded',
                      label: 'Pemeriksaan',
                      onTap: () => app.selectTab(2),
                    ),
                    _Quick(
                      icon: 'calendar_month_rounded',
                      label: 'Janji Temu',
                      onTap: () => app.selectTab(3),
                    ),
                    _Quick(
                      icon: 'person_rounded',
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
                        icon: 'fact_check_outlined',
                        message: 'Belum ada pemeriksaan terbaru.',
                      );
                    return Column(
                      children: [
                        for (final c in list)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: AppListTileCard(
                              icon: 'monitor_heart_outlined',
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
                        icon: 'chat_bubble_outline',
                        message: 'Belum ada percakapan terbaru.',
                      );
                    return Column(
                      children: [
                        for (final m in list)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: AppListTileCard(
                              icon: 'chat_bubble_outline_rounded',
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
                      AppSvgIcon('shield_outlined'),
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
  final String icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => AppSurfaceCard(
    onTap: onTap,
    child: Row(
      children: [
        CircleAvatar(
          backgroundColor: AppColors.lavenderSurface,
          child: AppSvgIcon(icon, semanticLabel: label),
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
      return AppEmptyState(icon: 'event_available_outlined', message: empty);
    return Column(
      children: [
        for (final a in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: AppListTileCard(
              icon: 'calendar_month_rounded',
              title: _dateTime.format(a.requestedAt),
              subtitle: a.purpose,
              trailing: AppStatusBadge(label: a.status),
            ),
          ),
      ],
    );
  }
}

class MidwifeHomeScreen extends StatelessWidget {
  const MidwifeHomeScreen({super.key});

  bool _isSameDay(DateTime first, DateTime second) =>
      first.year == second.year &&
      first.month == second.month &&
      first.day == second.day;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final user = app.currentUser!;
    final repository = app.repository;
    final now = DateTime.now();
    final villageName = user.village
        .replaceFirst(RegExp(r'^Desa\s+', caseSensitive: false), '')
        .trim();
    final dashboardName = villageName.isEmpty
        ? user.name
        : 'Bidan $villageName';

    return RefreshIndicator(
      onRefresh: app.refresh,
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          _MidwifeHomeHeader(
            name: dashboardName,
            village: user.village,
            onServices: () => _trackedPush(
              context,
              'Pusat Layanan',
              const AdvancedServicesScreen(),
            ),
            onRefresh: app.refresh,
          ),
          _MidwifeHomeTabs(onSelected: app.selectTab),
          const SizedBox(height: 16),
          _MidwifeHomeCarousel(
            items: [
              _MidwifeHomeHero(
                asset: 'assets/images/carousel/bidan_dampingan.webp',
                title: 'Ibu dampingan',
                subtitle: 'Pantau seluruh ibu hamil yang Anda dampingi.',
                actionLabel: 'Lihat data ibu',
                onTap: () => app.selectTab(1),
              ),
              _MidwifeHomeHero(
                asset: 'assets/images/carousel/bidan_pemeriksaan.webp',
                title: 'Pemeriksaan',
                subtitle: 'Catat hasil pemeriksaan secara teratur.',
                actionLabel: 'Buka pemeriksaan',
                onTap: () => app.selectTab(2),
              ),
            ],
          ),
          const Divider(height: 30, color: AppColors.border),
          FutureBuilder<List<Object>>(
            future: Future.wait([
              repository.mothersFor(user),
              repository.appointmentsFor(user),
              repository.checkupsFor(user),
            ]),
            builder: (_, snapshot) {
              if (!snapshot.hasData) {
                return const SizedBox(height: 126, child: AppLoadingState());
              }
              final mothers = snapshot.data![0] as List<User>;
              final appointments = snapshot.data![1] as List<Appointment>;
              final checkups = snapshot.data![2] as List<Checkup>;
              return _MidwifeHomeStats(
                mothers: mothers.length,
                pending: appointments
                    .where((appointment) => appointment.status == 'PENDING')
                    .length,
                today: checkups
                    .where((checkup) => _isSameDay(checkup.checkedAt, now))
                    .length,
              );
            },
          ),
          const Divider(height: 1, color: AppColors.border),
          FutureBuilder<List<Object>>(
            future: Future.wait([
              repository.appointmentsFor(user),
              repository.checkupsFor(user),
            ]),
            builder: (_, snapshot) {
              final appointments = snapshot.hasData
                  ? snapshot.data![0] as List<Appointment>
                  : <Appointment>[];
              final checkups = snapshot.hasData
                  ? snapshot.data![1] as List<Checkup>
                  : <Checkup>[];
              return _MidwifeTodayAgenda(
                appointments: appointments
                    .where(
                      (appointment) =>
                          _isSameDay(appointment.requestedAt, now) &&
                          appointment.status != 'REJECTED' &&
                          appointment.status != 'CANCELLED',
                    )
                    .toList(),
                checkups: checkups
                    .where((checkup) => _isSameDay(checkup.checkedAt, now))
                    .toList(),
              );
            },
          ),
          const Divider(height: 1, color: AppColors.border),
          _MidwifeQuickAccess(onSelected: app.selectTab),
          const Divider(height: 1, color: AppColors.border),
          FutureBuilder<List<Appointment>>(
            future: repository.appointmentsFor(user),
            builder: (_, snapshot) {
              final appointments = (snapshot.data ?? <Appointment>[])
                  .where(
                    (appointment) =>
                        appointment.requestedAt.isAfter(now) &&
                        appointment.status != 'REJECTED' &&
                        appointment.status != 'CANCELLED',
                  )
                  .take(3)
                  .toList();
              return _MidwifeAppointmentSection(
                title: 'Janji temu mendatang',
                emptyText: 'Belum ada janji temu mendatang',
                emptyIcon: 'event_available_outlined',
                appointments: appointments,
                onSeeAll: () => app.selectTab(3),
              );
            },
          ),
          const Divider(height: 1, color: AppColors.border),
          FutureBuilder<List<Appointment>>(
            future: repository.appointmentsFor(user),
            builder: (_, snapshot) {
              final appointments = (snapshot.data ?? <Appointment>[])
                  .where((appointment) => appointment.status == 'PENDING')
                  .take(3)
                  .toList();
              return _MidwifeAppointmentSection(
                title: 'Pengajuan menunggu',
                emptyText: 'Tidak ada pengajuan yang menunggu',
                emptyIcon: 'fact_check_outlined',
                appointments: appointments,
                onSeeAll: () => app.selectTab(3),
              );
            },
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

class _MidwifeHomeHeader extends StatelessWidget {
  const _MidwifeHomeHeader({
    required this.name,
    required this.village,
    required this.onServices,
    required this.onRefresh,
  });

  final String name;
  final String village;
  final VoidCallback onServices;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(18, 20, 10, 18),
    child: Row(
      children: [
        AppInitialAvatar(name: name, size: 60, large: true),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Selamat datang,',
                style: TextStyle(
                  color: Color(0xFF15162D),
                  fontSize: 17,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFF080B2C),
                  fontSize: 25,
                  height: 1.12,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  const AppSvgIcon(
                    'location_on_rounded',
                    size: 18,
                    semanticLabel: 'Lokasi',
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      village.trim().toLowerCase().startsWith('desa ')
                          ? village
                          : 'Desa $village',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFF555466),
                        fontSize: 14,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Pusat layanan',
          onPressed: onServices,
          icon: const AppSvgIcon(
            'grid_view_rounded',
            size: 29,
            semanticLabel: 'Pusat layanan',
          ),
        ),
        IconButton(
          tooltip: 'Muat ulang dashboard',
          onPressed: onRefresh,
          icon: const AppSvgIcon(
            'refresh_rounded',
            size: 30,
            semanticLabel: 'Muat ulang dashboard',
          ),
        ),
      ],
    ),
  );
}

class _MidwifeHomeTabs extends StatelessWidget {
  const _MidwifeHomeTabs({required this.onSelected});

  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) => Container(
    height: 58,
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: AppColors.border)),
    ),
    child: Row(
      children: [
        _MidwifeHomeTab(label: 'Dashboard', selected: true, onTap: () {}),
        _MidwifeHomeTab(label: 'Data Ibu', onTap: () => onSelected(1)),
        _MidwifeHomeTab(label: 'Pemeriksaan', onTap: () => onSelected(2)),
      ],
    ),
  );
}

class _MidwifeHomeTab extends StatelessWidget {
  const _MidwifeHomeTab({
    required this.label,
    required this.onTap,
    this.selected = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) => Expanded(
    child: InkWell(
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Expanded(
            child: Center(
              child: Text(
                label,
                style: TextStyle(
                  color: selected
                      ? AppColors.primaryDark
                      : const Color(0xFF292A3D),
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          Container(
            width: double.infinity,
            height: 3,
            color: selected ? AppColors.primary : Colors.transparent,
          ),
        ],
      ),
    ),
  );
}

class _MidwifeHomeHero {
  const _MidwifeHomeHero({
    required this.asset,
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.onTap,
  });

  final String asset;
  final String title;
  final String subtitle;
  final String actionLabel;
  final VoidCallback onTap;
}

class _MidwifeHomeCarousel extends StatefulWidget {
  const _MidwifeHomeCarousel({required this.items});

  final List<_MidwifeHomeHero> items;

  @override
  State<_MidwifeHomeCarousel> createState() => _MidwifeHomeCarouselState();
}

class _MidwifeHomeCarouselState extends State<_MidwifeHomeCarousel> {
  late final PageController _controller;
  Timer? _timer;
  int _page = 0;

  @override
  void initState() {
    super.initState();
    _controller = PageController();
    if (widget.items.length > 1) {
      _timer = Timer.periodic(const Duration(seconds: 5), (_) {
        if (!mounted || !_controller.hasClients) return;
        final next = (_page + 1) % widget.items.length;
        _controller.animateToPage(
          next,
          duration: const Duration(milliseconds: 420),
          curve: Curves.easeOutCubic,
        );
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      SizedBox(
        height: 220,
        child: PageView.builder(
          controller: _controller,
          itemCount: widget.items.length,
          onPageChanged: (page) => setState(() => _page = page),
          itemBuilder: (_, index) {
            final item = widget.items[index];
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.asset(item.asset, fit: BoxFit.cover),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                          colors: [
                            Color(0xE5694EE8),
                            Color(0xA46F58D9),
                            Color(0x18FFFFFF),
                          ],
                          stops: [0, .48, 1],
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(26, 28, 150, 25),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.title,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 23,
                              height: 1.15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Expanded(
                            child: Text(
                              item.subtitle,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14.5,
                                height: 1.45,
                              ),
                            ),
                          ),
                          OutlinedButton(
                            onPressed: item.onTap,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              side: const BorderSide(
                                color: Colors.white,
                                width: 1.4,
                              ),
                              minimumSize: const Size(0, 43),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 15,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(9),
                              ),
                            ),
                            child: Text(
                              item.actionLabel,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
      const SizedBox(height: 12),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(widget.items.length, (index) {
          final selected = index == _page;
          return AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            width: selected ? 18 : 8,
            height: 7,
            margin: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              color: selected ? AppColors.primary : AppColors.lavenderSurface,
              borderRadius: BorderRadius.circular(8),
            ),
          );
        }),
      ),
    ],
  );
}

class _MidwifeHomeStats extends StatelessWidget {
  const _MidwifeHomeStats({
    required this.mothers,
    required this.pending,
    required this.today,
  });

  final int mothers;
  final int pending;
  final int today;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 126,
    child: Row(
      children: [
        _MidwifeStat(
          icon: 'people_rounded',
          value: mothers,
          label: 'Ibu dampingan aktif',
        ),
        const VerticalDivider(
          width: 1,
          indent: 16,
          endIndent: 16,
          color: AppColors.border,
        ),
        _MidwifeStat(
          icon: 'hourglass_top_rounded',
          value: pending,
          label: 'Janji menunggu',
        ),
        const VerticalDivider(
          width: 1,
          indent: 16,
          endIndent: 16,
          color: AppColors.border,
        ),
        _MidwifeStat(
          icon: 'fact_check_outlined',
          value: today,
          label: 'Pemeriksaan hari ini',
        ),
      ],
    ),
  );
}

class _MidwifeStat extends StatelessWidget {
  const _MidwifeStat({
    required this.icon,
    required this.value,
    required this.label,
  });

  final String icon;
  final int value;
  final String label;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 14),
      child: Column(
        children: [
          AppSvgIcon(icon, size: 26, semanticLabel: label),
          const SizedBox(height: 4),
          Text(
            '$value',
            style: const TextStyle(
              color: Color(0xFF080B2C),
              fontSize: 29,
              height: 1,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            style: const TextStyle(
              color: Color(0xFF191A2A),
              fontSize: 12.5,
              height: 1.18,
            ),
          ),
        ],
      ),
    ),
  );
}

class _MidwifeTodayAgenda extends StatelessWidget {
  const _MidwifeTodayAgenda({
    required this.appointments,
    required this.checkups,
  });

  final List<Appointment> appointments;
  final List<Checkup> checkups;

  @override
  Widget build(BuildContext context) {
    final empty = appointments.isEmpty && checkups.isEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 23, 20, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              AppSvgIcon(
                'calendar_month_outlined',
                size: 24,
                semanticLabel: 'Agenda hari ini',
              ),
              SizedBox(width: 12),
              Text(
                'Agenda Hari Ini',
                style: TextStyle(
                  color: Color(0xFF0A0D2D),
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 17),
          const Divider(height: 1, color: AppColors.border),
          if (empty)
            const _MidwifeEmptyRow(
              icon: 'event_available_outlined',
              text: 'Belum ada agenda hari ini',
            )
          else ...[
            for (final appointment in appointments)
              _MidwifeAgendaRow(
                icon: 'calendar_month_rounded',
                title: DateFormat('HH:mm').format(appointment.requestedAt),
                subtitle: appointment.purpose,
              ),
            for (final checkup in checkups)
              _MidwifeAgendaRow(
                icon: 'fact_check_outlined',
                title: DateFormat('HH:mm').format(checkup.checkedAt),
                subtitle: 'Pemeriksaan kehamilan',
              ),
          ],
        ],
      ),
    );
  }
}

class _MidwifeAgendaRow extends StatelessWidget {
  const _MidwifeAgendaRow({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final String icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 14),
    child: Row(
      children: [
        AppSvgIcon(icon, size: 36, semanticLabel: subtitle),
        const SizedBox(width: 16),
        Text(
          title,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),
        const SizedBox(width: 12),
        Expanded(child: Text(subtitle, style: const TextStyle(fontSize: 14))),
      ],
    ),
  );
}

class _MidwifeQuickAccess extends StatelessWidget {
  const _MidwifeQuickAccess({required this.onSelected});

  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 27, 20, 30),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Akses Cepat',
          style: TextStyle(
            color: Color(0xFF080B2C),
            fontSize: 24,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 19),
        SizedBox(
          height: 260,
          child: Column(
            children: [
              Expanded(
                child: Row(
                  children: [
                    _MidwifeQuickItem(
                      icon: 'pregnant_woman_rounded',
                      label: 'Data Ibu Hamil',
                      onTap: () => onSelected(1),
                    ),
                    const VerticalDivider(width: 1, color: AppColors.border),
                    _MidwifeQuickItem(
                      icon: 'fact_check_rounded',
                      label: 'Pemeriksaan',
                      onTap: () => onSelected(2),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: AppColors.border),
              Expanded(
                child: Row(
                  children: [
                    _MidwifeQuickItem(
                      icon: 'event_available_rounded',
                      label: 'Janji Temu',
                      onTap: () => onSelected(3),
                    ),
                    const VerticalDivider(width: 1, color: AppColors.border),
                    _MidwifeQuickItem(
                      icon: 'person_rounded',
                      label: 'Profil',
                      onTap: () => onSelected(4),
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

class _MidwifeQuickItem extends StatelessWidget {
  const _MidwifeQuickItem({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final String icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
    child: InkWell(
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AppSvgIcon(icon, size: 55, semanticLabel: label),
          const SizedBox(height: 11),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Color(0xFF080B2C),
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    ),
  );
}

class _MidwifeAppointmentSection extends StatelessWidget {
  const _MidwifeAppointmentSection({
    required this.title,
    required this.emptyText,
    required this.emptyIcon,
    required this.appointments,
    required this.onSeeAll,
  });

  final String title;
  final String emptyText;
  final String emptyIcon;
  final List<Appointment> appointments;
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 24, 20, 25),
    child: Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  color: Color(0xFF080B2C),
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            TextButton(
              onPressed: onSeeAll,
              child: const Text(
                'Lihat semua',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        const Divider(height: 1, color: AppColors.border),
        if (appointments.isEmpty)
          _MidwifeEmptyRow(icon: emptyIcon, text: emptyText)
        else
          for (var index = 0; index < appointments.length; index++) ...[
            _MidwifeAppointmentRow(appointment: appointments[index]),
            if (index < appointments.length - 1)
              const Divider(height: 1, color: AppColors.border),
          ],
      ],
    ),
  );
}

class _MidwifeAppointmentRow extends StatelessWidget {
  const _MidwifeAppointmentRow({required this.appointment});

  final Appointment appointment;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 15),
    child: Row(
      children: [
        const AppSvgIcon(
          'calendar_month_rounded',
          size: 40,
          semanticLabel: 'Janji temu',
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                appointment.purpose,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _dateTime.format(appointment.requestedAt),
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
        AppStatusBadge(label: appointment.status),
      ],
    ),
  );
}

class _MidwifeEmptyRow extends StatelessWidget {
  const _MidwifeEmptyRow({required this.icon, required this.text});

  final String icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 24, 6, 20),
    child: Row(
      children: [
        AppSvgIcon(icon, size: 49, semanticLabel: text, opacity: .62),
        const SizedBox(width: 22),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              color: Color(0xFF262638),
              fontSize: 15,
              height: 1.35,
            ),
          ),
        ),
      ],
    ),
  );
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
          leading: AppSvgIcon('people_rounded', size: 34),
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
                    icon: 'people_outline',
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
                    icon: 'pregnant_woman_rounded',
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
                      icon: 'arrow_back_rounded',
                      tooltip: 'Kembali',
                      onPressed: () => Navigator.pop(context),
                    ),
                    const Spacer(),
                    AppRoundedIconButton(
                      icon: 'chat_bubble_outline_rounded',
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
                  icon: 'fact_check_rounded',
                  onPressed: () => _trackedPush(
                    context,
                    'Form Pemeriksaan',
                    MidwifeCheckupForm(mother: mother),
                  ),
                ),
                const SizedBox(height: 12),
                AppPillButton(
                  label: 'Mulai Konsultasi',
                  icon: 'chat_bubble_outline_rounded',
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
          leading: AppSvgIcon('fact_check_rounded', size: 34),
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
                    icon: 'fact_check_outlined',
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
                    icon: 'monitor_heart_outlined',
                    title: _date.format(c.checkedAt),
                    subtitle:
                        'Usia kehamilan ${c.gestationalWeeks} minggu • '
                        '${c.status}${c.notes?.trim().isNotEmpty == true ? '\n${c.notes}' : ''}',
                    trailing: IconButton(
                      tooltip: 'Koreksi pemeriksaan',
                      onPressed: () => _correctCheckup(c),
                      icon: const AppSvgIcon('edit_note_rounded'),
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
            icon: 'arrow_back_rounded',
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
                      prefixIcon: AppSvgIcon('date_range_rounded'),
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
          leading: AppSvgIcon('calendar_month_rounded', size: 34),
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
                    icon: 'event_note_outlined',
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
  Widget build(BuildContext context) => ProfileSettingsBody(
    title: 'Profil Bidan',
    roleLabel: 'Bidan',
    onLogout: () => _logout(context),
  );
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
