import 'dart:convert';

import 'package:flutter/material.dart' hide Notification;
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../app/design_system/app_colors.dart';
import '../../app/design_system/app_typography.dart';
import '../../data/app_database.dart';
import '../../data/app_repository.dart';
import '../../domain/repositories/sync_repository.dart';
import '../../services/secure_data_service.dart';
import '../../state/app_state.dart';
import '../components/app_components.dart';

final _advancedDate = DateFormat('dd MMM yyyy, HH:mm', 'id_ID');

class AdvancedServicesScreen extends StatelessWidget {
  const AdvancedServicesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final actor = context.watch<AppState>().currentUser!;
    final tiles = switch (actor.role) {
      'IBU_HAMIL' => [
        (
          'timeline_rounded',
          'Pendampingan ANC',
          'Timeline, jadwal, checklist, dan catatan suplemen',
          const AncAndCompanionScreen(),
        ),
        (
          'local_hospital_outlined',
          'Status Rujukan',
          'Lihat progres dan unduh ringkasan rujukan',
          const ReferralScreen(),
        ),
        (
          'event_available_rounded',
          'Kalender Janji',
          'Filter jadwal dan riwayat perubahan layanan',
          const AppointmentOperationsScreen(),
        ),
        (
          'privacy_tip_outlined',
          'Privasi & Data Saya',
          'Persetujuan, notifikasi, dan ekspor data akun',
          const PrivacyAndPreferencesScreen(),
        ),
      ],
      'BIDAN' => [
        (
          'calendar_view_month_rounded',
          'Manajemen ANC',
          'Buat jadwal dan tindak lanjuti kunjungan terlewat',
          const AncAndCompanionScreen(),
        ),
        (
          'local_hospital_rounded',
          'Rujukan',
          'Buat rujukan dan perbarui statusnya',
          const ReferralScreen(),
        ),
        (
          'event_note_rounded',
          'Antrean & Jadwal',
          'Kalender pelayanan dan pengelolaan status janji',
          const AppointmentOperationsScreen(),
        ),
        (
          'child_friendly_rounded',
          'Pascapersalinan',
          'Arsip kehamilan dan jadwal tindak lanjut nifas',
          const PostpartumScreen(),
        ),
        (
          'analytics_outlined',
          'Laporan',
          'Analitik SQLite aktual dan ekspor PDF/CSV',
          const ReportsScreen(),
        ),
        (
          'privacy_tip_outlined',
          'Privasi & Notifikasi',
          'Jam tenang dan permintaan ekspor data',
          const PrivacyAndPreferencesScreen(),
        ),
      ],
      _ => [
        (
          'analytics_rounded',
          'Laporan & Analitik',
          'Statistik ANC, janji, rujukan, risiko, dan aktivitas',
          const ReportsScreen(),
        ),
        (
          'storage_rounded',
          'Backup & Portabilitas',
          'Backup terenkripsi, restore, JSON, CSV, dan PDF',
          const DataManagementScreen(),
        ),
        (
          'calendar_view_month_rounded',
          'Statistik ANC',
          'Filter jadwal aktual tanpa mengubah data medis',
          const AncAndCompanionScreen(),
        ),
        (
          'local_hospital_outlined',
          'Laporan Rujukan',
          'Pantau status rujukan tanpa menentukan diagnosis',
          const ReferralScreen(),
        ),
        (
          'security_rounded',
          'Keamanan & Privasi',
          'Timeout sesi, notifikasi, dan ekspor akun',
          const PrivacyAndPreferencesScreen(),
        ),
      ],
    };
    return _AdvancedScaffold(
      title: 'Pusat Layanan',
      subtitle: 'Pilih layanan yang ingin Anda buka.',
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
        itemCount: tiles.length + 2,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (_, index) {
          if (index == 0) {
            return const _LocalIndicator();
          }
          if (index == 1) {
            return AppListTileCard(
              icon: 'sync_rounded',
              title: 'Sinkronisasi Antarperangkat',
              subtitle: 'Periksa status data dan perubahan terbaru',
              trailing: const AppSvgIcon('chevron_right_rounded'),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const SyncCenterScreen()),
              ),
            );
          }
          final tile = tiles[index - 2];
          return AppListTileCard(
            icon: tile.$1,
            title: tile.$2,
            subtitle: tile.$3,
            trailing: const AppSvgIcon('chevron_right_rounded'),
            onTap: () {
              context.read<AppState>().trackPage(tile.$2);
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => tile.$4),
              );
            },
          );
        },
      ),
    );
  }
}

class SyncCenterScreen extends StatelessWidget {
  const SyncCenterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return _AdvancedScaffold(
      title: 'Sinkronisasi',
      subtitle: 'Data lokal tetap dapat digunakan ketika jaringan terputus.',
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
        children: [
          const _LocalIndicator(),
          const SizedBox(height: 14),
          AppSurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Koneksi backend',
                  style: AppTypography.sectionTitle,
                ),
                const SizedBox(height: 12),
                _SyncInfo(label: 'Autentikasi', value: app.authProviderLabel),
                _SyncInfo(
                  label: 'Batas sesi online',
                  value: app.onlineSessionExpiresAt == null
                      ? 'Tidak ada sesi Supabase aktif'
                      : _advancedDate.format(app.onlineSessionExpiresAt!),
                ),
                _SyncInfo(
                  label: 'Transport sync',
                  value: app.online
                      ? 'Online dan terautentikasi'
                      : 'Offline / belum terautentikasi',
                ),
                _SyncInfo(label: 'Alamat', value: app.backendUrl),
                _SyncInfo(
                  label: 'Antrean lokal',
                  value: '${app.pendingSync} perubahan',
                ),
                _SyncInfo(
                  label: 'Konflik',
                  value: '${app.syncConflicts} menunggu penanganan',
                ),
                _SyncInfo(
                  label: 'Sinkronisasi terakhir',
                  value: app.lastSyncAt == null
                      ? 'Belum pada sesi ini'
                      : _advancedDate.format(app.lastSyncAt!),
                ),
                if (app.syncError != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    app.syncError!,
                    style: const TextStyle(color: AppColors.error),
                  ),
                ],
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: app.syncing ? null : () => app.synchronizeNow(),
                    icon: app.syncing
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const AppSvgIcon('sync_rounded'),
                    label: Text(
                      app.syncing ? 'Menyinkronkan...' : 'Sinkronkan Sekarang',
                    ),
                  ),
                ),
                if (app.syncConflicts > 0) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: app.syncing
                          ? null
                          : () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    const ConflictResolutionScreen(),
                              ),
                            ),
                      icon: const AppSvgIcon('merge_type_rounded'),
                      label: const Text('Tinjau Konflik Satu per Satu'),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          const AppSurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Cara kerja', style: AppTypography.sectionTitle),
                SizedBox(height: 8),
                Text(
                  'Perubahan disimpan dahulu di SQLite perangkat. Saat online, antrean dikirim ke server, perubahan perangkat lain ditarik, dan konflik versi dicatat tanpa menimpa data secara diam-diam.',
                  style: AppTypography.caption,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class ConflictResolutionScreen extends StatefulWidget {
  const ConflictResolutionScreen({super.key});

  @override
  State<ConflictResolutionScreen> createState() =>
      _ConflictResolutionScreenState();
}

class _ConflictResolutionScreenState extends State<ConflictResolutionScreen> {
  String? processing;

  String _pretty(String? raw) {
    if (raw == null) return 'Versi tidak tersedia';
    try {
      return const JsonEncoder.withIndent('  ').convert(jsonDecode(raw));
    } catch (_) {
      return raw;
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return _AdvancedScaffold(
      title: 'Penyelesaian Konflik',
      subtitle:
          'Bandingkan kedua versi. Data medis tidak pernah ditimpa otomatis.',
      child: FutureBuilder<List<SyncConflictItem>>(
        future: app.pendingConflictDetails(),
        builder: (_, snapshot) {
          if (!snapshot.hasData) return const AppLoadingState();
          final conflicts = snapshot.data!;
          if (conflicts.isEmpty) {
            return const Padding(
              padding: EdgeInsets.all(20),
              child: AppEmptyState(
                icon: 'check_circle_outline_rounded',
                message: 'Tidak ada konflik yang menunggu.',
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
            itemCount: conflicts.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (_, index) {
              final conflict = conflicts[index];
              final busy = processing == conflict.operationId;
              return AppSurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            conflict.entityType.toUpperCase(),
                            style: AppTypography.sectionTitle,
                          ),
                        ),
                        AppStatusBadge(
                          label: conflict.isMedical
                              ? 'MEDIS • MANUAL'
                              : 'MANUAL',
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Versi server: ${conflict.serverVersion ?? '-'} • ${_advancedDate.format(conflict.createdAt)}',
                      style: AppTypography.caption,
                    ),
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: const Text('Versi perangkat'),
                      children: [
                        SelectableText(_pretty(conflict.localPayload)),
                      ],
                    ),
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: const Text('Versi server'),
                      children: [
                        SelectableText(_pretty(conflict.serverPayload)),
                      ],
                    ),
                    if (conflict.isMedical)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 10),
                        child: Text(
                          'Untuk mempertahankan koreksi perangkat, terima versi server lalu buat revisi pemeriksaan baru dengan alasan.',
                          style: AppTypography.caption,
                        ),
                      ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton(
                          onPressed: busy
                              ? null
                              : () => _acceptServer(app, conflict),
                          child: const Text('Gunakan versi server'),
                        ),
                        if (!conflict.isMedical &&
                            conflict.entityType != 'user')
                          OutlinedButton(
                            onPressed: busy
                                ? null
                                : () => _retryLocal(app, conflict),
                            child: const Text('Kirim ulang versi perangkat'),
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
    );
  }

  Future<void> _acceptServer(AppState app, SyncConflictItem conflict) async {
    setState(() => processing = conflict.operationId);
    try {
      await app.acceptServerConflict(conflict.operationId);
    } finally {
      if (mounted) setState(() => processing = null);
    }
  }

  Future<void> _retryLocal(AppState app, SyncConflictItem conflict) async {
    setState(() => processing = conflict.operationId);
    try {
      await app.retryLocalConflict(conflict.operationId);
    } finally {
      if (mounted) setState(() => processing = null);
    }
  }
}

class _SyncInfo extends StatelessWidget {
  const _SyncInfo({required this.label, required this.value});
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 150, child: Text(label, style: AppTypography.caption)),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}

class AncAndCompanionScreen extends StatefulWidget {
  const AncAndCompanionScreen({super.key});

  @override
  State<AncAndCompanionScreen> createState() => _AncAndCompanionScreenState();
}

class _AncAndCompanionScreenState extends State<AncAndCompanionScreen> {
  String status = 'Semua';

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final actor = app.currentUser!;
    final repo = app.repository;
    return _AdvancedScaffold(
      title: actor.role == 'BIDAN' ? 'Manajemen ANC' : 'Pendampingan Kehamilan',
      subtitle: actor.role == 'ADMIN'
          ? 'Statistik jadwal berdasarkan data SQLite aktual.'
          : 'Jadwal dan tindak lanjut tanpa diagnosis otomatis.',
      action: actor.role == 'BIDAN'
          ? AppRoundedIconButton(
              icon: 'add_rounded',
              tooltip: 'Tambah jadwal ANC',
              onPressed: () => _addAnc(app),
            )
          : null,
      child: FutureBuilder<List<AncSchedule>>(
        future: repo.ancSchedulesFor(actor),
        builder: (_, snapshot) {
          if (!snapshot.hasData)
            return const AppLoadingState(message: 'Memuat jadwal ANC...');
          final filtered = snapshot.data!
              .where((item) => status == 'Semua' || item.status == status)
              .toList();
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
            children: [
              const _LocalIndicator(),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: status,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Filter status'),
                items: ['Semua', ...AppRepository.ancStatuses]
                    .map(
                      (value) =>
                          DropdownMenuItem(value: value, child: Text(value)),
                    )
                    .toList(),
                onChanged: (value) => setState(() => status = value!),
              ),
              const SizedBox(height: 18),
              if (filtered.isEmpty)
                const AppEmptyState(
                  icon: 'event_busy_outlined',
                  message:
                      'Belum ada jadwal ANC. Jadwal baru akan tampil di bagian ini.',
                )
              else
                ...filtered.map(
                  (item) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: AppSurfaceCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  item.label,
                                  style: AppTypography.cardTitle,
                                ),
                              ),
                              AppStatusBadge(label: item.status),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(_advancedDate.format(item.scheduledAt)),
                          if (item.notes?.isNotEmpty ?? false) ...[
                            const SizedBox(height: 6),
                            Text(item.notes!, style: AppTypography.caption),
                          ],
                          if (actor.role == 'BIDAN') ...[
                            const SizedBox(height: 12),
                            Align(
                              alignment: Alignment.centerRight,
                              child: Wrap(
                                spacing: 8,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  TextButton.icon(
                                    onPressed: () => _editAnc(app, item),
                                    icon: const AppSvgIcon(
                                      'edit_calendar_rounded',
                                    ),
                                    label: const Text('Ubah jadwal'),
                                  ),
                                  PopupMenuButton<String>(
                                    tooltip: 'Ubah status ANC',
                                    onSelected: (value) async {
                                      try {
                                        await repo.updateAncStatus(
                                          actor: actor,
                                          schedule: item,
                                          status: value,
                                        );
                                        if (!context.mounted) return;
                                        setState(() {});
                                        _showMessage(
                                          context,
                                          'Status ANC berhasil diperbarui.',
                                        );
                                      } catch (error) {
                                        if (context.mounted) {
                                          _showMessage(
                                            context,
                                            '$error',
                                            error: true,
                                          );
                                        }
                                      }
                                    },
                                    itemBuilder: (_) => AppRepository
                                        .ancStatuses
                                        .map(
                                          (value) => PopupMenuItem(
                                            value: value,
                                            child: Text(
                                              value.replaceAll('_', ' '),
                                            ),
                                          ),
                                        )
                                        .toList(),
                                    child: const Chip(
                                      label: Text('Perbarui status'),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              if (actor.role == 'IBU_HAMIL') ...[
                const SizedBox(height: 8),
                _MotherCompanionSections(actor: actor),
              ],
              if (actor.role == 'ADMIN') ...[
                const SizedBox(height: 12),
                AppSurfaceCard(
                  color: AppColors.lavenderSurface,
                  child: Text(
                    'Total ${snapshot.data!.length} jadwal • ${snapshot.data!.where((e) => e.status == 'TERLEWAT').length} terlewat • ${snapshot.data!.where((e) => e.status == 'SELESAI').length} selesai',
                    style: AppTypography.cardTitle,
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Future<void> _addAnc(AppState app) async {
    final mothers = await app.repository.mothersFor(app.currentUser!);
    if (!mounted || mothers.isEmpty) return;
    final result = await _showAncDialog(context, mothers);
    if (result == null || !mounted) return;
    try {
      await app.repository.addAncSchedule(
        actor: app.currentUser!,
        motherId: result.$1,
        scheduledAt: result.$2,
        label: result.$3,
        notes: result.$4,
      );
      if (mounted) setState(() {});
    } catch (error) {
      if (mounted) _showMessage(context, '$error', error: true);
    }
  }

  Future<void> _editAnc(AppState app, AncSchedule schedule) async {
    final result = await _showEditAncDialog(context, schedule);
    if (result == null || !mounted) return;
    try {
      await app.repository.updateAncSchedule(
        actor: app.currentUser!,
        schedule: schedule,
        scheduledAt: result.$1,
        label: result.$2,
        status: result.$1 == schedule.scheduledAt
            ? schedule.status
            : 'DIJADWALKAN_ULANG',
        notes: result.$3,
      );
      if (!mounted) return;
      setState(() {});
      _showMessage(context, 'Jadwal ANC berhasil diperbarui.');
    } catch (error) {
      if (mounted) _showMessage(context, '$error', error: true);
    }
  }
}

class _MotherCompanionSections extends StatefulWidget {
  const _MotherCompanionSections({required this.actor});

  final User actor;

  @override
  State<_MotherCompanionSections> createState() =>
      _MotherCompanionSectionsState();
}

class _MotherCompanionSectionsState extends State<_MotherCompanionSections> {
  @override
  Widget build(BuildContext context) {
    final repo = context.read<AppState>().repository;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const AppSectionHeader(title: 'Checklist Persiapan'),
        for (final category in const ['PEMERIKSAAN', 'PERSALINAN'])
          FutureBuilder<List<ChecklistItem>>(
            future: repo.checklistFor(widget.actor, category),
            builder: (_, snapshot) => AppSurfaceCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    category.replaceAll('_', ' '),
                    style: AppTypography.cardTitle,
                  ),
                  const SizedBox(height: 8),
                  for (final item in snapshot.data ?? <ChecklistItem>[])
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(item.label),
                      value: item.isCompleted,
                      onChanged: (value) async {
                        await repo.toggleChecklist(
                          widget.actor,
                          item,
                          value ?? false,
                        );
                        if (mounted) setState(() {});
                      },
                    ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 14),
        const AppSectionHeader(title: 'Catatan Suplemen'),
        FutureBuilder<List<SupplementLog>>(
          future: repo.supplementLogs(widget.actor),
          builder: (_, snapshot) => Column(
            children: [
              for (final item in snapshot.data ?? <SupplementLog>[])
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: AppListTileCard(
                    icon: 'medication_outlined',
                    title: item.supplementName,
                    subtitle: _advancedDate.format(item.consumedAt),
                  ),
                ),
              AppPillButton(
                label: 'Tambah Catatan Pengguna',
                icon: 'add_rounded',
                secondary: true,
                onPressed: () async {
                  final name = await _showTextDialog(
                    context,
                    title: 'Catat konsumsi suplemen',
                    label: 'Nama sesuai catatan pengguna',
                    warning:
                        'Fitur ini hanya mencatat konsumsi dan bukan rekomendasi obat.',
                  );
                  if (name == null || !mounted) return;
                  await repo.addSupplementLog(
                    actor: widget.actor,
                    name: name,
                    consumedAt: DateTime.now(),
                  );
                  if (mounted) setState(() {});
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        AppSurfaceCard(
          color: AppColors.softPink,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Informasi tanda bahaya',
                style: AppTypography.cardTitle,
              ),
              const SizedBox(height: 6),
              const Text(
                'Informasi ini bersifat edukatif. Jika mengalami perdarahan, nyeri hebat, sesak, kejang, atau kondisi gawat lainnya, segera hubungi bidan atau layanan kesehatan.',
                style: AppTypography.caption,
              ),
              const SizedBox(height: 12),
              AppPillButton(
                label: 'Lihat Kontak Layanan',
                icon: 'call_outlined',
                secondary: true,
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => const AlertDialog(
                    title: Text('Kontak layanan'),
                    content: Text(
                      'Untuk keadaan darurat hubungi 119 atau fasilitas kesehatan terdekat. Chat aplikasi bukan layanan darurat.',
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class ReferralScreen extends StatefulWidget {
  const ReferralScreen({super.key});

  @override
  State<ReferralScreen> createState() => _ReferralScreenState();
}

class _ReferralScreenState extends State<ReferralScreen> {
  String status = 'Semua';

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final actor = app.currentUser!;
    return _AdvancedScaffold(
      title: actor.role == 'BIDAN' ? 'Kelola Rujukan' : 'Status Rujukan',
      subtitle:
          'Prioritas dan alasan berasal dari input bidan, bukan keputusan otomatis.',
      action: actor.role == 'BIDAN'
          ? AppRoundedIconButton(
              icon: 'add_rounded',
              tooltip: 'Buat rujukan',
              onPressed: () => _createReferral(app),
            )
          : null,
      child: FutureBuilder<List<Referral>>(
        future: app.repository.referralsFor(actor),
        builder: (_, snapshot) {
          if (!snapshot.hasData)
            return const AppLoadingState(message: 'Memuat rujukan...');
          final items = snapshot.data!
              .where((item) => status == 'Semua' || item.status == status)
              .toList();
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
            children: [
              DropdownButtonFormField<String>(
                initialValue: status,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Filter status rujukan',
                ),
                items: ['Semua', ...AppRepository.referralStatuses]
                    .map(
                      (value) =>
                          DropdownMenuItem(value: value, child: Text(value)),
                    )
                    .toList(),
                onChanged: (value) => setState(() => status = value!),
              ),
              const SizedBox(height: 16),
              if (items.isEmpty)
                const AppEmptyState(
                  icon: 'local_hospital_outlined',
                  message:
                      'Belum ada rujukan. Riwayat rujukan akan tampil di sini.',
                )
              else
                ...items.map((item) {
                  final actions = AppRepository.referralActionsFor(item.status);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: AppSurfaceCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  item.destinationFacility,
                                  style: AppTypography.cardTitle,
                                ),
                              ),
                              AppStatusBadge(label: item.status),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Tanggal: ${_advancedDate.format(item.referredAt)}',
                          ),
                          Text('Prioritas pilihan bidan: ${item.priority}'),
                          const SizedBox(height: 6),
                          Text(item.reason, style: AppTypography.caption),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            children: [
                              TextButton.icon(
                                onPressed: () async {
                                  await SecureDataService(
                                    app.repository,
                                  ).exportReferralPdf(actor, item);
                                  if (!context.mounted) return;
                                  _showMessage(context, 'PDF rujukan dibuat.');
                                },
                                icon: const AppSvgIcon(
                                  'picture_as_pdf_outlined',
                                ),
                                label: const Text('PDF'),
                              ),
                              if (actor.role == 'BIDAN' &&
                                  item.status == 'DRAFT')
                                TextButton.icon(
                                  onPressed: () => _editReferral(app, item),
                                  icon: const AppSvgIcon('edit_note_rounded'),
                                  label: const Text('Ubah draft'),
                                ),
                              if (actor.role == 'BIDAN' && actions.isNotEmpty)
                                PopupMenuButton<String>(
                                  tooltip: 'Perbarui status rujukan',
                                  onSelected: (value) =>
                                      _changeReferralStatus(app, item, value),
                                  itemBuilder: (_) => actions
                                      .map(
                                        (value) => PopupMenuItem(
                                          value: value,
                                          child: Text(
                                            value.replaceAll('_', ' '),
                                          ),
                                        ),
                                      )
                                      .toList(),
                                  child: const Chip(label: Text('Ubah status')),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                }),
            ],
          );
        },
      ),
    );
  }

  Future<void> _createReferral(AppState app) async {
    final mothers = await app.repository.mothersFor(app.currentUser!);
    if (!mounted || mothers.isEmpty) return;
    final data = await _showReferralDialog(context, mothers);
    if (data == null || !mounted) return;
    try {
      await app.repository.addReferral(
        actor: app.currentUser!,
        motherId: data.$1,
        facility: data.$2,
        reason: data.$3,
        priority: data.$4,
        notes: data.$5,
      );
      if (!mounted) return;
      setState(() {});
      _showMessage(context, 'Draft rujukan berhasil dibuat.');
    } catch (error) {
      if (mounted) _showMessage(context, '$error', error: true);
    }
  }

  Future<void> _editReferral(AppState app, Referral referral) async {
    final data = await _showEditReferralDialog(context, referral);
    if (data == null || !mounted) return;
    try {
      await app.repository.updateReferralDraft(
        actor: app.currentUser!,
        referral: referral,
        facility: data.$1,
        reason: data.$2,
        priority: data.$3,
        notes: data.$4,
      );
      if (!mounted) return;
      setState(() {});
      _showMessage(context, 'Draft rujukan berhasil diperbarui.');
    } catch (error) {
      if (mounted) _showMessage(context, '$error', error: true);
    }
  }

  Future<void> _changeReferralStatus(
    AppState app,
    Referral referral,
    String status,
  ) async {
    String? notes;
    if (status == 'DIBATALKAN') {
      notes = await _showTextDialog(
        context,
        title: 'Batalkan rujukan',
        label: 'Alasan pembatalan wajib',
      );
      if (notes == null || !mounted) return;
    }
    try {
      await app.repository.updateReferralStatus(
        actor: app.currentUser!,
        referral: referral,
        status: status,
        notes: notes,
      );
      if (!mounted) return;
      setState(() {});
      _showMessage(context, 'Status rujukan berhasil diperbarui.');
    } catch (error) {
      if (mounted) _showMessage(context, '$error', error: true);
    }
  }
}

class AppointmentOperationsScreen extends StatefulWidget {
  const AppointmentOperationsScreen({super.key});

  @override
  State<AppointmentOperationsScreen> createState() =>
      _AppointmentOperationsScreenState();
}

class _AppointmentOperationsScreenState
    extends State<AppointmentOperationsScreen> {
  String status = 'Semua';

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final actor = app.currentUser!;
    return _AdvancedScaffold(
      title: actor.role == 'BIDAN'
          ? 'Antrean & Kalender'
          : 'Kalender Janji Temu',
      subtitle: 'Slot 30 menit divalidasi di dalam transaksi database.',
      child: FutureBuilder<List<Appointment>>(
        future: app.repository.appointmentsFor(actor),
        builder: (_, snapshot) {
          if (!snapshot.hasData) return const AppLoadingState();
          final items = snapshot.data!
              .where((item) => status == 'Semua' || item.status == status)
              .toList();
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
            children: [
              DropdownButtonFormField<String>(
                initialValue: status,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Filter status'),
                items: ['Semua', ...AppRepository.appointmentStatuses]
                    .map(
                      (value) =>
                          DropdownMenuItem(value: value, child: Text(value)),
                    )
                    .toList(),
                onChanged: (value) => setState(() => status = value!),
              ),
              const SizedBox(height: 16),
              if (items.isEmpty)
                const AppEmptyState(
                  icon: 'event_busy_rounded',
                  message:
                      'Tidak ada jadwal. Ubah filter untuk melihat jadwal lainnya.',
                )
              else
                ...items.indexed.map((entry) {
                  final actions = AppRepository.appointmentActionsFor(
                    actor.role,
                    entry.$2.status,
                  );
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: AppListTileCard(
                      icon: 'calendar_month_rounded',
                      title: '${entry.$1 + 1}. ${entry.$2.purpose}',
                      subtitle:
                          '${_advancedDate.format(entry.$2.requestedAt)} • ${entry.$2.status}',
                      trailing: actions.isEmpty
                          ? const AppSvgIcon('lock_outline_rounded')
                          : PopupMenuButton<String>(
                              tooltip: 'Aksi janji temu',
                              onSelected: (value) =>
                                  _appointmentAction(app, entry.$2, value),
                              itemBuilder: (_) => [
                                if (actions.contains('APPROVED'))
                                  const PopupMenuItem(
                                    value: 'APPROVED',
                                    child: Text('Setujui'),
                                  ),
                                if (actions.contains('COMPLETED'))
                                  const PopupMenuItem(
                                    value: 'COMPLETED',
                                    child: Text('Selesaikan'),
                                  ),
                                if (actions.contains('RESCHEDULED'))
                                  const PopupMenuItem(
                                    value: 'RESCHEDULED',
                                    child: Text('Jadwalkan ulang'),
                                  ),
                                if (actions.contains('REJECTED'))
                                  const PopupMenuItem(
                                    value: 'REJECTED',
                                    child: Text('Tolak'),
                                  ),
                                if (actions.contains('CANCELLED'))
                                  const PopupMenuItem(
                                    value: 'CANCELLED',
                                    child: Text('Batalkan'),
                                  ),
                              ],
                            ),
                    ),
                  );
                }),
            ],
          );
        },
      ),
    );
  }

  Future<void> _appointmentAction(
    AppState app,
    Appointment item,
    String status,
  ) async {
    DateTime? rescheduled;
    String? reason;
    if (status == 'RESCHEDULED') {
      rescheduled = await _pickFutureDateTime(context);
      if (rescheduled == null) return;
    }
    if ({'CANCELLED', 'REJECTED'}.contains(status)) {
      if (!mounted) return;
      reason = await _showTextDialog(
        context,
        title: status == 'CANCELLED' ? 'Batalkan janji' : 'Tolak janji',
        label: 'Alasan wajib',
      );
      if (reason == null) return;
    }
    try {
      await app.repository.updateAppointment(
        actor: app.currentUser!,
        id: item.id,
        status: status,
        reason: reason,
        rescheduledAt: rescheduled,
      );
      if (!mounted) return;
      setState(() {});
      _showMessage(context, 'Janji temu berhasil diproses.');
    } catch (error) {
      if (mounted) _showMessage(context, '$error', error: true);
    }
  }
}

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final actor = app.currentUser!;
    final service = SecureDataService(app.repository);
    return _AdvancedScaffold(
      title: 'Laporan & Analitik',
      subtitle: 'Seluruh angka dihitung dari database SQLite aktif.',
      child: FutureBuilder<Map<String, Object>>(
        future: app.repository.reportSummary(actor),
        builder: (_, snapshot) {
          if (!snapshot.hasData)
            return const AppLoadingState(message: 'Menghitung laporan...');
          final report = snapshot.data!;
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: report.entries
                    .map(
                      (entry) => SizedBox(
                        width: MediaQuery.sizeOf(context).width > 700
                            ? 240
                            : 155,
                        child: AppStatCard(
                          label: _reportLabel(entry.key),
                          value: entry.value is Map
                              ? (entry.value as Map).values
                                    .fold<int>(
                                      0,
                                      (sum, value) => sum + value as int,
                                    )
                                    .toString()
                              : '${entry.value}',
                          icon: _reportIcon(entry.key),
                          color: AppColors.primary,
                        ),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 20),
              AppSurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Distribusi aktual',
                      style: AppTypography.cardTitle,
                    ),
                    const SizedBox(height: 12),
                    for (final entry in report.entries.where(
                      (entry) => entry.value is Map,
                    ))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _reportLabel(entry.key),
                              style: AppTypography.caption,
                            ),
                            const SizedBox(height: 4),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: (entry.value as Map).entries
                                  .map(
                                    (item) => Chip(
                                      label: Text('${item.key}: ${item.value}'),
                                    ),
                                  )
                                  .toList(),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  AppPillButton(
                    label: 'Ekspor CSV',
                    icon: 'table_view_outlined',
                    expand: false,
                    secondary: true,
                    onPressed: () async {
                      await service.exportReportCsv(actor);
                      if (!context.mounted) return;
                      _showMessage(context, 'Laporan CSV dibuat.');
                    },
                  ),
                  AppPillButton(
                    label: 'Ekspor PDF',
                    icon: 'picture_as_pdf_outlined',
                    expand: false,
                    onPressed: () async {
                      await service.exportReportPdf(actor);
                      if (!context.mounted) return;
                      _showMessage(context, 'Laporan PDF dibuat.');
                    },
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class DataManagementScreen extends StatefulWidget {
  const DataManagementScreen({super.key});

  @override
  State<DataManagementScreen> createState() => _DataManagementScreenState();
}

class _DataManagementScreenState extends State<DataManagementScreen> {
  final password = TextEditingController();
  bool busy = false;

  @override
  void dispose() {
    password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final actor = app.currentUser!;
    final service = SecureDataService(app.repository);
    return _AdvancedScaffold(
      title: 'Backup & Portabilitas',
      subtitle: 'Backup dilindungi PBKDF2 dan AES-256-GCM.',
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
        children: [
          AppSurfaceCard(
            color: AppColors.softPink,
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppSvgIcon(
                  'warning_amber_rounded',
                  semanticLabel: 'Peringatan',
                  colorFilter: ColorFilter.mode(
                    AppColors.warning,
                    BlendMode.srcIn,
                  ),
                ),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'File backup dan ekspor dapat mengandung data pribadi. Simpan hanya di lokasi tepercaya dan jangan membagikan kata sandinya.',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: password,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'Kata sandi backup (minimal 8 karakter)',
              prefixIcon: AppSvgIcon('lock_outline_rounded'),
            ),
          ),
          const SizedBox(height: 14),
          AppPillButton(
            label: busy ? 'Memproses...' : 'Buat Backup Terenkripsi',
            icon: 'backup_outlined',
            onPressed: busy
                ? null
                : () => _run(
                    () => service.createEncryptedBackup(actor, password.text),
                  ),
          ),
          const SizedBox(height: 10),
          AppPillButton(
            label: 'Restore Backup',
            icon: 'restore_rounded',
            secondary: true,
            onPressed: busy
                ? null
                : () async {
                    final confirmed = await _confirmRestore(context);
                    if (confirmed != true || !mounted) return;
                    await _run(
                      () => service.restoreFromPicker(actor, password.text),
                    );
                  },
          ),
          const SizedBox(height: 10),
          AppPillButton(
            label: 'Import Data Demo',
            icon: 'dataset_outlined',
            secondary: true,
            onPressed: busy
                ? null
                : () => _run(() => app.repository.importDemoData(actor)),
          ),
          if (kDebugMode) ...[
            const SizedBox(height: 10),
            AppPillButton(
              label: 'Reset Data Demo (Development)',
              icon: 'restart_alt_rounded',
              secondary: true,
              onPressed: busy
                  ? null
                  : () async {
                      final confirmed = await showDialog<bool>(
                        context: context,
                        builder: (dialogContext) => AlertDialog(
                          title: const Text('Reset Seluruh Data Demo?'),
                          content: const Text(
                            'Seluruh perubahan lokal akan dihapus dan seed demonstrasi dibuat ulang.',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () =>
                                  Navigator.pop(dialogContext, false),
                              child: const Text('Batal'),
                            ),
                            FilledButton(
                              onPressed: () =>
                                  Navigator.pop(dialogContext, true),
                              child: const Text('Reset'),
                            ),
                          ],
                        ),
                      );
                      if (confirmed == true) await _run(app.resetDemoData);
                    },
            ),
          ],
          const SizedBox(height: 20),
          const AppSectionHeader(title: 'Riwayat Backup'),
          FutureBuilder<List<BackupHistory>>(
            future: app.repository.backupHistory(actor),
            builder: (_, snapshot) {
              final items = snapshot.data ?? [];
              if (items.isEmpty) {
                return const AppEmptyState(
                  icon: 'history_rounded',
                  message:
                      'Belum ada riwayat. Aktivitas backup dan restore akan dicatat di sini.',
                );
              }
              return Column(
                children: items
                    .map(
                      (item) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: AppListTileCard(
                          icon: item.operation == 'BACKUP'
                              ? 'backup_outlined'
                              : 'restore_rounded',
                          title: '${item.operation} • ${item.status}',
                          subtitle: '${item.fileName} • ${item.sizeBytes} byte',
                        ),
                      ),
                    )
                    .toList(),
              );
            },
          ),
        ],
      ),
    );
  }

  Future<void> _run(Future<Object?> Function() action) async {
    setState(() => busy = true);
    try {
      await action();
      if (mounted)
        _showMessage(context, 'Operasi data selesai dan telah diaudit.');
    } catch (error) {
      if (mounted) _showMessage(context, '$error', error: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
}

class PrivacyAndPreferencesScreen extends StatefulWidget {
  const PrivacyAndPreferencesScreen({super.key});

  @override
  State<PrivacyAndPreferencesScreen> createState() =>
      _PrivacyAndPreferencesScreenState();
}

class _PrivacyAndPreferencesScreenState
    extends State<PrivacyAndPreferencesScreen> {
  bool appointments = true;
  bool checkups = true;
  bool chats = true;
  bool referrals = true;
  bool articles = true;
  bool loaded = false;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final actor = app.currentUser!;
    if (!loaded) {
      loaded = true;
      app.repository.notificationPreference(actor.id).then((value) {
        if (value != null && mounted) {
          setState(() {
            appointments = value.appointments;
            checkups = value.checkups;
            chats = value.chats;
            referrals = value.referrals;
            articles = value.articles;
          });
        }
      });
    }
    return _AdvancedScaffold(
      title: 'Keamanan & Privasi',
      subtitle: 'Kontrol pemrosesan data dan notifikasi lokal.',
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
        children: [
          AppSurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Persetujuan pemrosesan data',
                  style: AppTypography.cardTitle,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Data digunakan secara lokal untuk demonstrasi pelayanan SIP BUMIL. Database tidak disinkronkan antarperangkat dan tidak dikirim ke layanan eksternal.',
                  style: AppTypography.caption,
                ),
                const SizedBox(height: 8),
                Text(
                  actor.consentAcceptedAt == null
                      ? 'Persetujuan belum tercatat.'
                      : 'Persetujuan tercatat ${_advancedDate.format(actor.consentAcceptedAt!)}.',
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          AppSurfaceCard(
            child: Column(
              children: [
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Jenis notifikasi',
                    style: AppTypography.cardTitle,
                  ),
                ),
                SwitchListTile(
                  title: const Text('Janji temu'),
                  value: appointments,
                  onChanged: (value) => setState(() => appointments = value),
                ),
                SwitchListTile(
                  title: const Text('Pemeriksaan dan ANC'),
                  value: checkups,
                  onChanged: (value) => setState(() => checkups = value),
                ),
                SwitchListTile(
                  title: const Text('Chat'),
                  value: chats,
                  onChanged: (value) => setState(() => chats = value),
                ),
                SwitchListTile(
                  title: const Text('Rujukan'),
                  value: referrals,
                  onChanged: (value) => setState(() => referrals = value),
                ),
                SwitchListTile(
                  title: const Text('Artikel'),
                  value: articles,
                  onChanged: (value) => setState(() => articles = value),
                ),
                AppPillButton(
                  label: 'Simpan Pengaturan',
                  onPressed: () async {
                    await app.repository.updateNotificationPreference(
                      actor: actor,
                      appointments: appointments,
                      checkups: checkups,
                      chats: chats,
                      referrals: referrals,
                      articles: articles,
                      quietStart: '21:00',
                      quietEnd: '06:00',
                    );
                    if (!context.mounted) return;
                    _showMessage(context, 'Pengaturan disimpan.');
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          AppPillButton(
            label: 'Minta Ekspor Data Akun',
            icon: 'download_rounded',
            secondary: true,
            onPressed: () async {
              await SecureDataService(app.repository).exportAccountJson(actor);
              if (!context.mounted) return;
              _showMessage(context, 'Ekspor JSON dibuat.');
            },
          ),
          const SizedBox(height: 14),
          AppSurfaceCard(
            color: AppColors.lavenderSurface,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Sesi berakhir otomatis setelah ${app.sessionTimeoutMinutes} menit tanpa aktivitas. Lima percobaan login gagal memicu jeda keamanan sementara.',
                  style: AppTypography.caption,
                ),
                if (actor.role == 'ADMIN') ...[
                  const SizedBox(height: 10),
                  TextButton.icon(
                    onPressed: () async {
                      final value = await _showTextDialog(
                        context,
                        title: 'Timeout sesi',
                        label: 'Menit (5-240)',
                        minLength: 1,
                      );
                      final minutes = int.tryParse(value ?? '');
                      if (minutes == null) return;
                      await app.updateSessionTimeout(minutes);
                    },
                    icon: const AppSvgIcon('timer_outlined'),
                    label: const Text('Ubah Timeout Sesi'),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class PostpartumScreen extends StatefulWidget {
  const PostpartumScreen({super.key});

  @override
  State<PostpartumScreen> createState() => _PostpartumScreenState();
}

class _PostpartumScreenState extends State<PostpartumScreen> {
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final actor = app.currentUser!;
    return _AdvancedScaffold(
      title: 'Pascapersalinan',
      subtitle:
          'Penyelesaian kehamilan dan tindak lanjut hanya dicatat oleh bidan.',
      child: FutureBuilder<List<User>>(
        future: app.repository.mothersFor(actor),
        builder: (_, snapshot) {
          if (!snapshot.hasData) return const AppLoadingState();
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
            itemCount: snapshot.data!.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (_, index) {
              final mother = snapshot.data![index];
              return AppListTileCard(
                icon: 'pregnant_woman_rounded',
                title: mother.name,
                subtitle: 'Arsipkan kehamilan dengan hasil input bidan',
                trailing: const AppSvgIcon('chevron_right_rounded'),
                onTap: () => _complete(app, mother),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _complete(AppState app, User mother) async {
    final profile = await app.repository.pregnancyFor(
      app.currentUser!,
      mother.id,
    );
    if (profile == null || !mounted) {
      if (mounted)
        _showMessage(context, 'Tidak ada kehamilan aktif.', error: true);
      return;
    }
    final outcome = await _showTextDialog(
      context,
      title: 'Selesaikan kehamilan',
      label: 'Hasil persalinan menurut catatan bidan',
      warning: 'Data tidak dihitung atau didiagnosis otomatis.',
    );
    if (outcome == null || !mounted) return;
    final status = await _showTextDialog(
      context,
      title: 'Status ibu',
      label: 'Status setelah persalinan',
    );
    if (status == null || !mounted) return;
    await app.repository.completePregnancy(
      actor: app.currentUser!,
      profile: profile,
      deliveryOutcome: outcome,
      motherStatus: status,
      followUpAt: DateTime.now().add(const Duration(days: 7)),
    );
    if (mounted) {
      setState(() {});
      _showMessage(context, 'Kehamilan diarsipkan dan tindak lanjut dibuat.');
    }
  }
}

class _AdvancedScaffold extends StatelessWidget {
  const _AdvancedScaffold({
    required this.title,
    required this.subtitle,
    required this.child,
    this.action,
  });

  final String title;
  final String subtitle;
  final Widget child;
  final Widget? action;

  @override
  Widget build(BuildContext context) => AppSoftGradientScaffold(
    maxWidth: 1100,
    child: Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(
          children: [
            AppPageHeader(
              title: title,
              subtitle: subtitle,
              leading: AppRoundedIconButton(
                icon: 'arrow_back_rounded',
                tooltip: 'Kembali',
                onPressed: () => Navigator.pop(context),
              ),
              actions: action == null ? const [] : [action!],
            ),
            Expanded(child: child),
          ],
        ),
      ),
    ),
  );
}

class _LocalIndicator extends StatelessWidget {
  const _LocalIndicator();

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final hasOnlineSession = app.online || app.onlineAuthActive;
    return AppSurfaceCard(
      color: hasOnlineSession
          ? const Color(0xFFE8F7EF)
          : AppColors.lavenderSurface,
      child: Row(
        children: [
          AppSvgIcon(
            hasOnlineSession ? 'cloud_done_rounded' : 'offline_bolt_rounded',
            semanticLabel: hasOnlineSession ? 'Online' : 'Offline',
            colorFilter: ColorFilter.mode(
              hasOnlineSession ? AppColors.success : AppColors.primary,
              BlendMode.srcIn,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              app.online
                  ? 'Online • chat real-time dan sinkronisasi antarperangkat aktif'
                  : app.onlineAuthActive
                  ? 'Supabase Auth aktif • data lokal menunggu transport sinkronisasi'
                  : 'Offline • data aman di SQLite dan akan dikirim saat terhubung',
              style: AppTypography.caption,
            ),
          ),
        ],
      ),
    );
  }
}

Future<(int, DateTime, String, String?)?> _showAncDialog(
  BuildContext context,
  List<User> mothers,
) {
  var motherId = mothers.first.id;
  var time = DateTime.now().add(const Duration(days: 7));
  final label = TextEditingController(text: 'Kunjungan ANC');
  final notes = TextEditingController();
  return showDialog<(int, DateTime, String, String?)>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (_, setDialog) => AlertDialog(
        title: const Text('Tambah Jadwal ANC'),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int>(
                  initialValue: motherId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Ibu hamil'),
                  items: mothers
                      .map(
                        (mother) => DropdownMenuItem(
                          value: mother.id,
                          child: Text(mother.name),
                        ),
                      )
                      .toList(),
                  onChanged: (value) => motherId = value!,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: label,
                  decoration: const InputDecoration(labelText: 'Nama jadwal'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: notes,
                  decoration: const InputDecoration(
                    labelText: 'Catatan opsional',
                  ),
                ),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Tanggal dan waktu'),
                  subtitle: Text(_advancedDate.format(time)),
                  trailing: const AppSvgIcon('edit_calendar_rounded'),
                  onTap: () async {
                    final selected = await _pickFutureDateTime(dialogContext);
                    if (selected != null) setDialog(() => time = selected);
                  },
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, (
              motherId,
              time,
              label.text.trim(),
              notes.text.trim().isEmpty ? null : notes.text.trim(),
            )),
            child: const Text('Simpan'),
          ),
        ],
      ),
    ),
  );
}

Future<(DateTime, String, String?)?> _showEditAncDialog(
  BuildContext context,
  AncSchedule schedule,
) {
  var time = schedule.scheduledAt;
  final label = TextEditingController(text: schedule.label);
  final notes = TextEditingController(text: schedule.notes ?? '');
  final formKey = GlobalKey<FormState>();
  return showDialog<(DateTime, String, String?)>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (_, setDialog) => AlertDialog(
        title: const Text('Ubah Jadwal ANC'),
        content: SizedBox(
          width: 520,
          child: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: label,
                    decoration: const InputDecoration(labelText: 'Nama jadwal'),
                    validator: (value) => (value?.trim().length ?? 0) < 2
                        ? 'Nama jadwal minimal 2 karakter.'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: notes,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Catatan opsional',
                    ),
                  ),
                  const SizedBox(height: 12),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Tanggal dan waktu'),
                    subtitle: Text(_advancedDate.format(time)),
                    trailing: const AppSvgIcon('edit_calendar_rounded'),
                    onTap: () async {
                      final selected = await _pickFutureDateTime(
                        dialogContext,
                        initial: time,
                      );
                      if (selected != null) setDialog(() => time = selected);
                    },
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Perubahan tanggal akan menandai jadwal sebagai dijadwalkan ulang.',
                    style: AppTypography.caption,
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
                time,
                label.text.trim(),
                notes.text.trim().isEmpty ? null : notes.text.trim(),
              ));
            },
            child: const Text('Simpan Perubahan'),
          ),
        ],
      ),
    ),
  ).whenComplete(() {
    label.dispose();
    notes.dispose();
  });
}

Future<(int, String, String, String, String?)?> _showReferralDialog(
  BuildContext context,
  List<User> mothers,
) {
  var motherId = mothers.first.id;
  var priority = 'NORMAL';
  final facility = TextEditingController();
  final reason = TextEditingController();
  final notes = TextEditingController();
  return showDialog<(int, String, String, String, String?)>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (_, setDialog) => AlertDialog(
        title: const Text('Buat Rujukan'),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Alasan dan prioritas harus dipilih oleh bidan berdasarkan penilaian profesional.',
                  style: AppTypography.caption,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  initialValue: motherId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Ibu hamil'),
                  items: mothers
                      .map(
                        (mother) => DropdownMenuItem(
                          value: mother.id,
                          child: Text(mother.name),
                        ),
                      )
                      .toList(),
                  onChanged: (value) => motherId = value!,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: facility,
                  onChanged: (_) => setDialog(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Fasilitas tujuan',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: reason,
                  onChanged: (_) => setDialog(() {}),
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Alasan rujukan',
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: priority,
                  decoration: const InputDecoration(
                    labelText: 'Prioritas pilihan bidan',
                  ),
                  items: const ['NORMAL', 'SEGERA', 'DARURAT']
                      .map(
                        (value) =>
                            DropdownMenuItem(value: value, child: Text(value)),
                      )
                      .toList(),
                  onChanged: (value) => setDialog(() => priority = value!),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: notes,
                  decoration: const InputDecoration(
                    labelText: 'Catatan opsional',
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed:
                facility.text.trim().isEmpty || reason.text.trim().isEmpty
                ? null
                : () => Navigator.pop(dialogContext, (
                    motherId,
                    facility.text.trim(),
                    reason.text.trim(),
                    priority,
                    notes.text.trim().isEmpty ? null : notes.text.trim(),
                  )),
            child: const Text('Simpan Draft'),
          ),
        ],
      ),
    ),
  );
}

Future<(String, String, String, String?)?> _showEditReferralDialog(
  BuildContext context,
  Referral referral,
) {
  var priority = referral.priority;
  final facility = TextEditingController(text: referral.destinationFacility);
  final reason = TextEditingController(text: referral.reason);
  final notes = TextEditingController(text: referral.notes ?? '');
  final formKey = GlobalKey<FormState>();
  return showDialog<(String, String, String, String?)>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (_, setDialog) => AlertDialog(
        title: const Text('Ubah Draft Rujukan'),
        content: SizedBox(
          width: 520,
          child: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Alasan dan prioritas tetap merupakan keputusan profesional Bidan.',
                    style: AppTypography.caption,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: facility,
                    decoration: const InputDecoration(
                      labelText: 'Fasilitas tujuan',
                    ),
                    validator: (value) => (value?.trim().length ?? 0) < 3
                        ? 'Fasilitas tujuan minimal 3 karakter.'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: reason,
                    maxLines: 3,
                    decoration: const InputDecoration(labelText: 'Alasan'),
                    validator: (value) => (value?.trim().length ?? 0) < 3
                        ? 'Alasan minimal 3 karakter.'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: priority,
                    decoration: const InputDecoration(labelText: 'Prioritas'),
                    items: const [
                      DropdownMenuItem(value: 'NORMAL', child: Text('Normal')),
                      DropdownMenuItem(value: 'SEGERA', child: Text('Segera')),
                      DropdownMenuItem(
                        value: 'DARURAT',
                        child: Text('Darurat'),
                      ),
                    ],
                    onChanged: (value) => setDialog(() => priority = value!),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: notes,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Catatan opsional',
                    ),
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
                facility.text.trim(),
                reason.text.trim(),
                priority,
                notes.text.trim().isEmpty ? null : notes.text.trim(),
              ));
            },
            child: const Text('Simpan Draft'),
          ),
        ],
      ),
    ),
  ).whenComplete(() {
    facility.dispose();
    reason.dispose();
    notes.dispose();
  });
}

Future<DateTime?> _pickFutureDateTime(
  BuildContext context, {
  DateTime? initial,
}) async {
  final now = DateTime.now();
  final firstDate = DateTime(now.year, now.month, now.day);
  final candidate = initial != null && initial.isAfter(now)
      ? initial
      : now.add(const Duration(days: 1));
  final date = await showDatePicker(
    context: context,
    firstDate: firstDate,
    lastDate: now.add(const Duration(days: 365)),
    initialDate: DateTime(candidate.year, candidate.month, candidate.day),
  );
  if (date == null || !context.mounted) return null;
  final time = await showTimePicker(
    context: context,
    initialTime: initial != null
        ? TimeOfDay(hour: initial.hour, minute: initial.minute)
        : const TimeOfDay(hour: 9, minute: 0),
  );
  if (time == null) return null;
  return DateTime(date.year, date.month, date.day, time.hour, time.minute);
}

Future<String?> _showTextDialog(
  BuildContext context, {
  required String title,
  required String label,
  String? warning,
  int minLength = 3,
}) {
  final controller = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (warning != null) ...[
            Text(warning, style: AppTypography.caption),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: controller,
            decoration: InputDecoration(labelText: label),
            maxLines: 2,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () {
            final value = controller.text.trim();
            if (value.length >= minLength) Navigator.pop(dialogContext, value);
          },
          child: const Text('Simpan'),
        ),
      ],
    ),
  );
}

Future<bool?> _confirmRestore(BuildContext context) => showDialog<bool>(
  context: context,
  builder: (dialogContext) => AlertDialog(
    title: const Text('Ganti Data Aktif?'),
    content: const Text(
      'Restore akan mengganti seluruh data lokal aktif dengan isi backup. Pastikan backup terbaru sudah tersedia.',
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(dialogContext, false),
        child: const Text('Batal'),
      ),
      FilledButton(
        style: FilledButton.styleFrom(backgroundColor: AppColors.error),
        onPressed: () => Navigator.pop(dialogContext, true),
        child: const Text('Lanjut Restore'),
      ),
    ],
  ),
);

void _showMessage(BuildContext context, String message, {bool error = false}) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        message
            .replaceFirst('Bad state: ', '')
            .replaceFirst('Invalid argument(s): ', ''),
      ),
      backgroundColor: error ? AppColors.error : AppColors.success,
    ),
  );
}

String _reportLabel(String key) => switch (key) {
  'activeMothers' => 'Ibu hamil aktif',
  'checkups' => 'Pemeriksaan',
  'upcomingAnc' => 'ANC mendatang',
  'missedAnc' => 'ANC terlewat',
  'appointments' => 'Janji temu',
  'referrals' => 'Rujukan',
  'risk' => 'Tingkat risiko',
  'chatMessages' => 'Aktivitas chat',
  'articles' => 'Artikel tersedia',
  'activeUsers' => 'Pengguna aktif',
  'inactiveUsers' => 'Pengguna nonaktif',
  _ => key,
};

String _reportIcon(String key) => switch (key) {
  'activeMothers' => 'pregnant_woman_rounded',
  'checkups' => 'fact_check_outlined',
  'upcomingAnc' => 'event_available_rounded',
  'missedAnc' => 'event_busy_rounded',
  'appointments' => 'calendar_month_rounded',
  'referrals' => 'local_hospital_outlined',
  'risk' => 'health_and_safety_outlined',
  'chatMessages' => 'chat_bubble_outline_rounded',
  'articles' => 'article_outlined',
  'activeUsers' => 'people_outline_rounded',
  _ => 'analytics_outlined',
};
