import 'package:flutter/material.dart' hide Notification;
import 'dart:async';

import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../app/design_system/app_colors.dart';
import '../../app/design_system/app_typography.dart';
import '../../data/app_database.dart';
import '../../state/app_state.dart';
import '../components/app_components.dart';
import '../components/profile_settings.dart';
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
    flatNavigation: true,
    pages: [
      MotherHomeScreen(),
      MotherCheckups(),
      MotherAppointments(),
      MotherEducation(),
      MotherProfile(),
    ],
    items: [
      NavigationDestination(
        icon: AppSvgIcon('home_outlined', opacity: .56),
        selectedIcon: AppSvgIcon('home_rounded'),
        label: 'Beranda',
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
        icon: AppSvgIcon('menu_book_outlined', opacity: .56),
        selectedIcon: AppSvgIcon('menu_book_rounded'),
        label: 'Edukasi',
      ),
      NavigationDestination(
        icon: AppSvgIcon('person_outline_rounded', opacity: .56),
        selectedIcon: AppSvgIcon('person_rounded'),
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
                      icon: 'notifications_none_rounded',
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
                      icon: 'chat_bubble_outline_rounded',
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
                        icon: 'pregnant_woman',
                        onTap: () {},
                      ),
                      const SizedBox(width: 8),
                      AppPillChip(
                        label: 'Pemeriksaan',
                        selected: false,
                        icon: 'fact_check_outlined',
                        onTap: () => app.selectTab(1),
                      ),
                      const SizedBox(width: 8),
                      AppPillChip(
                        label: 'Janji Temu',
                        selected: false,
                        icon: 'calendar_month_outlined',
                        onTap: () => app.selectTab(2),
                      ),
                      const SizedBox(width: 8),
                      AppPillChip(
                        label: 'Konsultasi',
                        selected: false,
                        icon: 'chat_bubble_outline',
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
                                child: AppSvgIcon('favorite_outline_rounded'),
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
                        icon: 'event_available_rounded',
                        message: 'Belum ada janji temu mendatang.',
                      );
                    final a = list.first;
                    return AppListTileCard(
                      icon: 'calendar_month_rounded',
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
                        icon: 'fact_check_outlined',
                        message: 'Belum ada pemeriksaan yang tercatat.',
                      );
                    final c = list.first;
                    return AppListTileCard(
                      icon: 'monitor_heart_outlined',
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
                      AppSvgIcon(
                        'shield_outlined',
                        semanticLabel: 'Informasi kesehatan',
                        colorFilter: ColorFilter.mode(
                          AppColors.info,
                          BlendMode.srcIn,
                        ),
                      ),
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

class MotherHomeScreen extends StatelessWidget {
  const MotherHomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final user = app.currentUser!;
    final villageName = user.village
        .replaceFirst(RegExp(r'^Desa\s+', caseSensitive: false), '')
        .trim();
    final dashboardName = villageName.isEmpty ? user.name : 'Ibu $villageName';

    return RefreshIndicator(
      onRefresh: app.refresh,
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          _MotherHomeHeader(
            name: dashboardName,
            village: user.village,
            onServices: () => _trackedPush(
              context,
              'Pusat Layanan',
              const AdvancedServicesScreen(),
            ),
            onNotifications: () => _trackedPush(
              context,
              'Notifikasi',
              const MotherNotifications(),
            ),
            onChat: () =>
                _trackedPush(context, 'Konsultasi', const ChatScreen()),
          ),
          _MotherHomeTabs(onSelected: app.selectTab),
          const SizedBox(height: 16),
          _MotherHomeCarousel(
            items: [
              _MotherHomeHero(
                asset: 'assets/images/carousel/ibu_kehamilan.webp',
                title: 'Pantau kehamilan',
                subtitle: 'Simpan informasi penting kehamilan Anda.',
                actionLabel: 'Lihat profil',
                onTap: () => app.selectTab(4),
              ),
              _MotherHomeHero(
                asset: 'assets/images/carousel/ibu_chat.webp',
                title: 'Bidan siap membantu',
                subtitle: 'Kirim pertanyaan kepada bidan pendamping.',
                actionLabel: 'Buka chat',
                onTap: () =>
                    _trackedPush(context, 'Konsultasi', const ChatScreen()),
              ),
              _MotherHomeHero(
                asset: 'assets/images/carousel/ibu_pemeriksaan.webp',
                title: 'Jadwal pemeriksaan',
                subtitle: 'Lihat jadwal kunjungan berikutnya.',
                actionLabel: 'Lihat jadwal',
                onTap: () => app.selectTab(2),
              ),
            ],
          ),
          FutureBuilder<Pregnancy?>(
            future: app.repository.pregnancyFor(user, user.id),
            builder: (_, snapshot) => _MotherPregnancySummary(
              pregnancy: snapshot.data,
              loading: snapshot.connectionState == ConnectionState.waiting,
            ),
          ),
          const SizedBox(height: 34),
        ],
      ),
    );
  }
}

class _MotherHomeHeader extends StatelessWidget {
  const _MotherHomeHeader({
    required this.name,
    required this.village,
    required this.onServices,
    required this.onNotifications,
    required this.onChat,
  });

  final String name;
  final String village;
  final VoidCallback onServices;
  final VoidCallback onNotifications;
  final VoidCallback onChat;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(18, 20, 8, 19),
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
                  fontSize: 24,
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
        _MotherHeaderAction(
          icon: 'grid_view_rounded',
          tooltip: 'Pusat layanan',
          onPressed: onServices,
        ),
        _MotherHeaderAction(
          icon: 'notifications_none_rounded',
          tooltip: 'Notifikasi',
          badge: true,
          onPressed: onNotifications,
        ),
        _MotherHeaderAction(
          icon: 'chat_bubble_outline_rounded',
          tooltip: 'Konsultasi',
          onPressed: onChat,
        ),
      ],
    ),
  );
}

class _MotherHeaderAction extends StatelessWidget {
  const _MotherHeaderAction({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.badge = false,
  });

  final String icon;
  final String tooltip;
  final VoidCallback onPressed;
  final bool badge;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    icon: Stack(
      clipBehavior: Clip.none,
      children: [
        AppSvgIcon(icon, size: 28, semanticLabel: tooltip),
        if (badge)
          const Positioned(
            right: -3,
            top: -4,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Color(0xFFF05288),
                shape: BoxShape.circle,
              ),
              child: SizedBox(width: 9, height: 9),
            ),
          ),
      ],
    ),
  );
}

class _MotherHomeTabs extends StatelessWidget {
  const _MotherHomeTabs({required this.onSelected});

  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) => Container(
    height: 58,
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: AppColors.border)),
    ),
    child: Row(
      children: [
        _MotherHomeTab(label: 'Kehamilan', selected: true, onTap: () {}),
        _MotherHomeTab(label: 'Pemeriksaan', onTap: () => onSelected(1)),
        _MotherHomeTab(label: 'Janji Temu', onTap: () => onSelected(2)),
      ],
    ),
  );
}

class _MotherHomeTab extends StatelessWidget {
  const _MotherHomeTab({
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

class _MotherHomeHero {
  const _MotherHomeHero({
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

class _MotherHomeCarousel extends StatefulWidget {
  const _MotherHomeCarousel({required this.items});

  final List<_MotherHomeHero> items;

  @override
  State<_MotherHomeCarousel> createState() => _MotherHomeCarouselState();
}

class _MotherHomeCarouselState extends State<_MotherHomeCarousel> {
  late final PageController _controller;
  Timer? _timer;
  int _page = 1;

  @override
  void initState() {
    super.initState();
    _controller = PageController(initialPage: _page);
    if (widget.items.length > 1) {
      _timer = Timer.periodic(const Duration(seconds: 6), (_) {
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
                            Color(0xED654BD9),
                            Color(0xB3654BD9),
                            Color(0x14FFFFFF),
                          ],
                          stops: [0, .5, 1],
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(25, 28, 145, 24),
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
      const SizedBox(height: 13),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(widget.items.length, (index) {
          final selected = index == _page;
          return AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            width: selected ? 18 : 8,
            height: 8,
            margin: const EdgeInsets.symmetric(horizontal: 5),
            decoration: BoxDecoration(
              color: selected ? AppColors.primary : const Color(0xFFDCD5F8),
              borderRadius: BorderRadius.circular(8),
            ),
          );
        }),
      ),
    ],
  );
}

class _MotherPregnancySummary extends StatelessWidget {
  const _MotherPregnancySummary({
    required this.pregnancy,
    required this.loading,
  });

  final Pregnancy? pregnancy;
  final bool loading;

  Color get riskColor {
    final risk = pregnancy?.riskLevel.toLowerCase() ?? '';
    if (risk.contains('tinggi')) return AppColors.error;
    if (risk.contains('sedang')) return AppColors.warning;
    return AppColors.success;
  }

  @override
  Widget build(BuildContext context) {
    final weeks = pregnancy?.gestationalWeeks ?? 0;
    final progress = (weeks / 40).clamp(0.0, 1.0);
    final status = pregnancy?.status.toUpperCase() ?? 'BELUM ADA';

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 30, 20, 16),
      child: Column(
        children: [
          Row(
            children: [
              const SizedBox(
                width: 48,
                height: 48,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    AppSvgIcon(
                      'favorite_outline_rounded',
                      size: 46,
                      semanticLabel: 'Kehamilan saya',
                    ),
                    AppSvgIcon('pregnant_woman_rounded', size: 24),
                  ],
                ),
              ),
              const SizedBox(width: 13),
              const Expanded(
                child: Text(
                  'Kehamilan Saya',
                  style: TextStyle(
                    color: Color(0xFF080B2C),
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: status == 'AKTIF'
                      ? const Color(0xFFE6F4EA)
                      : AppColors.lavenderSurface,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  loading ? '...' : status,
                  style: TextStyle(
                    color: status == 'AKTIF'
                        ? AppColors.success
                        : AppColors.textSecondary,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 30),
          SizedBox(
            height: 74,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _MotherPregnancyInfo(
                  label: 'HPL',
                  value: pregnancy == null
                      ? 'Belum diatur'
                      : _date.format(pregnancy!.dueDate),
                ),
                const VerticalDivider(
                  width: 20,
                  color: AppColors.border,
                  thickness: 1,
                ),
                _MotherPregnancyInfo(
                  label: 'Usia kehamilan',
                  value: pregnancy == null ? '—' : '$weeks minggu',
                ),
                const VerticalDivider(
                  width: 20,
                  color: AppColors.border,
                  thickness: 1,
                ),
                _MotherPregnancyInfo(
                  label: 'Tingkat risiko',
                  value: pregnancy?.riskLevel ?? 'Belum dinilai',
                  markerColor: pregnancy == null ? null : riskColor,
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          LayoutBuilder(
            builder: (_, constraints) {
              const dotSize = 12.0;
              final dotLeft =
                  (constraints.maxWidth - dotSize) * progress.toDouble();
              return SizedBox(
                height: 16,
                child: Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    Container(
                      height: 3,
                      decoration: BoxDecoration(
                        color: const Color(0xFFE2DDF5),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    FractionallySizedBox(
                      widthFactor: progress.toDouble(),
                      child: Container(
                        height: 3,
                        decoration: BoxDecoration(
                          color: AppColors.primary,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                    Positioned(
                      left: dotLeft,
                      child: Container(
                        width: dotSize,
                        height: dotSize,
                        decoration: const BoxDecoration(
                          color: Color(0xFFF05288),
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _MotherPregnancyInfo extends StatelessWidget {
  const _MotherPregnancyInfo({
    required this.label,
    required this.value,
    this.markerColor,
  });

  final String label;
  final String value;
  final Color? markerColor;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Color(0xFF666579), fontSize: 13),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            if (markerColor != null) ...[
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: markerColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 7),
            ],
            Expanded(
              child: Text(
                value,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFF080B2C),
                  fontSize: 15.5,
                  height: 1.15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ],
    ),
  );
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
                    icon: 'monitor_heart_outlined',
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
                  icon: 'arrow_back_rounded',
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
          leading: const AppSvgIcon('calendar_month_rounded', size: 34),
          actions: [
            AppRoundedIconButton(
              icon: 'add_rounded',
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
                    icon: 'event_note_rounded',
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
                icon: 'schedule_rounded',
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
          leading: AppSvgIcon('menu_book_rounded', size: 34),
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
                            const AppSvgIcon('arrow_forward_rounded'),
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
              icon: 'arrow_back_rounded',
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
                icon: 'arrow_back_rounded',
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
                              child: AppSvgIcon(
                                n.isRead
                                    ? 'notifications_none'
                                    : 'notifications_active_outlined',
                                opacity: n.isRead ? .56 : 1,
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
              icon: 'chat_bubble_outline_rounded',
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
                        icon: 'arrow_back_rounded',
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
                        icon: const AppSvgIcon('search_rounded'),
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
                        prefixIcon: AppSvgIcon('search_rounded'),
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
                      AppSvgIcon('info_outline_rounded', size: 18),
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
                                icon: const AppSvgIcon('history_rounded'),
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
                        icon: 'send_rounded',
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
  Widget build(BuildContext context) => ProfileSettingsBody(
    title: 'Profil Ibu',
    roleLabel: 'Ibu Hamil',
    onLogout: () => _confirmLogout(context),
  );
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
