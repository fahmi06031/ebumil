import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import '../../app/design_system/app_colors.dart';
import '../../app/design_system/app_radius.dart';
import '../../app/design_system/app_shadows.dart';
import '../../app/design_system/app_spacing.dart';
import '../../app/design_system/app_typography.dart';
import 'app_svg_icon.dart';

export 'app_svg_icon.dart';

class AppSoftGradientScaffold extends StatelessWidget {
  const AppSoftGradientScaffold({
    super.key,
    required this.child,
    this.bottomNavigationBar,
    this.maxWidth = 520,
  });
  final Widget child;
  final Widget? bottomNavigationBar;
  final double maxWidth;
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.softBlue,
    body: SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final desktopShell = constraints.maxWidth > maxWidth + 80;
          return Center(
            child: Container(
              constraints: BoxConstraints(maxWidth: maxWidth),
              width: double.infinity,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    AppColors.softBlue,
                    AppColors.lavenderBackground,
                    AppColors.background,
                  ],
                  stops: [0, .28, .72],
                ),
                boxShadow: desktopShell ? AppShadows.shell : null,
              ),
              child: child,
            ),
          );
        },
      ),
    ),
    bottomNavigationBar: bottomNavigationBar,
  );
}

class AppSurfaceCard extends StatelessWidget {
  const AppSurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.md),
    this.color,
    this.onTap,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: color ?? AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.large),
      boxShadow: AppShadows.soft,
      border: Border.all(color: AppColors.border.withValues(alpha: .65)),
    ),
    child: Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(AppRadius.large),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.large),
        child: Padding(padding: padding, child: child),
      ),
    ),
  );
}

class AppCarouselItem {
  const AppCarouselItem({
    required this.asset,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onTap,
  });

  final String asset;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onTap;
}

class AppRoleCarousel extends StatefulWidget {
  const AppRoleCarousel({super.key, required this.items});

  final List<AppCarouselItem> items;

  @override
  State<AppRoleCarousel> createState() => _AppRoleCarouselState();
}

class _AppRoleCarouselState extends State<AppRoleCarousel> {
  late final PageController _controller;
  Timer? _timer;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _controller = PageController();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || widget.items.length < 2) return;
      final next = (_index + 1) % widget.items.length;
      _controller.animateToPage(
        next,
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) return const SizedBox.shrink();
    return Semantics(
      label: 'Informasi layanan',
      child: Column(
        children: [
          SizedBox(
            height: 194,
            child: PageView.builder(
              controller: _controller,
              itemCount: widget.items.length,
              onPageChanged: (value) => setState(() => _index = value),
              itemBuilder: (context, index) {
                final item = widget.items[index];
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.large),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.asset(
                          item.asset,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Container(
                            color: AppColors.lavenderSurface,
                            alignment: Alignment.center,
                            child: const AppSvgIcon(
                              'image_not_supported_outlined',
                              size: 32,
                              semanticLabel: 'Gambar tidak tersedia',
                            ),
                          ),
                        ),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.centerLeft,
                              end: Alignment.centerRight,
                              colors: [
                                AppColors.primaryDark.withValues(alpha: .82),
                                AppColors.primaryDark.withValues(alpha: .28),
                                Colors.transparent,
                              ],
                              stops: const [0, .48, 1],
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(18, 18, 22, 16),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 235),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    item.title,
                                    style: AppTypography.cardTitle.copyWith(
                                      color: Colors.white,
                                      fontSize: 19,
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  Text(
                                    item.subtitle,
                                    style: AppTypography.caption.copyWith(
                                      color: Colors.white.withValues(alpha: .9),
                                    ),
                                  ),
                                  if (item.actionLabel != null &&
                                      item.onTap != null) ...[
                                    const SizedBox(height: 11),
                                    SizedBox(
                                      height: 32,
                                      child: OutlinedButton(
                                        onPressed: item.onTap,
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: Colors.white,
                                          side: BorderSide(
                                            color: Colors.white.withValues(
                                              alpha: .7,
                                            ),
                                          ),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 13,
                                          ),
                                          textStyle: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                          ),
                                          shape: const StadiumBorder(),
                                        ),
                                        child: Text(item.actionLabel!),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(widget.items.length, (index) {
              final selected = index == _index;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: selected ? 18 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: selected ? AppColors.primary : AppColors.border,
                  borderRadius: BorderRadius.circular(99),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }
}

class AppPillButton extends StatelessWidget {
  const AppPillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.expand = true,
    this.secondary = false,
    this.loading = false,
  });
  final String label;
  final VoidCallback? onPressed;
  final String? icon;
  final bool expand;
  final bool secondary;
  final bool loading;
  @override
  Widget build(BuildContext context) {
    final button = SizedBox(
      height: 54,
      child: FilledButton.icon(
        onPressed: loading ? null : onPressed,
        icon: loading
            ? SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2.4,
                  color: secondary ? AppColors.primaryDark : Colors.white,
                ),
              )
            : icon == null
            ? const SizedBox.shrink()
            : AppSvgIcon(icon!, size: 20, semanticLabel: label),
        label: Text(label),
        style: FilledButton.styleFrom(
          elevation: 0,
          backgroundColor: secondary
              ? AppColors.lavenderSurface
              : AppColors.primary,
          foregroundColor: secondary ? AppColors.primaryDark : Colors.white,
          textStyle: AppTypography.button,
          shape: const StadiumBorder(),
        ),
      ),
    );
    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}

class AppInlineError extends StatelessWidget {
  const AppInlineError({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    label: 'Terjadi kesalahan: $message',
    child: Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.error.withValues(alpha: .24)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AppSvgIcon(
            'error_outline_rounded',
            size: 20,
            semanticLabel: 'Kesalahan',
            colorFilter: ColorFilter.mode(AppColors.error, BlendMode.srcIn),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: AppTypography.caption.copyWith(color: AppColors.error),
            ),
          ),
        ],
      ),
    ),
  );
}

class AppRoundedIconButton extends StatelessWidget {
  const AppRoundedIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.badge = false,
  });
  final String icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool badge;
  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      Material(
        color: Colors.white,
        shape: const CircleBorder(),
        child: IconButton(
          onPressed: onPressed,
          tooltip: tooltip,
          constraints: const BoxConstraints.tightFor(width: 52, height: 52),
          icon: AppSvgIcon(icon, semanticLabel: tooltip),
        ),
      ),
      if (badge)
        const Positioned(
          right: 4,
          top: 3,
          child: CircleAvatar(radius: 5, backgroundColor: AppColors.primary),
        ),
    ],
  );
}

class AppInitialAvatar extends StatelessWidget {
  const AppInitialAvatar({
    super.key,
    required this.name,
    this.size = 52,
    this.large = false,
    this.imageBytes,
  });
  final String name;
  final double size;
  final bool large;
  final Uint8List? imageBytes;
  String get initials {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    return (parts.first[0] + (parts.length > 1 ? parts.last[0] : ''))
        .toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final fallback = Center(
      child: Text(
        initials,
        style: TextStyle(
          color: Colors.white,
          fontSize: large ? 30 : 17,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
    return Semantics(
      image: imageBytes != null,
      label: imageBytes == null ? 'Inisial $name' : 'Foto profil $name',
      child: Container(
        width: size,
        height: size,
        clipBehavior: Clip.antiAlias,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            colors: [AppColors.primaryLight, AppColors.primaryDark],
          ),
        ),
        child: imageBytes == null
            ? fallback
            : Image.memory(
                imageBytes!,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => fallback,
              ),
      ),
    );
  }
}

class AppSectionHeader extends StatelessWidget {
  const AppSectionHeader({
    super.key,
    required this.title,
    this.action,
    this.onAction,
  });
  final String title;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: Text(title, style: AppTypography.sectionTitle)),
      if (action != null) TextButton(onPressed: onAction, child: Text(action!)),
    ],
  );
}

class AppStatusBadge extends StatelessWidget {
  const AppStatusBadge({super.key, required this.label});
  final String label;
  @override
  Widget build(BuildContext context) {
    final lower = label.toLowerCase();
    final color = lower.contains('tolak') || lower.contains('tinggi')
        ? AppColors.error
        : lower.contains('tunggu') || lower.contains('sedang')
        ? AppColors.warning
        : lower.contains('setuju') ||
              lower.contains('selesai') ||
              lower.contains('rendah') ||
              lower.contains('aktif')
        ? AppColors.success
        : lower.contains('jadwal')
        ? AppColors.info
        : AppColors.textSecondary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class AppPillChip extends StatelessWidget {
  const AppPillChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final String? icon;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(AppRadius.pill),
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.symmetric(horizontal: 18),
      decoration: BoxDecoration(
        color: selected ? AppColors.primary : AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.small),
        border: Border.all(
          color: selected ? AppColors.primary : AppColors.border,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            AppSvgIcon(
              icon!,
              size: 18,
              semanticLabel: label,
              opacity: selected ? 1 : .62,
            ),
            const SizedBox(width: 8),
          ],
          Text(
            label,
            style: TextStyle(
              color: selected ? Colors.white : AppColors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    ),
  );
}

class AppEmptyState extends StatelessWidget {
  const AppEmptyState({super.key, required this.icon, required this.message});
  final String icon;
  final String message;
  @override
  Widget build(BuildContext context) => AppSurfaceCard(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 18),
      child: Column(
        children: [
          AppSvgIcon(icon, size: 38, semanticLabel: message),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center, style: AppTypography.body),
        ],
      ),
    ),
  );
}

class AppLoadingState extends StatelessWidget {
  const AppLoadingState({super.key, this.message = 'Memuat data...'});
  final String message;
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    label: message,
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          Text(message),
        ],
      ),
    ),
  );
}

class AppErrorState extends StatelessWidget {
  const AppErrorState({
    super.key,
    required this.message,
    required this.onRetry,
  });
  final String message;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    label: 'Terjadi kesalahan: $message',
    child: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: AppSurfaceCard(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const AppSvgIcon(
                'error_outline_rounded',
                size: 42,
                semanticLabel: 'Kesalahan',
                colorFilter: ColorFilter.mode(AppColors.error, BlendMode.srcIn),
              ),
              const SizedBox(height: 12),
              Text(message, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              AppPillButton(label: 'Coba Lagi', onPressed: onRetry),
            ],
          ),
        ),
      ),
    ),
  );
}

class AppPageHeader extends StatelessWidget {
  const AppPageHeader({
    super.key,
    required this.title,
    required this.subtitle,
    this.leading,
    this.actions = const [],
  });
  final String title;
  final String subtitle;
  final Widget? leading;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 18, 20, 22),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: 12)],
            const Spacer(),
            ...actions,
          ],
        ),
        const SizedBox(height: 24),
        Text(title, style: AppTypography.pageTitle),
        const SizedBox(height: 6),
        Text(subtitle, style: AppTypography.caption),
      ],
    ),
  );
}

class AppListTileCard extends StatelessWidget {
  const AppListTileCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.trailing,
    this.onTap,
  });
  final String icon;
  final String title;
  final String subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => AppSurfaceCard(
    onTap: onTap,
    padding: const EdgeInsets.all(14),
    child: Row(
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.lavenderSurface,
          ),
          child: AppSvgIcon(icon, semanticLabel: title),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: AppTypography.cardTitle),
              const SizedBox(height: 3),
              Text(
                subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.caption,
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        trailing ?? const AppSvgIcon('chevron_right_rounded', opacity: .72),
      ],
    ),
  );
}

class AppStatCard extends StatelessWidget {
  const AppStatCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });
  final String label;
  final String value;
  final String icon;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    width: 154,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(AppRadius.large),
      boxShadow: AppShadows.soft,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          backgroundColor: color.withValues(alpha: .12),
          foregroundColor: color,
          child: AppSvgIcon(icon, size: 20, semanticLabel: label),
        ),
        const SizedBox(height: 6),
        Text(
          value,
          style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Text(label, style: AppTypography.caption),
      ],
    ),
  );
}

class AppBottomNavigation extends StatelessWidget {
  const AppBottomNavigation({
    super.key,
    required this.selectedIndex,
    required this.onChanged,
    required this.destinations,
  });

  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final List<NavigationDestination> destinations;

  @override
  Widget build(BuildContext context) => Container(
    height: 76,
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(AppRadius.large),
      boxShadow: AppShadows.soft,
    ),
    child: Row(
      children: List.generate(destinations.length, (index) {
        final item = destinations[index];
        final selected = index == selectedIndex;
        return Expanded(
          child: Semantics(
            button: true,
            selected: selected,
            label: item.label,
            child: InkWell(
              borderRadius: BorderRadius.circular(AppRadius.medium),
              onTap: () => onChanged(index),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    width: 52,
                    height: 30,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: selected
                          ? AppColors.lavenderSurface
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: selected
                        ? (item.selectedIcon ?? item.icon)
                        : item.icon,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    item.label,
                    maxLines: 1,
                    overflow: TextOverflow.clip,
                    style: TextStyle(
                      fontSize: 10.5,
                      color: selected
                          ? AppColors.textPrimary
                          : AppColors.textSecondary,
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
