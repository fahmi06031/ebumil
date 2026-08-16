import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../app/design_system/app_colors.dart';
import '../../app/design_system/app_radius.dart';
import '../../app/design_system/app_shadows.dart';
import '../../state/app_state.dart';
import '../components/app_components.dart';
import 'admin_screens.dart';
import 'midwife_screens.dart';
import 'mother_screens.dart';

class RoleShell extends StatelessWidget {
  const RoleShell({super.key});
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final role = app.currentUser!.role;
    final shell = role == 'ADMIN'
        ? const AdminShell()
        : role == 'BIDAN'
        ? const MidwifeShell()
        : const MotherShell();
    return Column(
      children: [
        if (app.offlineValidatedSession) const _OfflineSessionBanner(),
        Expanded(child: shell),
      ],
    );
  }
}

class _OfflineSessionBanner extends StatelessWidget {
  const _OfflineSessionBanner();

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    label: 'Mode offline aktif',
    child: Material(
      color: AppColors.lavenderSurface,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const AppSvgIcon(
                'cloud_off_rounded',
                size: 18,
                semanticLabel: 'Mode offline',
                colorFilter: ColorFilter.mode(
                  AppColors.primaryDark,
                  BlendMode.srcIn,
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  'Offline · perubahan akan dikirim saat koneksi tersedia.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.primaryDark,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class MobileRoleShell extends StatelessWidget {
  const MobileRoleShell({
    super.key,
    required this.pages,
    required this.items,
    this.flatNavigation = false,
  });
  final List<Widget> pages;
  final List<NavigationDestination> items;
  final bool flatNavigation;
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return Scaffold(
      backgroundColor: AppColors.softBlue,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (_, c) {
            final framed = c.maxWidth > 600;
            return Center(
              child: Container(
                clipBehavior: Clip.antiAlias,
                constraints: const BoxConstraints(maxWidth: 520),
                decoration: BoxDecoration(
                  color: flatNavigation ? Colors.white : AppColors.background,
                  borderRadius: framed
                      ? BorderRadius.circular(AppRadius.extraLarge)
                      : BorderRadius.zero,
                  boxShadow: framed ? AppShadows.shell : null,
                ),
                child: Scaffold(
                  backgroundColor: flatNavigation
                      ? Colors.white
                      : AppColors.background,
                  body: IndexedStack(
                    index: app.selectedTab.clamp(0, pages.length - 1),
                    children: pages,
                  ),
                  bottomNavigationBar: flatNavigation
                      ? _FlatRoleNavigation(
                          selectedIndex: app.selectedTab.clamp(
                            0,
                            items.length - 1,
                          ),
                          onChanged: app.selectTab,
                          destinations: items,
                        )
                      : Padding(
                          padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                          child: AppBottomNavigation(
                            selectedIndex: app.selectedTab.clamp(
                              0,
                              items.length - 1,
                            ),
                            onChanged: app.selectTab,
                            destinations: items,
                          ),
                        ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _FlatRoleNavigation extends StatelessWidget {
  const _FlatRoleNavigation({
    required this.selectedIndex,
    required this.onChanged,
    required this.destinations,
  });

  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final List<NavigationDestination> destinations;

  @override
  Widget build(BuildContext context) => Container(
    height: 78,
    decoration: const BoxDecoration(
      color: Colors.white,
      border: Border(top: BorderSide(color: AppColors.border)),
    ),
    child: Row(
      children: List.generate(destinations.length, (index) {
        final destination = destinations[index];
        final selected = index == selectedIndex;
        return Expanded(
          child: Semantics(
            button: true,
            selected: selected,
            label: destination.label,
            child: InkWell(
              onTap: () => onChanged(index),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    height: 30,
                    child: selected
                        ? (destination.selectedIcon ?? destination.icon)
                        : destination.icon,
                  ),
                  const SizedBox(height: 5),
                  Text(
                    destination.label,
                    maxLines: 1,
                    style: TextStyle(
                      color: selected
                          ? AppColors.primaryDark
                          : const Color(0xFF74738F),
                      fontSize: 12.5,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }),
    ),
  );
}
