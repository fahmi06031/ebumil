import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart' as legacy_crypto;
import 'package:cryptography/cryptography.dart';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import 'app_database.dart';
import '../domain/repositories/chat_repository.dart';

class AppRepository implements ChatRepository {
  AppRepository(this.db, {int passwordIterations = 120000})
    : _passwordKdf = Pbkdf2(
        macAlgorithm: Hmac.sha256(),
        iterations: passwordIterations,
        bits: 256,
      );

  final AppDatabase db;
  static const allowedRoles = {'IBU_HAMIL', 'BIDAN', 'ADMIN'};
  static const offlineAccessWindow = Duration(days: 7);
  static const appointmentStatuses = {
    'PENDING',
    'APPROVED',
    'RESCHEDULED',
    'COMPLETED',
    'CANCELLED',
    'REJECTED',
  };
  static const _midwifeAppointmentTransitions = <String, Set<String>>{
    'PENDING': {'APPROVED', 'RESCHEDULED', 'REJECTED'},
    'APPROVED': {'RESCHEDULED', 'COMPLETED'},
    'RESCHEDULED': {'APPROVED', 'COMPLETED', 'REJECTED'},
  };

  static Set<String> appointmentActionsFor(String role, String status) {
    if (role == 'BIDAN') {
      return _midwifeAppointmentTransitions[status] ?? const {};
    }
    if (role == 'IBU_HAMIL' && status == 'PENDING') {
      return const {'CANCELLED'};
    }
    return const {};
  }

  static const referralStatuses = {
    'DRAFT',
    'DIKIRIM',
    'DITERIMA',
    'DIPROSES',
    'SELESAI',
    'DIBATALKAN',
  };
  static const _referralTransitions = <String, Set<String>>{
    'DRAFT': {'DIKIRIM', 'DIBATALKAN'},
    'DIKIRIM': {'DITERIMA', 'DIBATALKAN'},
    'DITERIMA': {'DIPROSES', 'DIBATALKAN'},
    'DIPROSES': {'SELESAI', 'DIBATALKAN'},
  };

  static Set<String> referralActionsFor(String status) =>
      _referralTransitions[status] ?? const {};
  static const ancStatuses = {
    'DIJADWALKAN',
    'HADIR',
    'TERLEWAT',
    'DIJADWALKAN_ULANG',
    'SELESAI',
  };

  final Pbkdf2 _passwordKdf;
  final _random = Random.secure();

  Future<void> recordActivity({
    User? actor,
    required String category,
    required String action,
    required String description,
  }) => db
      .into(db.activityLogs)
      .insert(
        ActivityLogsCompanion.insert(
          actorId: Value(actor?.id),
          actorName: actor?.name ?? 'Sistem',
          actorRole: actor?.role ?? 'SISTEM',
          category: category,
          action: action,
          description: description,
        ),
      );

  Future<({String hash, String salt})> _derivePassword(
    String password, [
    String? encodedSalt,
  ]) async {
    final salt = encodedSalt == null
        ? List<int>.generate(16, (_) => _random.nextInt(256))
        : base64Decode(encodedSalt);
    final key = await _passwordKdf.deriveKey(
      secretKey: SecretKey(utf8.encode(password)),
      nonce: salt,
    );
    return (
      hash: base64Encode(await key.extractBytes()),
      salt: base64Encode(salt),
    );
  }

  bool _constantTimeEquals(String left, String right) {
    final a = utf8.encode(left);
    final b = utf8.encode(right);
    var diff = a.length ^ b.length;
    for (var i = 0; i < max(a.length, b.length); i++) {
      diff |= (i < a.length ? a[i] : 0) ^ (i < b.length ? b[i] : 0);
    }
    return diff == 0;
  }

  String _legacyHash(String input) =>
      legacy_crypto.sha256.convert(utf8.encode(input)).toString();

  Future<void> seed() async {
    if ((await db.users.select().get()).isEmpty) {
      await _seedCore();
    }
    await _seedAdvancedData();
  }

  Future<User?> userByEmail(String email) =>
      (db.select(db.users)
            ..where((t) => t.email.equals(email.trim().toLowerCase())))
          .getSingleOrNull();

  /// Membuat salinan akun minimum setelah autentikasi server berhasil.
  /// Kata sandi tetap di-hash lokal agar akun yang pernah sukses dapat masuk
  /// ketika perangkat kembali offline.
  Future<User> ensureOnlineUser({
    required String name,
    required String email,
    required String role,
    required String password,
  }) async {
    final normalized = email.trim().toLowerCase();
    final existing = await (db.select(
      db.users,
    )..where((t) => t.email.equals(normalized))).getSingleOrNull();
    if (!allowedRoles.contains(role))
      throw StateError('Peran server tidak valid.');
    final derived = await _derivePassword(password);
    final validatedAt = DateTime.now();
    final offlineExpiresAt = validatedAt.add(offlineAccessWindow);
    if (existing != null) {
      await (db.update(db.users)..where((t) => t.id.equals(existing.id))).write(
        UsersCompanion(
          name: Value(name),
          role: Value(role),
          passwordHash: Value(derived.hash),
          passwordSalt: Value(derived.salt),
          isActive: const Value(true),
          deletedAt: const Value(null),
          onlineValidatedAt: Value(validatedAt),
          offlineAccessExpiresAt: Value(offlineExpiresAt),
          updatedAt: Value(validatedAt),
        ),
      );
      await _replaceLocalSession(existing.id);
      return (db.select(
        db.users,
      )..where((t) => t.id.equals(existing.id))).getSingle();
    }
    final id = await db
        .into(db.users)
        .insert(
          UsersCompanion.insert(
            name: name,
            email: normalized,
            passwordHash: derived.hash,
            passwordSalt: Value(derived.salt),
            role: role,
            consentAcceptedAt: Value(DateTime.now()),
            onlineValidatedAt: Value(validatedAt),
            offlineAccessExpiresAt: Value(offlineExpiresAt),
            createdAt: Value(validatedAt),
          ),
        );
    await _replaceLocalSession(id);
    await recordActivity(
      category: 'Sinkronisasi',
      action: 'Akun online disalin',
      description:
          'Akun $normalized tersedia untuk mode offline perangkat ini.',
    );
    return (db.select(db.users)..where((t) => t.id.equals(id))).getSingle();
  }

  /// Memulihkan mirror profil dari sesi Supabase tanpa menyimpan token maupun
  /// membuat password lokal yang dapat diketahui pengguna.
  Future<User> ensureRestoredOnlineUser({
    required String name,
    required String email,
    required String role,
  }) async {
    final normalized = email.trim().toLowerCase();
    if (!allowedRoles.contains(role)) {
      throw StateError('Peran server tidak valid.');
    }
    final existing = await userByEmail(normalized);
    final validatedAt = DateTime.now();
    final offlineExpiresAt = validatedAt.add(offlineAccessWindow);
    if (existing != null) {
      await (db.update(db.users)..where((t) => t.id.equals(existing.id))).write(
        UsersCompanion(
          name: Value(name),
          role: Value(role),
          isActive: const Value(true),
          deletedAt: const Value(null),
          onlineValidatedAt: Value(validatedAt),
          offlineAccessExpiresAt: Value(offlineExpiresAt),
          updatedAt: Value(validatedAt),
        ),
      );
      await _replaceLocalSession(existing.id);
      return (db.select(
        db.users,
      )..where((t) => t.id.equals(existing.id))).getSingle();
    }

    final inaccessibleSecret = base64UrlEncode(
      List<int>.generate(32, (_) => _random.nextInt(256)),
    );
    final credential = await _derivePassword(inaccessibleSecret);
    final id = await db
        .into(db.users)
        .insert(
          UsersCompanion.insert(
            name: name,
            email: normalized,
            passwordHash: credential.hash,
            passwordSalt: Value(credential.salt),
            role: role,
            consentAcceptedAt: Value(DateTime.now()),
            onlineValidatedAt: Value(validatedAt),
            offlineAccessExpiresAt: Value(offlineExpiresAt),
            createdAt: Value(validatedAt),
          ),
        );
    await _replaceLocalSession(id);
    await recordActivity(
      category: 'Autentikasi',
      action: 'Sesi Supabase dipulihkan',
      description: 'Mirror profil $normalized dibuat dari sesi terverifikasi.',
    );
    return (db.select(db.users)..where((t) => t.id.equals(id))).getSingle();
  }

  Future<void> _seedCore() async {
    final motherPassword = await _derivePassword('demo123');
    final midwifePassword = await _derivePassword('demo123');
    final adminPassword = await _derivePassword('demo123');
    await db.transaction(() async {
      final now = DateTime.now();
      final motherId = await db
          .into(db.users)
          .insert(
            UsersCompanion.insert(
              name: 'Wa Ode Pertiwi',
              email: 'ibu@sipbumil.id',
              passwordHash: motherPassword.hash,
              passwordSalt: Value(motherPassword.salt),
              role: 'IBU_HAMIL',
              consentAcceptedAt: Value(now),
              createdAt: Value(now),
            ),
          );
      final midwifeId = await db
          .into(db.users)
          .insert(
            UsersCompanion.insert(
              name: 'Wa Ode Nurhayati',
              email: 'bidan@sipbumil.id',
              passwordHash: midwifePassword.hash,
              passwordSalt: Value(midwifePassword.salt),
              role: 'BIDAN',
              consentAcceptedAt: Value(now),
              createdAt: Value(now),
            ),
          );
      final adminId = await db
          .into(db.users)
          .insert(
            UsersCompanion.insert(
              name: 'Admin Wabula',
              email: 'admin@sipbumil.id',
              passwordHash: adminPassword.hash,
              passwordSalt: Value(adminPassword.salt),
              role: 'ADMIN',
              consentAcceptedAt: Value(now),
              createdAt: Value(now),
            ),
          );
      final pregnancyId = await db
          .into(db.pregnancies)
          .insert(
            PregnanciesCompanion.insert(
              motherId: motherId,
              dueDate: now.add(const Duration(days: 96)),
              gestationalWeeks: 26,
              riskLevel: const Value('Rendah'),
              createdAt: Value(now),
              createdBy: Value(midwifeId),
            ),
          );
      await db
          .into(db.pregnancyAssignments)
          .insert(
            PregnancyAssignmentsCompanion.insert(
              pregnancyId: pregnancyId,
              midwifeId: midwifeId,
              createdBy: Value(adminId),
            ),
          );
      final approvedDay = now.add(const Duration(days: 3));
      final approvedAt = DateTime(
        approvedDay.year,
        approvedDay.month,
        approvedDay.day,
        10,
      );
      final appointmentId = await db
          .into(db.appointments)
          .insert(
            AppointmentsCompanion.insert(
              motherId: motherId,
              midwifeId: midwifeId,
              requestedAt: approvedAt,
              endAt: Value(approvedAt.add(const Duration(minutes: 30))),
              purpose: 'Kontrol kehamilan rutin',
              status: const Value('APPROVED'),
              createdBy: Value(motherId),
            ),
          );
      await db
          .into(db.appointmentEvents)
          .insert(
            AppointmentEventsCompanion.insert(
              appointmentId: appointmentId,
              toStatus: 'APPROVED',
              reason: const Value('Dikonfirmasi oleh bidan.'),
              createdBy: midwifeId,
            ),
          );
      final requestedDay = now.add(const Duration(days: 8));
      await db
          .into(db.appointments)
          .insert(
            AppointmentsCompanion.insert(
              motherId: motherId,
              midwifeId: midwifeId,
              requestedAt: DateTime(
                requestedDay.year,
                requestedDay.month,
                requestedDay.day,
                14,
              ),
              purpose: 'Konsultasi persiapan persalinan',
              createdBy: Value(motherId),
            ),
          );
      await db
          .into(db.checkups)
          .insert(
            CheckupsCompanion.insert(
              motherId: motherId,
              midwifeId: midwifeId,
              checkedAt: now.subtract(const Duration(days: 14)),
              gestationalWeeks: 24,
              notes: const Value('Pemeriksaan rutin tercatat.'),
              createdAt: Value(now.subtract(const Duration(days: 14))),
              createdBy: Value(midwifeId),
            ),
          );
      await db
          .into(db.notifications)
          .insert(
            NotificationsCompanion.insert(
              userId: motherId,
              type: const Value('APPOINTMENT'),
              title: 'Janji temu disetujui',
              message: 'Permintaan kontrol Anda telah dikonfirmasi oleh bidan.',
              createdBy: Value(midwifeId),
            ),
          );
      await db
          .into(db.notifications)
          .insert(
            NotificationsCompanion.insert(
              userId: midwifeId,
              type: const Value('APPOINTMENT'),
              title: 'Pengajuan baru',
              message: 'Ada permintaan janji temu yang perlu ditinjau.',
              createdBy: Value(motherId),
            ),
          );
      final threadId = await db
          .into(db.chatThreads)
          .insert(
            ChatThreadsCompanion.insert(
              motherId: motherId,
              midwifeId: midwifeId,
              createdBy: Value(motherId),
            ),
          );
      await db
          .into(db.messages)
          .insert(
            MessagesCompanion.insert(
              threadId: Value(threadId),
              senderId: midwifeId,
              receiverId: motherId,
              body:
                  'Selamat sore, Ibu. Silakan sampaikan pertanyaan terkait pelayanan kehamilan.',
              sentAt: Value(now.subtract(const Duration(hours: 3))),
              createdBy: Value(midwifeId),
            ),
          );
      final articles = [
        (
          'Kenali Perubahan pada Trimester Kedua',
          'Perubahan tubuh dan kebiasaan sehat yang perlu diperhatikan.',
          'Trimester kedua membawa banyak perubahan. Jaga pola makan seimbang, cukup istirahat, dan ikuti pemeriksaan terjadwal. Hubungi tenaga kesehatan bila ada keluhan yang mengkhawatirkan.',
          'Trimester 2',
        ),
        (
          'Persiapan Pemeriksaan Kehamilan',
          'Catatan sederhana agar kunjungan pemeriksaan lebih terarah.',
          'Catat pertanyaan dan keluhan sebelum datang. Bawa buku kesehatan ibu dan dokumen yang diperlukan. Informasi ini bersifat edukasi dan tidak menggantikan konsultasi.',
          'Semua',
        ),
        (
          'Menjaga Kebugaran dengan Aman',
          'Aktivitas ringan dapat membantu menjaga kebugaran selama kehamilan.',
          'Pilih aktivitas ringan yang nyaman dan ikuti anjuran tenaga kesehatan yang memahami kondisi Anda. Hentikan aktivitas bila merasa tidak nyaman.',
          'Trimester 2',
        ),
      ];
      for (var i = 0; i < articles.length; i++) {
        final article = articles[i];
        await db
            .into(db.articles)
            .insert(
              ArticlesCompanion.insert(
                title: article.$1,
                summary: article.$2,
                content: article.$3,
                trimester: article.$4,
                author: 'Puskesmas Wabula',
                publishedAt: now.subtract(Duration(days: i * 5 + 1)),
                createdAt: Value(now.subtract(Duration(days: i * 5 + 1))),
                createdBy: Value(adminId),
              ),
            );
      }
      await recordActivity(
        category: 'Sistem',
        action: 'Inisialisasi',
        description: 'Data awal aplikasi berhasil disiapkan.',
      );
    });
  }

  Future<void> _seedAdvancedData() async {
    final mothers = await usersByRole('IBU_HAMIL');
    final midwives = await usersByRole('BIDAN');
    final admins = await usersByRole('ADMIN');
    if (mothers.isEmpty || midwives.isEmpty || admins.isEmpty) return;
    final mother = mothers.first;
    final midwife = midwives.first;
    final admin = admins.first;
    final profile = await _pregnancy(mother.id);
    if (profile == null) return;
    await db.transaction(() async {
      final assignment =
          await (db.select(db.pregnancyAssignments)
                ..where(
                  (a) =>
                      a.pregnancyId.equals(profile.id) &
                      a.midwifeId.equals(midwife.id) &
                      a.status.equals('AKTIF'),
                )
                ..limit(1))
              .getSingleOrNull();
      if (assignment == null) {
        await db
            .into(db.pregnancyAssignments)
            .insert(
              PregnancyAssignmentsCompanion.insert(
                pregnancyId: profile.id,
                midwifeId: midwife.id,
                createdBy: Value(admin.id),
              ),
            );
      }
      if (await (db.select(db.ancSchedules)..limit(1)).getSingleOrNull() ==
          null) {
        await db
            .into(db.ancSchedules)
            .insert(
              AncSchedulesCompanion.insert(
                pregnancyId: profile.id,
                motherId: mother.id,
                midwifeId: midwife.id,
                scheduledAt: DateTime.now().add(const Duration(days: 10)),
                label: 'Kunjungan ANC berikutnya',
                createdBy: Value(midwife.id),
              ),
            );
      }
      if (await (db.select(db.referrals)..limit(1)).getSingleOrNull() == null) {
        final referralId = await db
            .into(db.referrals)
            .insert(
              ReferralsCompanion.insert(
                motherId: mother.id,
                midwifeId: midwife.id,
                referredAt: DateTime.now().subtract(const Duration(days: 2)),
                destinationFacility: 'Puskesmas Wabula',
                reason: 'Evaluasi lanjutan sesuai penilaian bidan.',
                priority: 'NORMAL',
                status: const Value('DIKIRIM'),
                createdBy: Value(midwife.id),
              ),
            );
        await db
            .into(db.referralEvents)
            .insert(
              ReferralEventsCompanion.insert(
                referralId: referralId,
                toStatus: 'DIKIRIM',
                notes: const Value('Rujukan contoh untuk demonstrasi.'),
                createdBy: midwife.id,
              ),
            );
      }
      if (await (db.select(db.checklistItems)..limit(1)).getSingleOrNull() ==
          null) {
        for (final item in [
          ('PEMERIKSAAN', 'Bawa buku kesehatan ibu'),
          ('PEMERIKSAAN', 'Catat pertanyaan untuk bidan'),
          ('PERSALINAN', 'Siapkan dokumen identitas'),
          ('PERSALINAN', 'Siapkan kontak pendamping'),
        ]) {
          await db
              .into(db.checklistItems)
              .insert(
                ChecklistItemsCompanion.insert(
                  motherId: mother.id,
                  category: item.$1,
                  label: item.$2,
                  createdBy: Value(admin.id),
                ),
              );
        }
      }
      for (final user in [mother, midwife, admin]) {
        final preference =
            await (db.select(db.notificationPreferences)
                  ..where((p) => p.userId.equals(user.id))
                  ..limit(1))
                .getSingleOrNull();
        if (preference == null) {
          await db
              .into(db.notificationPreferences)
              .insert(NotificationPreferencesCompanion.insert(userId: user.id));
        }
      }
      final timeoutSetting =
          await (db.select(db.appSettings)
                ..where(
                  (setting) => setting.key.equals('session_timeout_minutes'),
                )
                ..limit(1))
              .getSingleOrNull();
      if (timeoutSetting == null) {
        await setSetting(
          actor: admin,
          key: 'session_timeout_minutes',
          value: '30',
          audit: false,
        );
      }
    });
  }

  Future<User?> login(String email, String password) async {
    final normalized = email.trim().toLowerCase();
    final user = await (db.select(
      db.users,
    )..where((u) => u.email.equals(normalized))).getSingleOrNull();
    final now = DateTime.now();
    if (user == null || !user.isActive || user.deletedAt != null) {
      await recordActivity(
        category: 'Autentikasi',
        action: 'Masuk gagal',
        description: 'Percobaan masuk tidak berhasil.',
      );
      return null;
    }
    if (user.lockedUntil != null && user.lockedUntil!.isAfter(now)) {
      await recordActivity(
        actor: user,
        category: 'Autentikasi',
        action: 'Masuk ditunda',
        description: 'Akun masih dalam jeda keamanan sementara.',
      );
      return null;
    }
    final valid = user.passwordSalt == null
        ? _constantTimeEquals(user.passwordHash, _legacyHash(password))
        : _constantTimeEquals(
            user.passwordHash,
            (await _derivePassword(password, user.passwordSalt)).hash,
          );
    if (!valid) {
      final attempts = user.failedLoginAttempts + 1;
      await (db.update(db.users)..where((u) => u.id.equals(user.id))).write(
        UsersCompanion(
          failedLoginAttempts: Value(attempts >= 5 ? 0 : attempts),
          lockedUntil: attempts >= 5
              ? Value(now.add(const Duration(minutes: 2)))
              : const Value.absent(),
          updatedAt: Value(now),
        ),
      );
      await recordActivity(
        actor: user,
        category: 'Autentikasi',
        action: 'Masuk gagal',
        description: attempts >= 5
            ? 'Akun dijeda sementara setelah percobaan berulang.'
            : 'Percobaan masuk tidak berhasil.',
      );
      return null;
    }
    final passwordUpgrade = user.passwordSalt == null
        ? await _derivePassword(password)
        : null;
    await (db.update(db.users)..where((u) => u.id.equals(user.id))).write(
      UsersCompanion(
        passwordHash: passwordUpgrade == null
            ? const Value.absent()
            : Value(passwordUpgrade.hash),
        passwordSalt: passwordUpgrade == null
            ? const Value.absent()
            : Value(passwordUpgrade.salt),
        failedLoginAttempts: const Value(0),
        lockedUntil: const Value(null),
        updatedAt: Value(now),
      ),
    );
    await _createLocalSession(user.id);
    final refreshed = await (db.select(
      db.users,
    )..where((u) => u.id.equals(user.id))).getSingle();
    await recordActivity(
      actor: refreshed,
      category: 'Autentikasi',
      action: 'Masuk',
      description: 'Berhasil masuk sebagai ${_roleLabel(refreshed.role)}.',
    );
    return refreshed;
  }

  Future<bool> verifyOwnPassword(User actor, String password) async {
    final fresh = await (db.select(
      db.users,
    )..where((user) => user.id.equals(actor.id))).getSingleOrNull();
    if (fresh == null || !fresh.isActive || fresh.deletedAt != null) {
      return false;
    }
    return fresh.passwordSalt == null
        ? _constantTimeEquals(fresh.passwordHash, _legacyHash(password))
        : _constantTimeEquals(
            fresh.passwordHash,
            (await _derivePassword(password, fresh.passwordSalt)).hash,
          );
  }

  Future<User> updateOwnName({
    required User actor,
    required String name,
    bool remoteCommitted = false,
  }) async {
    if (!{'IBU_HAMIL', 'BIDAN'}.contains(actor.role)) {
      throw StateError('Perubahan profil mandiri hanya untuk Ibu dan Bidan.');
    }
    final normalized = name.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (normalized.length < 2 || normalized.length > 120) {
      throw ArgumentError('Nama harus terdiri dari 2 sampai 120 karakter.');
    }
    final fresh = await (db.select(
      db.users,
    )..where((user) => user.id.equals(actor.id))).getSingle();
    if (fresh.name == normalized) return fresh;
    final now = DateTime.now();
    await (db.update(
      db.users,
    )..where((user) => user.id.equals(actor.id))).write(
      UsersCompanion(
        name: Value(normalized),
        syncStatus: Value(
          remoteCommitted
              ? 'SYNCED'
              : fresh.remoteId == null
              ? 'LOCAL_ONLY'
              : 'PENDING_UPDATE',
        ),
        localVersion: Value(fresh.localVersion + 1),
        operationId: const Value(null),
        updatedAt: Value(now),
        updatedBy: Value(actor.id),
        version: Value(fresh.version + 1),
      ),
    );
    final updated = await (db.select(
      db.users,
    )..where((user) => user.id.equals(actor.id))).getSingle();
    await recordActivity(
      actor: updated,
      category: 'Profil',
      action: 'Ubah Nama',
      description: 'Nama profil pengguna diperbarui.',
    );
    return updated;
  }

  Future<User> changeOwnPassword({
    required User actor,
    required String currentPassword,
    required String newPassword,
  }) async {
    if (!{'IBU_HAMIL', 'BIDAN'}.contains(actor.role)) {
      throw StateError('Perubahan password mandiri hanya untuk Ibu dan Bidan.');
    }
    if (!await verifyOwnPassword(actor, currentPassword)) {
      throw StateError('Kata sandi saat ini tidak sesuai.');
    }
    if (newPassword.length < 8) {
      throw ArgumentError('Kata sandi baru minimal 8 karakter.');
    }
    if (newPassword == currentPassword) {
      throw ArgumentError(
        'Kata sandi baru harus berbeda dari kata sandi lama.',
      );
    }
    final credential = await _derivePassword(newPassword);
    await (db.update(
      db.users,
    )..where((user) => user.id.equals(actor.id))).write(
      UsersCompanion(
        passwordHash: Value(credential.hash),
        passwordSalt: Value(credential.salt),
        failedLoginAttempts: const Value(0),
        lockedUntil: const Value(null),
        updatedAt: Value(DateTime.now()),
        updatedBy: Value(actor.id),
      ),
    );
    final updated = await (db.select(
      db.users,
    )..where((user) => user.id.equals(actor.id))).getSingle();
    await recordActivity(
      actor: updated,
      category: 'Profil',
      action: 'Ubah Password',
      description: 'Kata sandi akun diperbarui oleh pemilik akun.',
    );
    return updated;
  }

  Future<Uint8List?> profilePhotoFor(int userId) async => (await (db.select(
    db.profilePhotos,
  )..where((photo) => photo.userId.equals(userId))).getSingleOrNull())?.bytes;

  Future<void> saveProfilePhoto({
    required User actor,
    required Uint8List bytes,
    required String mimeType,
    bool recordAudit = true,
  }) async {
    if (!{'image/jpeg', 'image/png', 'image/webp'}.contains(mimeType)) {
      throw ArgumentError('Format foto harus JPG, PNG, atau WebP.');
    }
    if (bytes.isEmpty || bytes.lengthInBytes > 5 * 1024 * 1024) {
      throw ArgumentError('Ukuran foto harus lebih kecil dari 5 MB.');
    }
    await db
        .into(db.profilePhotos)
        .insertOnConflictUpdate(
          ProfilePhotosCompanion.insert(
            userId: Value(actor.id),
            bytes: bytes,
            mimeType: mimeType,
            updatedAt: Value(DateTime.now()),
          ),
        );
    if (recordAudit) {
      await recordActivity(
        actor: actor,
        category: 'Profil',
        action: 'Ubah Foto',
        description: 'Foto profil pengguna diperbarui.',
      );
    }
  }

  Future<User?> loginOfflineValidated(String email, String password) async {
    final normalized = email.trim().toLowerCase();
    final user = await userByEmail(normalized);
    final now = DateTime.now();
    final eligible =
        user != null &&
        user.isActive &&
        user.deletedAt == null &&
        user.onlineValidatedAt != null &&
        user.offlineAccessExpiresAt?.isAfter(now) == true;
    if (!eligible) {
      await recordActivity(
        actor: user,
        category: 'Autentikasi',
        action: 'Mode offline ditolak',
        description:
            'Sesi offline memerlukan validasi Supabase yang masih berlaku.',
      );
      return null;
    }
    final authenticated = await login(normalized, password);
    if (authenticated != null) {
      await recordActivity(
        actor: authenticated,
        category: 'Autentikasi',
        action: 'Masuk offline tervalidasi',
        description:
            'Sesi dibuka offline dari validasi Supabase perangkat ini.',
      );
    }
    return authenticated;
  }

  Future<User?> restoreValidatedOfflineSession() async {
    final now = DateTime.now();
    final activeSessions =
        await (db.select(db.sessions)
              ..where(
                (session) =>
                    session.isActive.equals(true) &
                    session.revokedAt.isNull() &
                    session.expiresAt.isBiggerThanValue(now),
              )
              ..orderBy([
                (session) => OrderingTerm.desc(session.lastActivityAt),
              ]))
            .get();
    for (final session in activeSessions) {
      final user = await (db.select(
        db.users,
      )..where((row) => row.id.equals(session.userId))).getSingleOrNull();
      if (user == null ||
          !user.isActive ||
          user.deletedAt != null ||
          user.onlineValidatedAt == null ||
          user.offlineAccessExpiresAt?.isAfter(now) != true) {
        continue;
      }
      await (db.update(db.sessions)..where((row) => row.id.equals(session.id)))
          .write(SessionsCompanion(lastActivityAt: Value(now)));
      await recordActivity(
        actor: user,
        category: 'Autentikasi',
        action: 'Sesi offline dipulihkan',
        description:
            'Sesi perangkat dipulihkan saat Supabase tidak terjangkau.',
      );
      return user;
    }
    return null;
  }

  Future<void> _replaceLocalSession(int userId) async {
    final now = DateTime.now();
    await (db.update(db.sessions)..where(
          (session) =>
              session.userId.equals(userId) & session.revokedAt.isNull(),
        ))
        .write(
          SessionsCompanion(
            isActive: const Value(false),
            revokedAt: Value(now),
          ),
        );
    await _createLocalSession(userId);
  }

  Future<void> _createLocalSession(int userId) async {
    final timeout =
        int.tryParse(await setting('session_timeout_minutes') ?? '') ?? 30;
    final tokenBytes = List<int>.generate(32, (_) => _random.nextInt(256));
    await db
        .into(db.sessions)
        .insert(
          SessionsCompanion.insert(
            userId: userId,
            tokenHash: legacy_crypto.sha256.convert(tokenBytes).toString(),
            expiresAt: DateTime.now().add(Duration(minutes: timeout)),
          ),
        );
  }

  Future<void> logout(User actor) async {
    await (db.update(
      db.sessions,
    )..where((s) => s.userId.equals(actor.id) & s.revokedAt.isNull())).write(
      SessionsCompanion(
        revokedAt: Value(DateTime.now()),
        isActive: const Value(false),
      ),
    );
    await recordActivity(
      actor: actor,
      category: 'Autentikasi',
      action: 'Keluar',
      description: 'Keluar dari aplikasi.',
    );
  }

  Future<User> registerMother(
    String name,
    String email,
    String password,
  ) async {
    final credential = await _derivePassword(password);
    late User user;
    await db.transaction(() async {
      final now = DateTime.now();
      final id = await db
          .into(db.users)
          .insert(
            UsersCompanion.insert(
              name: name.trim(),
              email: email.trim().toLowerCase(),
              passwordHash: credential.hash,
              passwordSalt: Value(credential.salt),
              role: 'IBU_HAMIL',
              consentAcceptedAt: Value(now),
              createdAt: Value(now),
            ),
          );
      await db
          .into(db.pregnancies)
          .insert(
            PregnanciesCompanion.insert(
              motherId: id,
              dueDate: now.add(const Duration(days: 280)),
              gestationalWeeks: 0,
              createdAt: Value(now),
              createdBy: Value(id),
            ),
          );
      user = await (db.select(
        db.users,
      )..where((u) => u.id.equals(id))).getSingle();
      await recordActivity(
        actor: user,
        category: 'Pengguna',
        action: 'Daftar',
        description:
            'Membuat akun ibu hamil baru dan menyetujui pemrosesan data.',
      );
    });
    return user;
  }

  Future<Pregnancy?> _pregnancy(int motherId) =>
      (db.select(db.pregnancies)
            ..where(
              (p) => p.motherId.equals(motherId) & p.isActive.equals(true),
            )
            ..orderBy([(p) => OrderingTerm.desc(p.id)])
            ..limit(1))
          .getSingleOrNull();

  Future<Pregnancy?> pregnancyFor(User actor, int motherId) async {
    if (actor.role == 'IBU_HAMIL' && actor.id != motherId) {
      throw StateError('Ibu hanya dapat membuka profil kehamilannya sendiri.');
    }
    if (actor.role == 'BIDAN' && !await _isAssignedPair(motherId, actor.id)) {
      throw StateError('Bidan hanya dapat membuka ibu yang ditugaskan.');
    }
    _requireRole(actor, {'IBU_HAMIL', 'BIDAN', 'ADMIN'});
    return _pregnancy(motherId);
  }

  Future<List<User>> mothersFor(User actor) async {
    if (actor.role == 'ADMIN') return usersByRole('IBU_HAMIL');
    _requireRole(actor, {'BIDAN'});
    final assignments =
        await (db.select(db.pregnancyAssignments)..where(
              (a) => a.midwifeId.equals(actor.id) & a.status.equals('AKTIF'),
            ))
            .get();
    if (assignments.isEmpty) return [];
    final profiles =
        await (db.select(db.pregnancies)..where(
              (p) =>
                  p.id.isIn(assignments.map((a) => a.pregnancyId)) &
                  p.isActive.equals(true),
            ))
            .get();
    return (db.select(db.users)..where(
          (u) =>
              u.id.isIn(profiles.map((p) => p.motherId)) &
              u.isActive.equals(true) &
              u.deletedAt.isNull(),
        ))
        .get();
  }

  Future<List<User>> midwivesForMother(User actor) async {
    _requireRole(actor, {'IBU_HAMIL'});
    final profile = await _pregnancy(actor.id);
    if (profile == null) return [];
    final assignments =
        await (db.select(db.pregnancyAssignments)..where(
              (a) =>
                  a.pregnancyId.equals(profile.id) & a.status.equals('AKTIF'),
            ))
            .get();
    return (db.select(db.users)..where(
          (u) =>
              u.id.isIn(assignments.map((a) => a.midwifeId)) &
              u.isActive.equals(true) &
              u.deletedAt.isNull(),
        ))
        .get();
  }

  Future<List<Appointment>> appointmentsFor(User actor) async {
    if (actor.role == 'ADMIN') {
      return (db.select(db.appointments)
            ..where((a) => a.deletedAt.isNull())
            ..orderBy([(a) => OrderingTerm.asc(a.requestedAt)]))
          .get();
    }
    if (actor.role == 'IBU_HAMIL') {
      return (db.select(db.appointments)
            ..where((a) => a.motherId.equals(actor.id) & a.deletedAt.isNull())
            ..orderBy([(a) => OrderingTerm.asc(a.requestedAt)]))
          .get();
    }
    _requireRole(actor, {'BIDAN'});
    final assignedMothers = await mothersFor(actor);
    if (assignedMothers.isEmpty) return [];
    return (db.select(db.appointments)
          ..where(
            (a) =>
                a.midwifeId.equals(actor.id) &
                a.motherId.isIn(assignedMothers.map((mother) => mother.id)) &
                a.deletedAt.isNull(),
          )
          ..orderBy([(a) => OrderingTerm.asc(a.requestedAt)]))
        .get();
  }

  Future<List<Checkup>> checkupsFor(User actor) async {
    if (actor.role == 'ADMIN') {
      return (db.select(db.checkups)
            ..where((c) => c.deletedAt.isNull() & c.isActive.equals(true))
            ..orderBy([(c) => OrderingTerm.desc(c.checkedAt)]))
          .get();
    }
    if (actor.role == 'IBU_HAMIL') {
      return (db.select(db.checkups)
            ..where(
              (c) =>
                  c.motherId.equals(actor.id) &
                  c.deletedAt.isNull() &
                  c.isActive.equals(true),
            )
            ..orderBy([(c) => OrderingTerm.desc(c.checkedAt)]))
          .get();
    }
    _requireRole(actor, {'BIDAN'});
    final assignedMothers = await mothersFor(actor);
    if (assignedMothers.isEmpty) return [];
    return (db.select(db.checkups)
          ..where(
            (c) =>
                c.motherId.isIn(assignedMothers.map((m) => m.id)) &
                c.deletedAt.isNull() &
                c.isActive.equals(true),
          )
          ..orderBy([(c) => OrderingTerm.desc(c.checkedAt)]))
        .get();
  }

  Future<List<Article>> articlesAll() =>
      (db.select(db.articles)
            ..where((a) => a.deletedAt.isNull() & a.isActive.equals(true))
            ..orderBy([(a) => OrderingTerm.desc(a.publishedAt)]))
          .get();

  Future<List<Notification>> notificationsFor(int userId, {String? type}) =>
      (db.select(db.notifications)
            ..where(
              (n) =>
                  n.userId.equals(userId) &
                  n.deletedAt.isNull() &
                  (type == null ? const Constant(true) : n.type.equals(type)),
            )
            ..orderBy([(n) => OrderingTerm.desc(n.createdAt)]))
          .get();

  Future<({int motherId, int midwifeId})> _requireChatParticipant(
    User actor,
    int peerId,
  ) async {
    _requireRole(actor, {'IBU_HAMIL', 'BIDAN'});
    final peer =
        await (db.select(db.users)..where(
              (user) =>
                  user.id.equals(peerId) &
                  user.isActive.equals(true) &
                  user.deletedAt.isNull(),
            ))
            .getSingleOrNull();
    if (peer == null ||
        (actor.role == 'IBU_HAMIL' && peer.role != 'BIDAN') ||
        (actor.role == 'BIDAN' && peer.role != 'IBU_HAMIL')) {
      throw StateError('Peserta percakapan tidak valid atau tidak aktif.');
    }
    final motherId = actor.role == 'IBU_HAMIL' ? actor.id : peerId;
    final midwifeId = actor.role == 'BIDAN' ? actor.id : peerId;
    if (!await _isAssignedPair(motherId, midwifeId)) {
      throw StateError(
        actor.role == 'BIDAN'
            ? 'Bidan hanya dapat membuka percakapan ibu yang ditugaskan.'
            : 'Ibu hanya dapat menghubungi bidan pendampingnya.',
      );
    }
    return (motherId: motherId, midwifeId: midwifeId);
  }

  Future<ChatThread?> _activeChatThread(int motherId, int midwifeId) =>
      (db.select(db.chatThreads)
            ..where(
              (thread) =>
                  thread.motherId.equals(motherId) &
                  thread.midwifeId.equals(midwifeId) &
                  thread.isActive.equals(true),
            )
            ..orderBy([(thread) => OrderingTerm.desc(thread.updatedAt)])
            ..limit(1))
          .getSingleOrNull();

  @override
  Future<List<Message>> messagesFor(
    User actor,
    int peerId, {
    String query = '',
    DateTime? before,
    int limit = 50,
  }) async {
    final pair = await _requireChatParticipant(actor, peerId);
    final thread = await _activeChatThread(pair.motherId, pair.midwifeId);
    if (thread == null) return [];
    final normalized = query.trim().toLowerCase();
    if (limit < 1 || limit > 200) throw ArgumentError('Limit pesan 1-200.');
    final rows =
        await (db.select(db.messages)
              ..where(
                (m) =>
                    m.deletedAt.isNull() &
                    m.threadId.equals(thread.id) &
                    (normalized.isEmpty
                        ? const Constant(true)
                        : m.body.lower().contains(normalized)) &
                    (before == null
                        ? const Constant(true)
                        : m.sentAt.isSmallerThanValue(before)),
              )
              ..orderBy([(m) => OrderingTerm.desc(m.sentAt)])
              ..limit(limit))
            .get();
    return rows.reversed.toList();
  }

  Future<List<User>> usersByRole(String role) =>
      (db.select(db.users)..where(
            (u) =>
                u.role.equals(role) &
                u.isActive.equals(true) &
                u.deletedAt.isNull(),
          ))
          .get();

  Future<List<User>> allUsers() =>
      (db.select(db.users)..orderBy([(u) => OrderingTerm.asc(u.name)])).get();

  Future<List<PregnancyAssignment>> assignmentsForAdmin(User actor) {
    _requireRole(actor, {'ADMIN'});
    return (db.select(db.pregnancyAssignments)
          ..where((assignment) => assignment.deletedAt.isNull())
          ..orderBy([(assignment) => OrderingTerm.desc(assignment.assignedAt)]))
        .get();
  }

  Future<PregnancyAssignment> createAssignment({
    required User actor,
    required int motherId,
    required int midwifeId,
  }) async {
    _requireRole(actor, {'ADMIN'});
    final mother =
        await (db.select(db.users)..where(
              (user) =>
                  user.id.equals(motherId) &
                  user.role.equals('IBU_HAMIL') &
                  user.isActive.equals(true) &
                  user.deletedAt.isNull(),
            ))
            .getSingleOrNull();
    final midwife =
        await (db.select(db.users)..where(
              (user) =>
                  user.id.equals(midwifeId) &
                  user.role.equals('BIDAN') &
                  user.isActive.equals(true) &
                  user.deletedAt.isNull(),
            ))
            .getSingleOrNull();
    final pregnancy = await _pregnancy(motherId);
    if (mother == null || midwife == null || pregnancy == null) {
      throw StateError('Ibu, kehamilan aktif, dan Bidan aktif wajib dipilih.');
    }
    final duplicate =
        await (db.select(db.pregnancyAssignments)..where(
              (assignment) =>
                  assignment.pregnancyId.equals(pregnancy.id) &
                  assignment.midwifeId.equals(midwifeId) &
                  assignment.status.equals('AKTIF') &
                  assignment.deletedAt.isNull(),
            ))
            .getSingleOrNull();
    if (duplicate != null) {
      throw StateError('Bidan sudah aktif mendampingi ibu ini.');
    }
    late int id;
    await db.transaction(() async {
      id = await db
          .into(db.pregnancyAssignments)
          .insert(
            PregnancyAssignmentsCompanion.insert(
              pregnancyId: pregnancy.id,
              midwifeId: midwifeId,
              createdBy: Value(actor.id),
            ),
          );
      await _createNotification(
        userId: motherId,
        type: 'SYSTEM',
        title: 'Bidan pendamping diperbarui',
        message: '${midwife.name} ditambahkan sebagai Bidan pendamping.',
        createdBy: actor.id,
      );
      await _createNotification(
        userId: midwifeId,
        type: 'SYSTEM',
        title: 'Assignment pendampingan baru',
        message: 'Anda ditugaskan mendampingi ${mother.name}.',
        createdBy: actor.id,
      );
      await recordActivity(
        actor: actor,
        category: 'Assignment',
        action: 'Tambah',
        description:
            'Menugaskan ${midwife.name} untuk mendampingi ${mother.name}.',
      );
    });
    return (db.select(
      db.pregnancyAssignments,
    )..where((assignment) => assignment.id.equals(id))).getSingle();
  }

  Future<void> endAssignment({
    required User actor,
    required PregnancyAssignment assignment,
    String status = 'SELESAI',
  }) async {
    _requireRole(actor, {'ADMIN'});
    if (!{'SELESAI', 'DIBATALKAN'}.contains(status)) {
      throw ArgumentError('Status akhir assignment tidak valid.');
    }
    if (assignment.status != 'AKTIF' || assignment.deletedAt != null) {
      throw StateError('Hanya assignment aktif yang dapat diakhiri.');
    }
    final now = DateTime.now();
    await (db.update(
      db.pregnancyAssignments,
    )..where((row) => row.id.equals(assignment.id))).write(
      PregnancyAssignmentsCompanion(
        status: Value(status),
        endedAt: Value(now),
        updatedAt: Value(now),
        updatedBy: Value(actor.id),
        version: Value(assignment.version + 1),
      ),
    );
    await recordActivity(
      actor: actor,
      category: 'Assignment',
      action: 'Akhiri',
      description: 'Mengakhiri assignment pendampingan dengan status $status.',
    );
  }

  Future<void> deleteAssignment({
    required User actor,
    required PregnancyAssignment assignment,
  }) async {
    _requireRole(actor, {'ADMIN'});
    if (assignment.deletedAt != null) return;
    final now = DateTime.now();
    await (db.update(
      db.pregnancyAssignments,
    )..where((row) => row.id.equals(assignment.id))).write(
      PregnancyAssignmentsCompanion(
        status: const Value('DIBATALKAN'),
        endedAt: Value(assignment.endedAt ?? now),
        deletedAt: Value(now),
        updatedAt: Value(now),
        updatedBy: Value(actor.id),
        version: Value(assignment.version + 1),
      ),
    );
    await recordActivity(
      actor: actor,
      category: 'Assignment',
      action: 'Arsipkan',
      description: 'Mengarsipkan histori assignment pendampingan.',
    );
  }

  Future<List<ActivityLog>> activityLogs({int limit = 500}) =>
      (db.select(db.activityLogs)
            ..orderBy([(a) => OrderingTerm.desc(a.occurredAt)])
            ..limit(limit))
          .get();

  Future<User> createUser({
    required User actor,
    required String name,
    required String email,
    required String password,
    required String role,
  }) async {
    _requireRole(actor, {'ADMIN'});
    _validateRole(role);
    final credential = await _derivePassword(password);
    late User created;
    await db.transaction(() async {
      final now = DateTime.now();
      final id = await db
          .into(db.users)
          .insert(
            UsersCompanion.insert(
              name: name.trim(),
              email: email.trim().toLowerCase(),
              passwordHash: credential.hash,
              passwordSalt: Value(credential.salt),
              role: role,
              createdAt: Value(now),
              createdBy: Value(actor.id),
            ),
          );
      if (role == 'IBU_HAMIL') {
        await db
            .into(db.pregnancies)
            .insert(
              PregnanciesCompanion.insert(
                motherId: id,
                dueDate: now.add(const Duration(days: 280)),
                gestationalWeeks: 0,
                createdAt: Value(now),
                createdBy: Value(actor.id),
              ),
            );
      }
      created = await (db.select(
        db.users,
      )..where((u) => u.id.equals(id))).getSingle();
      await recordActivity(
        actor: actor,
        category: 'Pengguna',
        action: 'Tambah',
        description: 'Menambahkan ${_roleLabel(role)} bernama ${created.name}.',
      );
    });
    return created;
  }

  Future<User> updateUser({
    required User actor,
    required User target,
    required String name,
    required String email,
    required String role,
    String? newPassword,
  }) async {
    _requireRole(actor, {'ADMIN'});
    _validateRole(role);
    if (actor.id == target.id && role != target.role) {
      throw StateError('Peran akun yang sedang digunakan tidak dapat diubah.');
    }
    if (target.role == 'ADMIN' &&
        role != 'ADMIN' &&
        (await usersByRole('ADMIN')).length <= 1) {
      throw StateError('Peran administrator terakhir tidak dapat diubah.');
    }
    final credential = newPassword == null || newPassword.isEmpty
        ? null
        : await _derivePassword(newPassword);
    await db.transaction(() async {
      await (db.update(db.users)..where((u) => u.id.equals(target.id))).write(
        UsersCompanion(
          name: Value(name.trim()),
          email: Value(email.trim().toLowerCase()),
          role: Value(role),
          passwordHash: credential == null
              ? const Value.absent()
              : Value(credential.hash),
          passwordSalt: credential == null
              ? const Value.absent()
              : Value(credential.salt),
          updatedAt: Value(DateTime.now()),
          updatedBy: Value(actor.id),
          version: Value(target.version + 1),
        ),
      );
      if (role == 'IBU_HAMIL' && await _pregnancy(target.id) == null) {
        await db
            .into(db.pregnancies)
            .insert(
              PregnanciesCompanion.insert(
                motherId: target.id,
                dueDate: DateTime.now().add(const Duration(days: 280)),
                gestationalWeeks: 0,
                createdAt: Value(DateTime.now()),
                createdBy: Value(actor.id),
              ),
            );
      }
      await recordActivity(
        actor: actor,
        category: 'Pengguna',
        action: 'Ubah',
        description:
            'Memperbarui akun ${target.name} sebagai ${_roleLabel(role)}.',
      );
    });
    return (db.select(
      db.users,
    )..where((u) => u.id.equals(target.id))).getSingle();
  }

  Future<void> deleteUser({required User actor, required User target}) async {
    _requireRole(actor, {'ADMIN'});
    if (actor.id == target.id) {
      throw StateError('Akun yang sedang digunakan tidak dapat dihapus.');
    }
    if (target.role == 'ADMIN' && (await usersByRole('ADMIN')).length <= 1) {
      throw StateError('Administrator terakhir tidak dapat dihapus.');
    }
    await db.transaction(() async {
      final now = DateTime.now();
      await (db.update(db.users)..where((u) => u.id.equals(target.id))).write(
        UsersCompanion(
          isActive: const Value(false),
          deletedAt: Value(now),
          updatedAt: Value(now),
          updatedBy: Value(actor.id),
          version: Value(target.version + 1),
        ),
      );
      await (db.update(
        db.sessions,
      )..where((s) => s.userId.equals(target.id))).write(
        SessionsCompanion(isActive: const Value(false), revokedAt: Value(now)),
      );
      await recordActivity(
        actor: actor,
        category: 'Pengguna',
        action: 'Nonaktifkan',
        description:
            'Menonaktifkan akun ${target.name} (${_roleLabel(target.role)}).',
      );
    });
  }

  Future<void> addAppointment({
    required User actor,
    required int motherId,
    required int midwifeId,
    required DateTime at,
    required String purpose,
  }) async {
    if (actor.role == 'IBU_HAMIL' && actor.id != motherId) {
      throw StateError('Tidak dapat membuat janji untuk akun lain.');
    }
    _requireRole(actor, {'IBU_HAMIL', 'BIDAN'});
    if (actor.role == 'IBU_HAMIL' &&
        !await _isAssignedPair(motherId, midwifeId)) {
      throw StateError('Pilih bidan yang ditugaskan kepada Anda.');
    }
    _validateFutureServiceTime(at);
    await db.transaction(() async {
      final end = at.add(const Duration(minutes: 30));
      if (await hasAppointmentConflict(
        midwifeId: midwifeId,
        start: at,
        end: end,
      )) {
        throw StateError('Slot pelayanan sudah digunakan. Pilih waktu lain.');
      }
      final id = await db
          .into(db.appointments)
          .insert(
            AppointmentsCompanion.insert(
              motherId: motherId,
              midwifeId: midwifeId,
              requestedAt: at,
              endAt: Value(end),
              purpose: purpose.trim(),
              createdBy: Value(actor.id),
            ),
          );
      await db
          .into(db.appointmentEvents)
          .insert(
            AppointmentEventsCompanion.insert(
              appointmentId: id,
              toStatus: 'PENDING',
              createdBy: actor.id,
            ),
          );
      await _createNotification(
        userId: midwifeId,
        type: 'APPOINTMENT',
        title: 'Pengajuan janji baru',
        message: 'Ada jadwal pelayanan baru yang perlu ditinjau.',
        createdBy: actor.id,
      );
      await recordActivity(
        actor: actor,
        category: 'Janji Temu',
        action: 'Ajukan',
        description: 'Mengajukan janji temu untuk jadwal yang dipilih.',
      );
    });
  }

  Future<bool> hasAppointmentConflict({
    required int midwifeId,
    required DateTime start,
    required DateTime end,
    int? excludingId,
  }) async {
    final rows =
        await (db.select(db.appointments)..where(
              (a) =>
                  a.midwifeId.equals(midwifeId) &
                  a.deletedAt.isNull() &
                  a.status.isNotIn(['CANCELLED', 'REJECTED']) &
                  (excludingId == null
                      ? const Constant(true)
                      : a.id.equals(excludingId).not()),
            ))
            .get();
    return rows.any((item) {
      final itemEnd =
          item.endAt ?? item.requestedAt.add(const Duration(minutes: 30));
      return start.isBefore(itemEnd) && end.isAfter(item.requestedAt);
    });
  }

  Future<void> updateAppointment({
    required User actor,
    required int id,
    required String status,
    String? reason,
    DateTime? rescheduledAt,
  }) async {
    final normalized = _normalizeAppointmentStatus(status);
    if (!appointmentStatuses.contains(normalized)) {
      throw ArgumentError('Status janji temu tidak valid.');
    }
    final appointment = await (db.select(
      db.appointments,
    )..where((a) => a.id.equals(id))).getSingle();
    final isOwnerCancel =
        actor.role == 'IBU_HAMIL' &&
        actor.id == appointment.motherId &&
        normalized == 'CANCELLED';
    if (!isOwnerCancel) _requireRole(actor, {'BIDAN'});
    if (appointment.deletedAt != null || !appointment.isActive) {
      throw StateError('Janji temu tidak lagi aktif.');
    }
    if (actor.role == 'BIDAN' &&
        (appointment.midwifeId != actor.id ||
            !await _isAssignedPair(appointment.motherId, actor.id))) {
      throw StateError(
        'Bidan hanya dapat memproses janji yang ditujukan kepadanya.',
      );
    }
    if (actor.role == 'BIDAN' &&
        !appointmentActionsFor(
          actor.role,
          appointment.status,
        ).contains(normalized)) {
      throw StateError(
        'Transisi ${appointment.status} ke $normalized tidak diizinkan.',
      );
    }
    if (isOwnerCancel && appointment.status != 'PENDING') {
      throw StateError('Ibu hanya dapat membatalkan janji yang masih PENDING.');
    }
    if ({'CANCELLED', 'REJECTED'}.contains(normalized) &&
        (reason?.trim().isEmpty ?? true)) {
      throw StateError('Alasan pembatalan atau penolakan wajib diisi.');
    }
    var newTime = appointment.requestedAt;
    if (normalized == 'RESCHEDULED') {
      if (rescheduledAt == null) throw StateError('Jadwal baru wajib dipilih.');
      _validateFutureServiceTime(rescheduledAt);
      final end = rescheduledAt.add(const Duration(minutes: 30));
      if (await hasAppointmentConflict(
        midwifeId: appointment.midwifeId,
        start: rescheduledAt,
        end: end,
        excludingId: id,
      )) {
        throw StateError('Slot pelayanan sudah digunakan.');
      }
      newTime = rescheduledAt;
    }
    if (normalized == 'COMPLETED' &&
        appointment.requestedAt.isAfter(DateTime.now())) {
      throw StateError('Janji mendatang belum dapat ditandai selesai.');
    }
    await db.transaction(() async {
      await (db.update(db.appointments)..where((a) => a.id.equals(id))).write(
        AppointmentsCompanion(
          status: Value(normalized),
          requestedAt: Value(newTime),
          endAt: Value(newTime.add(const Duration(minutes: 30))),
          cancellationReason: Value(reason),
          updatedAt: Value(DateTime.now()),
          updatedBy: Value(actor.id),
          version: Value(appointment.version + 1),
        ),
      );
      await db
          .into(db.appointmentEvents)
          .insert(
            AppointmentEventsCompanion.insert(
              appointmentId: id,
              fromStatus: Value(appointment.status),
              toStatus: normalized,
              reason: Value(reason),
              createdBy: actor.id,
            ),
          );
      await _createNotification(
        userId: appointment.motherId,
        type: 'APPOINTMENT',
        title: 'Status janji temu berubah',
        message: 'Status jadwal pelayanan Anda diperbarui menjadi $normalized.',
        createdBy: actor.id,
      );
      await _sendSystemMessage(
        senderId: appointment.midwifeId,
        receiverId: appointment.motherId,
        body: 'Status janji temu berubah menjadi $normalized.',
      );
      await recordActivity(
        actor: actor,
        category: 'Janji Temu',
        action: normalized == 'RESCHEDULED' ? 'Jadwalkan ulang' : 'Ubah status',
        description: 'Mengubah status janji temu menjadi $normalized.',
      );
    });
  }

  Future<void> addCheckup({
    required User actor,
    required int motherId,
    required int midwifeId,
    required int weeks,
    required String notes,
  }) async {
    _requireRole(actor, {'BIDAN'});
    if (actor.id != midwifeId || !await _isAssignedPair(motherId, actor.id)) {
      throw StateError('Bidan hanya dapat mencatat ibu yang ditugaskan.');
    }
    if (weeks < 0 || weeks > 45)
      throw ArgumentError('Usia kehamilan tidak valid.');
    await db.transaction(() async {
      await db
          .into(db.checkups)
          .insert(
            CheckupsCompanion.insert(
              motherId: motherId,
              midwifeId: midwifeId,
              checkedAt: DateTime.now(),
              gestationalWeeks: weeks,
              notes: Value(notes.trim()),
              createdAt: Value(DateTime.now()),
              createdBy: Value(actor.id),
            ),
          );
      await recordActivity(
        actor: actor,
        category: 'Pemeriksaan',
        action: 'Tambah',
        description: 'Mencatat pemeriksaan kehamilan usia $weeks minggu.',
      );
    });
  }

  Future<void> correctCheckup({
    required User actor,
    required Checkup checkup,
    required int weeks,
    required String notes,
    required String reason,
  }) async {
    _requireRole(actor, {'BIDAN'});
    if (!await _isAssignedPair(checkup.motherId, actor.id) ||
        checkup.deletedAt != null ||
        !checkup.isActive ||
        reason.trim().length < 5) {
      throw StateError(
        'Koreksi membutuhkan assignment aktif dan alasan yang jelas.',
      );
    }
    if (weeks < 0 || weeks > 45) {
      throw ArgumentError('Usia kehamilan tidak valid.');
    }
    await db.transaction(() async {
      final now = DateTime.now();
      await (db.update(
        db.checkups,
      )..where((c) => c.id.equals(checkup.id))).write(
        CheckupsCompanion(
          isActive: const Value(false),
          supersededAt: Value(now),
          updatedAt: Value(now),
          updatedBy: Value(actor.id),
          version: Value(checkup.version + 1),
        ),
      );
      await db
          .into(db.checkups)
          .insert(
            CheckupsCompanion.insert(
              motherId: checkup.motherId,
              midwifeId: actor.id,
              checkedAt: checkup.checkedAt,
              gestationalWeeks: weeks,
              status: const Value('Dikoreksi'),
              notes: Value(notes.trim()),
              correctionReason: Value(reason.trim()),
              revisionOfId: Value(checkup.revisionOfId ?? checkup.id),
              revisionNumber: Value(checkup.revisionNumber + 1),
              createdAt: Value(now),
              updatedAt: Value(now),
              createdBy: Value(actor.id),
              updatedBy: Value(actor.id),
              version: Value(checkup.version + 1),
            ),
          );
      await recordActivity(
        actor: actor,
        category: 'Pemeriksaan',
        action: 'Koreksi',
        description:
            'Mengoreksi catatan pemeriksaan dengan alasan terdokumentasi.',
      );
    });
  }

  Future<List<AncSchedule>> ancSchedulesFor(User actor, {int? motherId}) async {
    Expression<bool> access = const Constant(true);
    if (actor.role == 'IBU_HAMIL') {
      access = db.ancSchedules.motherId.equals(actor.id);
    } else if (actor.role == 'BIDAN') {
      final assignedMothers = await mothersFor(actor);
      if (assignedMothers.isEmpty) return [];
      access = db.ancSchedules.motherId.isIn(
        assignedMothers.map((mother) => mother.id),
      );
    } else {
      _requireRole(actor, {'ADMIN'});
    }
    return (db.select(db.ancSchedules)
          ..where(
            (a) =>
                access &
                a.deletedAt.isNull() &
                (motherId == null
                    ? const Constant(true)
                    : a.motherId.equals(motherId)),
          )
          ..orderBy([(a) => OrderingTerm.asc(a.scheduledAt)]))
        .get();
  }

  Future<void> addAncSchedule({
    required User actor,
    required int motherId,
    required DateTime scheduledAt,
    required String label,
    String? notes,
  }) async {
    _requireRole(actor, {'BIDAN'});
    if (!await _isAssignedPair(motherId, actor.id)) {
      throw StateError('Bidan hanya dapat menjadwalkan ibu yang ditugaskan.');
    }
    _validateFutureServiceTime(scheduledAt);
    final profile = await _pregnancy(motherId);
    if (profile == null)
      throw StateError('Profil kehamilan aktif tidak ditemukan.');
    await db.transaction(() async {
      await db
          .into(db.ancSchedules)
          .insert(
            AncSchedulesCompanion.insert(
              pregnancyId: profile.id,
              motherId: motherId,
              midwifeId: actor.id,
              scheduledAt: scheduledAt,
              label: label.trim(),
              notes: Value(notes?.trim()),
              createdBy: Value(actor.id),
            ),
          );
      await _createNotification(
        userId: motherId,
        type: 'ANC',
        title: 'Jadwal ANC baru',
        message:
            'Jadwal kunjungan baru telah dibuat. Buka aplikasi untuk detail.',
        createdBy: actor.id,
      );
      await recordActivity(
        actor: actor,
        category: 'ANC',
        action: 'Tambah jadwal',
        description: 'Membuat jadwal ANC untuk ibu dampingan.',
      );
    });
  }

  Future<void> updateAncStatus({
    required User actor,
    required AncSchedule schedule,
    required String status,
    String? notes,
  }) => updateAncSchedule(
    actor: actor,
    schedule: schedule,
    scheduledAt: schedule.scheduledAt,
    label: schedule.label,
    status: status,
    notes: notes ?? schedule.notes,
  );

  Future<void> updateAncSchedule({
    required User actor,
    required AncSchedule schedule,
    required DateTime scheduledAt,
    required String label,
    required String status,
    String? notes,
  }) async {
    _requireRole(actor, {'BIDAN'});
    if (!await _isAssignedPair(schedule.motherId, actor.id) ||
        schedule.deletedAt != null ||
        !schedule.isActive ||
        !ancStatuses.contains(status)) {
      throw StateError('Status atau akses jadwal ANC tidak valid.');
    }
    if (label.trim().length < 2) {
      throw ArgumentError('Nama jadwal ANC minimal 2 karakter.');
    }
    if (scheduledAt != schedule.scheduledAt) {
      _validateFutureServiceTime(scheduledAt);
    }
    await db.transaction(() async {
      await (db.update(
        db.ancSchedules,
      )..where((a) => a.id.equals(schedule.id))).write(
        AncSchedulesCompanion(
          scheduledAt: Value(scheduledAt),
          label: Value(label.trim()),
          status: Value(status),
          notes: Value(notes?.trim()),
          completedAt: {'HADIR', 'SELESAI'}.contains(status)
              ? Value(schedule.completedAt ?? DateTime.now())
              : const Value(null),
          updatedAt: Value(DateTime.now()),
          updatedBy: Value(actor.id),
          version: Value(schedule.version + 1),
        ),
      );
      await _createNotification(
        userId: schedule.motherId,
        type: 'ANC',
        title: 'Jadwal ANC diperbarui',
        message:
            'Jadwal atau status kunjungan ANC diperbarui. Buka aplikasi untuk detail.',
        createdBy: actor.id,
      );
      await recordActivity(
        actor: actor,
        category: 'ANC',
        action: scheduledAt != schedule.scheduledAt
            ? 'Jadwalkan ulang'
            : 'Ubah status',
        description: scheduledAt != schedule.scheduledAt
            ? 'Menjadwalkan ulang ANC ibu dampingan.'
            : 'Mengubah status jadwal ANC menjadi $status.',
      );
    });
  }

  Future<List<Referral>> referralsFor(User actor) async {
    Expression<bool> access = const Constant(true);
    if (actor.role == 'IBU_HAMIL') {
      access = db.referrals.motherId.equals(actor.id);
    } else if (actor.role == 'BIDAN') {
      final assignedMothers = await mothersFor(actor);
      if (assignedMothers.isEmpty) return [];
      access = db.referrals.motherId.isIn(
        assignedMothers.map((mother) => mother.id),
      );
    } else {
      _requireRole(actor, {'ADMIN'});
    }
    return (db.select(db.referrals)
          ..where((r) => access & r.deletedAt.isNull())
          ..orderBy([(r) => OrderingTerm.desc(r.referredAt)]))
        .get();
  }

  Future<Referral> addReferral({
    required User actor,
    required int motherId,
    required String facility,
    required String reason,
    required String priority,
    String? notes,
  }) async {
    _requireRole(actor, {'BIDAN'});
    if (!await _isAssignedPair(motherId, actor.id)) {
      throw StateError('Bidan hanya dapat merujuk ibu yang ditugaskan.');
    }
    if (facility.trim().length < 3 || reason.trim().length < 3) {
      throw ArgumentError('Fasilitas dan alasan rujukan minimal 3 karakter.');
    }
    if (!{'NORMAL', 'SEGERA', 'DARURAT'}.contains(priority)) {
      throw ArgumentError('Prioritas rujukan tidak valid.');
    }
    late int id;
    await db.transaction(() async {
      id = await db
          .into(db.referrals)
          .insert(
            ReferralsCompanion.insert(
              motherId: motherId,
              midwifeId: actor.id,
              referredAt: DateTime.now(),
              destinationFacility: facility.trim(),
              reason: reason.trim(),
              priority: priority,
              notes: Value(notes?.trim()),
              createdBy: Value(actor.id),
            ),
          );
      await db
          .into(db.referralEvents)
          .insert(
            ReferralEventsCompanion.insert(
              referralId: id,
              toStatus: 'DRAFT',
              notes: const Value('Rujukan dibuat oleh bidan.'),
              createdBy: actor.id,
            ),
          );
      await recordActivity(
        actor: actor,
        category: 'Rujukan',
        action: 'Buat',
        description: 'Membuat rujukan berdasarkan keputusan bidan.',
      );
    });
    return (db.select(db.referrals)..where((r) => r.id.equals(id))).getSingle();
  }

  Future<Referral> updateReferralDraft({
    required User actor,
    required Referral referral,
    required String facility,
    required String reason,
    required String priority,
    String? notes,
  }) async {
    _requireRole(actor, {'BIDAN'});
    if (!await _isAssignedPair(referral.motherId, actor.id) ||
        referral.status != 'DRAFT' ||
        referral.deletedAt != null ||
        !referral.isActive) {
      throw StateError('Hanya draft ibu dampingan aktif yang dapat diubah.');
    }
    if (facility.trim().length < 3 || reason.trim().length < 3) {
      throw ArgumentError('Fasilitas dan alasan rujukan minimal 3 karakter.');
    }
    if (!{'NORMAL', 'SEGERA', 'DARURAT'}.contains(priority)) {
      throw ArgumentError('Prioritas rujukan tidak valid.');
    }
    await db.transaction(() async {
      await (db.update(
        db.referrals,
      )..where((row) => row.id.equals(referral.id))).write(
        ReferralsCompanion(
          destinationFacility: Value(facility.trim()),
          reason: Value(reason.trim()),
          priority: Value(priority),
          notes: Value(notes?.trim()),
          updatedAt: Value(DateTime.now()),
          updatedBy: Value(actor.id),
          version: Value(referral.version + 1),
        ),
      );
      await recordActivity(
        actor: actor,
        category: 'Rujukan',
        action: 'Ubah draft',
        description: 'Memperbarui draft rujukan ibu dampingan.',
      );
    });
    return (db.select(
      db.referrals,
    )..where((row) => row.id.equals(referral.id))).getSingle();
  }

  Future<void> updateReferralStatus({
    required User actor,
    required Referral referral,
    required String status,
    String? notes,
  }) async {
    _requireRole(actor, {'BIDAN'});
    if (!await _isAssignedPair(referral.motherId, actor.id) ||
        referral.deletedAt != null ||
        !referral.isActive ||
        !referralStatuses.contains(status) ||
        !referralActionsFor(referral.status).contains(status)) {
      throw StateError('Status atau akses rujukan tidak valid.');
    }
    if (status == 'DIBATALKAN' && (notes?.trim().length ?? 0) < 3) {
      throw StateError('Alasan pembatalan rujukan wajib diisi.');
    }
    await db.transaction(() async {
      await (db.update(
        db.referrals,
      )..where((r) => r.id.equals(referral.id))).write(
        ReferralsCompanion(
          status: Value(status),
          notes: Value(notes?.trim()),
          completedAt: status == 'SELESAI'
              ? Value(DateTime.now())
              : const Value(null),
          updatedAt: Value(DateTime.now()),
          updatedBy: Value(actor.id),
          version: Value(referral.version + 1),
        ),
      );
      await db
          .into(db.referralEvents)
          .insert(
            ReferralEventsCompanion.insert(
              referralId: referral.id,
              fromStatus: Value(referral.status),
              toStatus: status,
              notes: Value(notes?.trim()),
              createdBy: actor.id,
            ),
          );
      await _createNotification(
        userId: referral.motherId,
        type: 'REFERRAL',
        title: 'Status rujukan berubah',
        message: 'Status rujukan Anda diperbarui menjadi $status.',
        createdBy: actor.id,
      );
      await _sendSystemMessage(
        senderId: actor.id,
        receiverId: referral.motherId,
        body: 'Status rujukan berubah menjadi $status.',
      );
      await recordActivity(
        actor: actor,
        category: 'Rujukan',
        action: 'Ubah status',
        description: 'Mengubah status rujukan menjadi $status.',
      );
    });
  }

  Future<List<ChecklistItem>> checklistFor(User actor, String category) {
    _requireRole(actor, {'IBU_HAMIL'});
    return (db.select(db.checklistItems)..where(
          (c) => c.motherId.equals(actor.id) & c.category.equals(category),
        ))
        .get();
  }

  Future<void> toggleChecklist(
    User actor,
    ChecklistItem item,
    bool completed,
  ) async {
    _requireRole(actor, {'IBU_HAMIL'});
    if (item.motherId != actor.id) throw StateError('Akses checklist ditolak.');
    await (db.update(
      db.checklistItems,
    )..where((c) => c.id.equals(item.id))).write(
      ChecklistItemsCompanion(
        isCompleted: Value(completed),
        completedAt: Value(completed ? DateTime.now() : null),
        updatedAt: Value(DateTime.now()),
        updatedBy: Value(actor.id),
        version: Value(item.version + 1),
      ),
    );
    await recordActivity(
      actor: actor,
      category: 'Pendampingan',
      action: completed ? 'Checklist selesai' : 'Checklist dibuka kembali',
      description: 'Memperbarui checklist ${item.category.toLowerCase()}.',
    );
  }

  Future<List<SupplementLog>> supplementLogs(User actor) {
    _requireRole(actor, {'IBU_HAMIL'});
    return (db.select(db.supplementLogs)
          ..where((s) => s.motherId.equals(actor.id) & s.deletedAt.isNull())
          ..orderBy([(s) => OrderingTerm.desc(s.consumedAt)]))
        .get();
  }

  Future<void> addSupplementLog({
    required User actor,
    required String name,
    required DateTime consumedAt,
    String? notes,
  }) async {
    _requireRole(actor, {'IBU_HAMIL'});
    await db
        .into(db.supplementLogs)
        .insert(
          SupplementLogsCompanion.insert(
            motherId: actor.id,
            supplementName: name.trim(),
            consumedAt: consumedAt,
            notes: Value(notes?.trim()),
            createdBy: Value(actor.id),
          ),
        );
    await recordActivity(
      actor: actor,
      category: 'Pendampingan',
      action: 'Catat konsumsi',
      description: 'Menambahkan catatan konsumsi suplemen pengguna.',
    );
  }

  @override
  Future<Message> sendMessage({
    required User actor,
    required int to,
    required String body,
  }) async {
    final normalizedBody = body.trim();
    if (normalizedBody.isEmpty || normalizedBody.length > 4000) {
      throw StateError('Pesan harus berisi 1 sampai 4000 karakter.');
    }
    final pair = await _requireChatParticipant(actor, to);
    var thread = await _activeChatThread(pair.motherId, pair.midwifeId);
    if (thread == null) {
      final id = await db
          .into(db.chatThreads)
          .insert(
            ChatThreadsCompanion.insert(
              motherId: pair.motherId,
              midwifeId: pair.midwifeId,
              createdBy: Value(actor.id),
            ),
          );
      thread = await (db.select(
        db.chatThreads,
      )..where((t) => t.id.equals(id))).getSingle();
    }
    return db.transaction(() async {
      const uuid = Uuid();
      final clientMessageId = uuid.v4();
      final id = await db
          .into(db.messages)
          .insert(
            MessagesCompanion.insert(
              threadId: Value(thread!.id),
              senderId: actor.id,
              receiverId: to,
              body: normalizedBody,
              status: const Value('QUEUED'),
              clientMessageId: Value(clientMessageId),
              createdBy: Value(actor.id),
            ),
          );
      await (db.update(db.chatThreads)..where((t) => t.id.equals(thread!.id)))
          .write(ChatThreadsCompanion(updatedAt: Value(DateTime.now())));
      await _createNotification(
        userId: to,
        type: 'CHAT',
        title: 'Pesan konsultasi baru',
        message: 'Anda menerima pesan baru. Buka aplikasi untuk membacanya.',
        createdBy: actor.id,
      );
      await recordActivity(
        actor: actor,
        category: 'Konsultasi',
        action: 'Kirim pesan',
        description: 'Mengirim pesan konsultasi baru.',
      );
      return (db.select(
        db.messages,
      )..where((m) => m.id.equals(id))).getSingle();
    });
  }

  @override
  Future<void> retryMessage(User actor, int messageId) async {
    final message = await (db.select(
      db.messages,
    )..where((m) => m.id.equals(messageId))).getSingleOrNull();
    if (message == null ||
        message.senderId != actor.id ||
        message.status != 'FAILED') {
      throw StateError(
        'Hanya pesan gagal milik sendiri yang dapat dikirim ulang.',
      );
    }
    await (db.update(db.messages)..where((m) => m.id.equals(messageId))).write(
      MessagesCompanion(
        status: const Value('QUEUED'),
        syncStatus: Value(
          message.serverVersion == 0 ? 'PENDING_CREATE' : 'PENDING_UPDATE',
        ),
        syncError: const Value(null),
        operationId: const Value(null),
        localVersion: Value(message.localVersion + 1),
      ),
    );
  }

  @override
  Future<int> unreadMessages(User actor) async {
    _requireRole(actor, {'IBU_HAMIL', 'BIDAN'});
    final peers = actor.role == 'BIDAN'
        ? await mothersFor(actor)
        : await midwivesForMother(actor);
    if (peers.isEmpty) return 0;
    final peerIds = peers.map((peer) => peer.id);
    final threads =
        await (db.select(db.chatThreads)..where(
              (thread) =>
                  thread.isActive.equals(true) &
                  (actor.role == 'BIDAN'
                      ? thread.midwifeId.equals(actor.id) &
                            thread.motherId.isIn(peerIds)
                      : thread.motherId.equals(actor.id) &
                            thread.midwifeId.isIn(peerIds)),
            ))
            .get();
    if (threads.isEmpty) return 0;
    return (db.select(db.messages)..where(
          (message) =>
              message.threadId.isIn(threads.map((thread) => thread.id)) &
              message.receiverId.equals(actor.id) &
              message.readAt.isNull() &
              message.deletedAt.isNull(),
        ))
        .get()
        .then((rows) => rows.length);
  }

  @override
  Future<void> markConversationRead(User actor, int peerId) async {
    final pair = await _requireChatParticipant(actor, peerId);
    final thread = await _activeChatThread(pair.motherId, pair.midwifeId);
    if (thread == null) return;
    await (db.update(db.messages)..where(
          (m) =>
              m.threadId.equals(thread.id) &
              m.receiverId.equals(actor.id) &
              m.senderId.equals(peerId) &
              m.deletedAt.isNull() &
              m.readAt.isNull(),
        ))
        .write(
          MessagesCompanion(
            status: const Value('READ'),
            readAt: Value(DateTime.now()),
          ),
        );
  }

  Future<void> markAllRead({required User actor}) async {
    await (db.update(
      db.notifications,
    )..where((n) => n.userId.equals(actor.id))).write(
      NotificationsCompanion(
        isRead: const Value(true),
        readAt: Value(DateTime.now()),
      ),
    );
    await recordActivity(
      actor: actor,
      category: 'Notifikasi',
      action: 'Tandai dibaca',
      description: 'Menandai seluruh notifikasi sebagai sudah dibaca.',
    );
  }

  Future<void> markNotificationRead({
    required User actor,
    required Notification item,
  }) async {
    if (item.userId != actor.id) throw StateError('Akses notifikasi ditolak.');
    await (db.update(
      db.notifications,
    )..where((n) => n.id.equals(item.id))).write(
      NotificationsCompanion(
        isRead: const Value(true),
        readAt: Value(DateTime.now()),
      ),
    );
    await recordActivity(
      actor: actor,
      category: 'Notifikasi',
      action: 'Baca',
      description: 'Membaca satu notifikasi ${item.type.toLowerCase()}.',
    );
  }

  Future<NotificationPreference?> notificationPreference(int userId) =>
      (db.select(
        db.notificationPreferences,
      )..where((p) => p.userId.equals(userId))).getSingleOrNull();

  Future<void> updateNotificationPreference({
    required User actor,
    required bool appointments,
    required bool checkups,
    required bool chats,
    required bool referrals,
    required bool articles,
    String? quietStart,
    String? quietEnd,
  }) async {
    await db
        .into(db.notificationPreferences)
        .insertOnConflictUpdate(
          NotificationPreferencesCompanion.insert(
            userId: actor.id,
            appointments: Value(appointments),
            checkups: Value(checkups),
            chats: Value(chats),
            referrals: Value(referrals),
            articles: Value(articles),
            quietHoursStart: Value(quietStart),
            quietHoursEnd: Value(quietEnd),
            updatedBy: Value(actor.id),
          ),
        );
    await recordActivity(
      actor: actor,
      category: 'Notifikasi',
      action: 'Ubah pengaturan',
      description: 'Memperbarui jenis notifikasi dan jam tenang.',
    );
  }

  Future<Article> addArticle({
    required User actor,
    required String title,
    required String summary,
    required String content,
    required String trimester,
  }) async {
    _requireRole(actor, {'ADMIN'});
    final id = await db
        .into(db.articles)
        .insert(
          ArticlesCompanion.insert(
            title: title.trim(),
            summary: summary.trim(),
            content: content.trim(),
            trimester: trimester,
            author: actor.name,
            publishedAt: DateTime.now(),
            createdAt: Value(DateTime.now()),
            createdBy: Value(actor.id),
          ),
        );
    for (final user in await allUsers()) {
      if (user.isActive && user.id != actor.id) {
        await _createNotification(
          userId: user.id,
          type: 'ARTICLE',
          title: 'Artikel edukasi baru',
          message: 'Materi edukasi baru telah tersedia di aplikasi.',
          createdBy: actor.id,
        );
      }
    }
    await recordActivity(
      actor: actor,
      category: 'Artikel',
      action: 'Tambah',
      description: 'Menerbitkan artikel "${title.trim()}".',
    );
    return (db.select(db.articles)..where((a) => a.id.equals(id))).getSingle();
  }

  Future<void> updateArticle({
    required User actor,
    required Article article,
    required String title,
    required String summary,
    required String content,
    required String trimester,
  }) async {
    _requireRole(actor, {'ADMIN'});
    await (db.update(db.articles)..where((a) => a.id.equals(article.id))).write(
      ArticlesCompanion(
        title: Value(title.trim()),
        summary: Value(summary.trim()),
        content: Value(content.trim()),
        trimester: Value(trimester),
        author: Value(actor.name),
        updatedAt: Value(DateTime.now()),
        updatedBy: Value(actor.id),
        version: Value(article.version + 1),
      ),
    );
    await recordActivity(
      actor: actor,
      category: 'Artikel',
      action: 'Ubah',
      description: 'Memperbarui artikel "${article.title}".',
    );
  }

  Future<void> deleteArticle({
    required User actor,
    required Article article,
  }) async {
    _requireRole(actor, {'ADMIN'});
    await (db.update(db.articles)..where((a) => a.id.equals(article.id))).write(
      ArticlesCompanion(
        isActive: const Value(false),
        deletedAt: Value(DateTime.now()),
        updatedAt: Value(DateTime.now()),
        updatedBy: Value(actor.id),
        version: Value(article.version + 1),
      ),
    );
    await recordActivity(
      actor: actor,
      category: 'Artikel',
      action: 'Arsipkan',
      description: 'Mengarsipkan artikel "${article.title}".',
    );
  }

  Future<List<FollowUpTask>> followUpsFor(User actor) {
    _requireRole(actor, {'BIDAN'});
    return (db.select(db.followUpTasks)
          ..where((f) => f.midwifeId.equals(actor.id))
          ..orderBy([(f) => OrderingTerm.asc(f.dueAt)]))
        .get();
  }

  Future<void> addFollowUp({
    required User actor,
    required int motherId,
    required String title,
    required DateTime dueAt,
    String? notes,
  }) async {
    _requireRole(actor, {'BIDAN'});
    if (!await _isAssignedPair(motherId, actor.id)) {
      throw StateError('Ibu tidak termasuk pendampingan bidan ini.');
    }
    await db
        .into(db.followUpTasks)
        .insert(
          FollowUpTasksCompanion.insert(
            motherId: motherId,
            midwifeId: actor.id,
            title: title.trim(),
            notes: Value(notes?.trim()),
            dueAt: dueAt,
            createdBy: Value(actor.id),
          ),
        );
    await recordActivity(
      actor: actor,
      category: 'Tindak Lanjut',
      action: 'Tambah tugas',
      description: 'Membuat tugas tindak lanjut untuk ibu dampingan.',
    );
  }

  Future<void> completePregnancy({
    required User actor,
    required Pregnancy profile,
    required String deliveryOutcome,
    required String motherStatus,
    required DateTime followUpAt,
    String? notes,
  }) async {
    _requireRole(actor, {'BIDAN'});
    if (!await _isAssignedPair(profile.motherId, actor.id)) {
      throw StateError('Bidan tidak ditugaskan pada kehamilan ini.');
    }
    await db.transaction(() async {
      await (db.update(
        db.pregnancies,
      )..where((p) => p.id.equals(profile.id))).write(
        PregnanciesCompanion(
          status: const Value('SELESAI'),
          isActive: const Value(false),
          completedAt: Value(DateTime.now()),
          deliveryOutcome: Value(deliveryOutcome.trim()),
          postpartumStatus: Value(motherStatus.trim()),
          updatedAt: Value(DateTime.now()),
          updatedBy: Value(actor.id),
          version: Value(profile.version + 1),
        ),
      );
      await db
          .into(db.postpartumFollowUps)
          .insert(
            PostpartumFollowUpsCompanion.insert(
              pregnancyId: profile.id,
              motherId: profile.motherId,
              midwifeId: actor.id,
              scheduledAt: followUpAt,
              motherStatus: Value(motherStatus.trim()),
              notes: Value(notes?.trim()),
              createdBy: Value(actor.id),
            ),
          );
      await recordActivity(
        actor: actor,
        category: 'Kehamilan',
        action: 'Selesaikan',
        description: 'Mengarsipkan kehamilan dan membuat tindak lanjut nifas.',
      );
    });
  }

  Future<Map<String, Object>> reportSummary(User actor) async {
    _requireRole(actor, {'BIDAN', 'ADMIN'});
    final mothers = await usersByRole('IBU_HAMIL');
    final checkups = await checkupsFor(actor);
    final appointments = await appointmentsFor(actor);
    final anc = await ancSchedulesFor(actor);
    final referrals = await referralsFor(actor);
    final messages = actor.role == 'ADMIN'
        ? await db.messages.select().get()
        : await (db.select(db.messages)..where(
                (m) =>
                    m.senderId.equals(actor.id) | m.receiverId.equals(actor.id),
              ))
              .get();
    final articles = await articlesAll();
    final users = actor.role == 'ADMIN' ? await allUsers() : <User>[];
    return {
      'activeMothers': mothers.length,
      'checkups': checkups.length,
      'upcomingAnc': anc
          .where((a) => a.scheduledAt.isAfter(DateTime.now()))
          .length,
      'missedAnc': anc.where((a) => a.status == 'TERLEWAT').length,
      'appointments': _countBy(appointments.map((a) => a.status)),
      'referrals': _countBy(referrals.map((r) => r.status)),
      'risk': _countBy(
        (await db.pregnancies.select().get()).map((p) => p.riskLevel),
      ),
      'chatMessages': messages.length,
      'articles': articles.length,
      'activeUsers': users.where((u) => u.isActive).length,
      'inactiveUsers': users.where((u) => !u.isActive).length,
    };
  }

  Future<String?> setting(String key) =>
      (db.select(db.appSettings)
            ..where((s) => s.key.equals(key) & s.deletedAt.isNull()))
          .getSingleOrNull()
          .then((value) => value?.value);

  Future<List<AppSetting>> masterSettings(User actor) {
    _requireRole(actor, {'ADMIN'});
    return (db.select(db.appSettings)
          ..where((setting) => setting.deletedAt.isNull())
          ..orderBy([(setting) => OrderingTerm.asc(setting.key)]))
        .get();
  }

  void _validateMasterSetting(String key, String value, String valueType) {
    if (!RegExp(r'^[a-z][a-z0-9_]{1,99}$').hasMatch(key)) {
      throw ArgumentError('Key wajib snake_case, minimal dua karakter.');
    }
    if (!{'STRING', 'INTEGER', 'BOOLEAN', 'JSON'}.contains(valueType)) {
      throw ArgumentError('Tipe data master tidak valid.');
    }
    if (valueType == 'INTEGER' && int.tryParse(value) == null) {
      throw ArgumentError('Nilai harus berupa bilangan bulat.');
    }
    if (valueType == 'BOOLEAN' &&
        !{'true', 'false'}.contains(value.toLowerCase())) {
      throw ArgumentError('Nilai BOOLEAN harus true atau false.');
    }
    if (valueType == 'JSON') {
      try {
        jsonDecode(value);
      } on FormatException {
        throw ArgumentError('Nilai JSON tidak valid.');
      }
    }
  }

  Future<AppSetting> createMasterSetting({
    required User actor,
    required String key,
    required String value,
    required String valueType,
  }) async {
    _requireRole(actor, {'ADMIN'});
    final normalizedKey = key.trim().toLowerCase();
    final normalizedValue = value.trim();
    _validateMasterSetting(normalizedKey, normalizedValue, valueType);
    if (await (db.select(db.appSettings)
              ..where((setting) => setting.key.equals(normalizedKey)))
            .getSingleOrNull() !=
        null) {
      throw StateError('Key data master sudah digunakan.');
    }
    final id = await db
        .into(db.appSettings)
        .insert(
          AppSettingsCompanion.insert(
            key: normalizedKey,
            value: normalizedValue,
            valueType: Value(valueType),
            createdBy: Value(actor.id),
            updatedBy: Value(actor.id),
          ),
        );
    await recordActivity(
      actor: actor,
      category: 'Data Master',
      action: 'Tambah',
      description: 'Menambahkan data master $normalizedKey bertipe $valueType.',
    );
    return (db.select(
      db.appSettings,
    )..where((setting) => setting.id.equals(id))).getSingle();
  }

  Future<void> updateMasterSetting({
    required User actor,
    required AppSetting setting,
    required String value,
    required String valueType,
  }) async {
    _requireRole(actor, {'ADMIN'});
    if (setting.deletedAt != null) {
      throw StateError('Data master telah diarsipkan.');
    }
    final normalizedValue = value.trim();
    _validateMasterSetting(setting.key, normalizedValue, valueType);
    await (db.update(
      db.appSettings,
    )..where((row) => row.id.equals(setting.id))).write(
      AppSettingsCompanion(
        value: Value(normalizedValue),
        valueType: Value(valueType),
        updatedAt: Value(DateTime.now()),
        updatedBy: Value(actor.id),
        version: Value(setting.version + 1),
      ),
    );
    await recordActivity(
      actor: actor,
      category: 'Data Master',
      action: 'Ubah',
      description: 'Memperbarui data master ${setting.key}.',
    );
  }

  Future<void> deleteMasterSetting({
    required User actor,
    required AppSetting setting,
  }) async {
    _requireRole(actor, {'ADMIN'});
    if (setting.deletedAt != null) return;
    final now = DateTime.now();
    await (db.update(
      db.appSettings,
    )..where((row) => row.id.equals(setting.id))).write(
      AppSettingsCompanion(
        deletedAt: Value(now),
        updatedAt: Value(now),
        updatedBy: Value(actor.id),
        version: Value(setting.version + 1),
      ),
    );
    await recordActivity(
      actor: actor,
      category: 'Data Master',
      action: 'Arsipkan',
      description: 'Mengarsipkan data master ${setting.key}.',
    );
  }

  Future<void> setSetting({
    required User actor,
    required String key,
    required String value,
    bool audit = true,
  }) async {
    _requireRole(actor, {'ADMIN'});
    final existing = await (db.select(
      db.appSettings,
    )..where((setting) => setting.key.equals(key))).getSingleOrNull();
    if (existing == null) {
      await db
          .into(db.appSettings)
          .insert(
            AppSettingsCompanion.insert(
              key: key,
              value: value,
              createdBy: Value(actor.id),
              updatedBy: Value(actor.id),
            ),
          );
    } else if (existing.deletedAt == null) {
      await (db.update(
        db.appSettings,
      )..where((row) => row.id.equals(existing.id))).write(
        AppSettingsCompanion(
          value: Value(value),
          updatedAt: Value(DateTime.now()),
          updatedBy: Value(actor.id),
          version: Value(existing.version + 1),
        ),
      );
    } else {
      throw StateError(
        'Pengaturan telah diarsipkan dan tidak dapat dipulihkan.',
      );
    }
    if (audit) {
      await recordActivity(
        actor: actor,
        category: 'Pengaturan',
        action: 'Ubah',
        description: 'Memperbarui pengaturan aplikasi $key.',
      );
    }
  }

  Future<List<BackupHistory>> backupHistory(User actor) {
    _requireRole(actor, {'ADMIN'});
    return (db.select(
      db.backupHistories,
    )..orderBy([(b) => OrderingTerm.desc(b.createdAt)])).get();
  }

  Future<void> addBackupHistory({
    required User actor,
    required String fileName,
    required String operation,
    required String checksum,
    required int sizeBytes,
    required String status,
  }) async {
    _requireRole(actor, {'ADMIN'});
    await db
        .into(db.backupHistories)
        .insert(
          BackupHistoriesCompanion.insert(
            fileName: fileName,
            operation: operation,
            checksum: checksum,
            sizeBytes: sizeBytes,
            schemaVersion: AppDatabase.currentSchemaVersion,
            status: status,
            createdBy: Value(actor.id),
          ),
        );
    await recordActivity(
      actor: actor,
      category: 'Data',
      action: operation,
      description: '$operation data lokal dengan status $status.',
    );
  }

  Future<void> importDemoData(User actor) async {
    _requireRole(actor, {'ADMIN'});
    await _seedAdvancedData();
    await recordActivity(
      actor: actor,
      category: 'Data',
      action: 'Import demo',
      description: 'Memastikan data demonstrasi lintas modul tersedia.',
    );
  }

  Future<User> resetDemoData(User actor) async {
    _requireRole(actor, {'ADMIN'});
    const tables = [
      'backup_histories',
      'app_settings',
      'activity_logs',
      'postpartum_follow_ups',
      'follow_up_tasks',
      'checklist_items',
      'supplement_logs',
      'referral_events',
      'referrals',
      'anc_schedules',
      'messages',
      'chat_threads',
      'notification_preferences',
      'notifications',
      'articles',
      'checkups',
      'appointment_events',
      'appointment_slots',
      'appointments',
      'pregnancy_assignments',
      'pregnancies',
      'profile_photos',
      'sessions',
      'users',
    ];
    await db.transaction(() async {
      for (final table in tables) {
        await db.customStatement('DELETE FROM "$table"');
      }
    });
    await seed();
    final admin = (await usersByRole('ADMIN')).first;
    await recordActivity(
      actor: admin,
      category: 'Data',
      action: 'Reset demo',
      description: 'Mengembalikan database ke data demonstrasi awal.',
    );
    return admin;
  }

  Future<bool> _isAssignedPair(int motherId, int midwifeId) async {
    final profiles =
        await (db.select(db.pregnancies)..where(
              (p) => p.motherId.equals(motherId) & p.isActive.equals(true),
            ))
            .get();
    if (profiles.isEmpty) return false;
    return (db.select(db.pregnancyAssignments)
          ..where(
            (a) =>
                a.pregnancyId.isIn(profiles.map((p) => p.id)) &
                a.midwifeId.equals(midwifeId) &
                a.status.equals('AKTIF'),
          )
          ..limit(1))
        .getSingleOrNull()
        .then((value) => value != null);
  }

  Future<void> _createNotification({
    required int userId,
    required String type,
    required String title,
    required String message,
    required int createdBy,
  }) => db
      .into(db.notifications)
      .insert(
        NotificationsCompanion.insert(
          userId: userId,
          type: Value(type),
          title: title,
          message: message,
          createdBy: Value(createdBy),
        ),
      );

  Future<void> _sendSystemMessage({
    required int senderId,
    required int receiverId,
    required String body,
  }) async {
    final motherId =
        (await (db.select(
              db.users,
            )..where((u) => u.id.equals(senderId))).getSingle()).role ==
            'IBU_HAMIL'
        ? senderId
        : receiverId;
    final midwifeId = motherId == senderId ? receiverId : senderId;
    final thread =
        await (db.select(db.chatThreads)
              ..where(
                (t) =>
                    t.motherId.equals(motherId) & t.midwifeId.equals(midwifeId),
              )
              ..orderBy([(thread) => OrderingTerm.desc(thread.updatedAt)])
              ..limit(1))
            .getSingleOrNull();
    await db
        .into(db.messages)
        .insert(
          MessagesCompanion.insert(
            threadId: Value(thread?.id),
            senderId: senderId,
            receiverId: receiverId,
            body: body,
            messageType: const Value('SYSTEM'),
            createdBy: Value(senderId),
          ),
        );
  }

  Map<String, int> _countBy(Iterable<String> values) {
    final result = <String, int>{};
    for (final value in values) {
      result[value] = (result[value] ?? 0) + 1;
    }
    return result;
  }

  void _validateRole(String role) {
    if (!allowedRoles.contains(role)) throw ArgumentError('Peran tidak valid.');
  }

  void _requireRole(User actor, Set<String> roles) {
    if (!actor.isActive ||
        actor.deletedAt != null ||
        !roles.contains(actor.role)) {
      throw StateError('Akses ditolak untuk peran pengguna ini.');
    }
  }

  void _validateFutureServiceTime(DateTime time) {
    if (!time.isAfter(DateTime.now()))
      throw ArgumentError('Jadwal harus di masa mendatang.');
    if (time.hour < 7 || time.hour >= 18) {
      throw ArgumentError('Jadwal pelayanan tersedia pukul 07.00-18.00.');
    }
  }

  String _normalizeAppointmentStatus(String value) => switch (value) {
    'Menunggu' => 'PENDING',
    'Disetujui' => 'APPROVED',
    'Ditolak' => 'REJECTED',
    'Dibatalkan' => 'CANCELLED',
    'Selesai' => 'COMPLETED',
    _ => value,
  };

  String _roleLabel(String role) => switch (role) {
    'IBU_HAMIL' => 'Ibu Hamil',
    'BIDAN' => 'Bidan',
    'ADMIN' => 'Administrator',
    _ => role,
  };
}
