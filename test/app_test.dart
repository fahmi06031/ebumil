import 'dart:ui' show Size;
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sip_bumil_flutter/data/app_database.dart';
import 'package:sip_bumil_flutter/data/app_repository.dart';
import 'package:sip_bumil_flutter/main.dart';
import 'package:sip_bumil_flutter/services/secure_data_service.dart';
import 'package:sip_bumil_flutter/state/app_state.dart';

void main() {
  late AppDatabase database;
  late AppRepository repository;

  setUpAll(() => initializeDateFormatting('id_ID'));

  setUp(() {
    database = AppDatabase.forTesting(NativeDatabase.memory());
    repository = AppRepository(database, passwordIterations: 100);
  });

  tearDown(() => database.close());

  test('seed menyediakan akun untuk ketiga peran', () async {
    await repository.seed();
    final users = await repository.allUsers();
    expect(
      users.map((u) => u.role).toSet(),
      containsAll({'IBU_HAMIL', 'BIDAN', 'ADMIN'}),
    );
  });

  test('inisialisasi ulang mempertahankan data tanpa duplikasi', () async {
    await repository.seed();
    final usersBefore = await repository.allUsers();
    final checklistBefore = await database
        .select(database.checklistItems)
        .get();
    await repository.seed();
    expect((await repository.allUsers()).length, usersBefore.length);
    expect(
      (await database.select(database.checklistItems).get()).length,
      checklistBefore.length,
    );
  });

  test('login menerima kredensial demo dan menolak sandi salah', () async {
    await repository.seed();
    expect(
      (await repository.login('ibu@sipbumil.id', 'demo123'))?.role,
      'IBU_HAMIL',
    );
    expect(await repository.login('ibu@sipbumil.id', 'salah'), isNull);
  });

  test('pendaftaran publik lokal selalu membuat role ibu hamil', () async {
    await repository.seed();
    final registered = await repository.registerMother(
      'Ibu Pendaftar',
      'pendaftar.ibu@example.test',
      'password-aman',
    );

    expect(registered.role, 'IBU_HAMIL');
    expect(await repository.pregnancyFor(registered, registered.id), isNotNull);
  });

  test('ibu dan bidan dapat memperbarui profil sendiri dengan aman', () async {
    await repository.seed();
    for (final role in ['IBU_HAMIL', 'BIDAN']) {
      final user = (await repository.usersByRole(role)).first;
      final oldName = user.name;
      expect(await repository.verifyOwnPassword(user, 'demo123'), isTrue);
      final renamed = await repository.updateOwnName(
        actor: user,
        name: '$oldName Diperbarui',
      );
      expect(renamed.name, '$oldName Diperbarui');

      await repository.changeOwnPassword(
        actor: renamed,
        currentPassword: 'demo123',
        newPassword: 'password-baru-$role',
      );
      expect(await repository.login(user.email, 'demo123'), isNull);
      expect(
        await repository.login(user.email, 'password-baru-$role'),
        isNotNull,
      );
    }
  });

  test('foto profil tervalidasi dan tersimpan pada cache lokal', () async {
    await repository.seed();
    final mother = (await repository.usersByRole('IBU_HAMIL')).first;
    final bytes = Uint8List.fromList([0x89, 0x50, 0x4e, 0x47]);
    await repository.saveProfilePhoto(
      actor: mother,
      bytes: bytes,
      mimeType: 'image/png',
    );
    expect(await repository.profilePhotoFor(mother.id), bytes);
    expect(
      () => repository.saveProfilePhoto(
        actor: mother,
        bytes: bytes,
        mimeType: 'image/gif',
      ),
      throwsArgumentError,
    );
    expect(
      () => repository.saveProfilePhoto(
        actor: mother,
        bytes: Uint8List(5 * 1024 * 1024 + 1),
        mimeType: 'image/jpeg',
      ),
      throwsArgumentError,
    );
  });

  test('admin lokal tidak dapat membuat role istimewa tanpa server', () async {
    final state = AppState(repository);
    addTearDown(state.dispose);
    await state.initialize();
    expect(await state.login('admin@sipbumil.id', 'demo123'), isTrue);

    expect(
      () => state.adminCreateUser(
        name: 'Bidan Tanpa Server',
        email: 'bidan.tanpa.server@example.test',
        password: 'password-aman',
        role: 'BIDAN',
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('fungsi server yang aman'),
        ),
      ),
    );
    expect(
      await repository.userByEmail('bidan.tanpa.server@example.test'),
      isNull,
    );
  });

  test('pengajuan janji tersimpan dengan status menunggu', () async {
    await repository.seed();
    final mother = (await repository.usersByRole('IBU_HAMIL')).first;
    final midwife = (await repository.usersByRole('BIDAN')).first;
    await repository.addAppointment(
      actor: mother,
      motherId: mother.id,
      midwifeId: midwife.id,
      at: DateTime(2030, 1, 2, 9),
      purpose: 'Pemeriksaan rutin',
    );
    final items = await repository.appointmentsFor(mother);
    expect(
      items.any(
        (a) => a.purpose == 'Pemeriksaan rutin' && a.status == 'PENDING',
      ),
      isTrue,
    );
    final logs = await repository.activityLogs();
    expect(
      logs.any(
        (log) => log.category == 'Janji Temu' && log.actorName == mother.name,
      ),
      isTrue,
    );
  });

  test(
    'admin dapat melakukan CRUD pengguna dan seluruh aksi diaudit',
    () async {
      await repository.seed();
      final admin = (await repository.usersByRole('ADMIN')).first;
      final created = await repository.createUser(
        actor: admin,
        name: 'Bidan Pengganti',
        email: 'pengganti@sipbumil.id',
        password: 'rahasia123',
        role: 'BIDAN',
      );
      final updated = await repository.updateUser(
        actor: admin,
        target: created,
        name: 'Bidan Wabula Baru',
        email: 'baru@sipbumil.id',
        role: 'BIDAN',
      );
      expect(updated.name, 'Bidan Wabula Baru');
      await repository.deleteUser(actor: admin, target: updated);
      expect(
        (await repository.allUsers())
            .singleWhere((user) => user.email == 'baru@sipbumil.id')
            .isActive,
        isFalse,
      );
      final actions = (await repository.activityLogs())
          .where((log) => log.category == 'Pengguna')
          .map((log) => log.action)
          .toSet();
      expect(actions, containsAll({'Tambah', 'Ubah', 'Nonaktifkan'}));
    },
  );

  test(
    'admin dapat melakukan CRUD artikel dan jejak audit tidak menyimpan isi artikel',
    () async {
      await repository.seed();
      final admin = (await repository.usersByRole('ADMIN')).first;
      final article = await repository.addArticle(
        actor: admin,
        title: 'Panduan Pelayanan Baru',
        summary: 'Ringkasan panduan pelayanan yang aman.',
        content: 'Isi panjang artikel hanya tersimpan pada tabel artikel.',
        trimester: 'Semua',
      );
      await repository.updateArticle(
        actor: admin,
        article: article,
        title: 'Panduan Pelayanan Diperbarui',
        summary: article.summary,
        content: article.content,
        trimester: 'Trimester 1',
      );
      await repository.deleteArticle(actor: admin, article: article);
      expect(
        (await repository.articlesAll()).any((item) => item.id == article.id),
        isFalse,
      );
      final logs = (await repository.activityLogs())
          .where((log) => log.category == 'Artikel')
          .toList();
      expect(
        logs.map((log) => log.action),
        containsAll({'Tambah', 'Ubah', 'Arsipkan'}),
      );
      expect(
        logs.any((log) => log.description.contains(article.content)),
        isFalse,
      );
    },
  );

  test(
    'admin mengelola assignment dan data master dengan soft delete',
    () async {
      await repository.seed();
      final admin = (await repository.usersByRole('ADMIN')).first;
      final mother = (await repository.usersByRole('IBU_HAMIL')).first;
      final secondMidwife = await repository.createUser(
        actor: admin,
        name: 'Bidan Assignment Admin',
        email: 'bidan.assignment.admin@sipbumil.id',
        password: 'rahasia123',
        role: 'BIDAN',
      );

      final assignment = await repository.createAssignment(
        actor: admin,
        motherId: mother.id,
        midwifeId: secondMidwife.id,
      );
      expect(assignment.status, 'AKTIF');
      expect(
        (await repository.mothersFor(secondMidwife)).map((user) => user.id),
        contains(mother.id),
      );
      await expectLater(
        repository.createAssignment(
          actor: admin,
          motherId: mother.id,
          midwifeId: secondMidwife.id,
        ),
        throwsStateError,
      );
      expect(
        (await repository.notificationsFor(secondMidwife.id)).any(
          (notification) =>
              notification.title == 'Assignment pendampingan baru',
        ),
        isTrue,
      );

      await repository.endAssignment(actor: admin, assignment: assignment);
      expect(await repository.mothersFor(secondMidwife), isEmpty);
      final ended = (await repository.assignmentsForAdmin(
        admin,
      )).firstWhere((row) => row.id == assignment.id);
      expect(ended.status, 'SELESAI');
      expect(ended.endedAt, isNotNull);
      await repository.deleteAssignment(actor: admin, assignment: ended);
      expect(
        (await repository.assignmentsForAdmin(admin)).map((row) => row.id),
        isNot(contains(assignment.id)),
      );

      final setting = await repository.createMasterSetting(
        actor: admin,
        key: 'anc_reminder_days',
        value: '3',
        valueType: 'INTEGER',
      );
      expect(await repository.setting('anc_reminder_days'), '3');
      await repository.updateMasterSetting(
        actor: admin,
        setting: setting,
        value: 'true',
        valueType: 'BOOLEAN',
      );
      expect(await repository.setting('anc_reminder_days'), 'true');
      expect(
        () => repository.createMasterSetting(
          actor: admin,
          key: 'invalid_json',
          value: '{rusak',
          valueType: 'JSON',
        ),
        throwsArgumentError,
      );
      final updatedSetting = (await repository.masterSettings(
        admin,
      )).firstWhere((row) => row.id == setting.id);
      await repository.deleteMasterSetting(
        actor: admin,
        setting: updatedSetting,
      );
      expect(await repository.setting('anc_reminder_days'), isNull);
      expect(
        (await repository.activityLogs())
            .where(
              (log) =>
                  log.category == 'Assignment' || log.category == 'Data Master',
            )
            .length,
        greaterThanOrEqualTo(6),
      );
    },
  );

  test('admin hanya membaca dan tidak dapat mengubah hasil medis', () async {
    await repository.seed();
    final admin = (await repository.usersByRole('ADMIN')).first;
    final mother = (await repository.usersByRole('IBU_HAMIL')).first;
    final checkup = (await repository.checkupsFor(admin)).first;
    final schedule = (await repository.ancSchedulesFor(admin)).first;
    final referral = (await repository.referralsFor(admin)).first;
    final pregnancy = await repository.pregnancyFor(admin, mother.id);
    final checkupCount = (await repository.checkupsFor(admin)).length;
    final ancCount = (await repository.ancSchedulesFor(admin)).length;
    final referralCount = (await repository.referralsFor(admin)).length;
    final futureDay = DateTime.now().add(const Duration(days: 20));
    final serviceTime = DateTime(
      futureDay.year,
      futureDay.month,
      futureDay.day,
      10,
    );

    await expectLater(
      repository.addCheckup(
        actor: admin,
        motherId: mother.id,
        midwifeId: admin.id,
        weeks: checkup.gestationalWeeks,
        notes: 'Admin tidak boleh mencatat hasil medis.',
      ),
      throwsStateError,
    );
    await expectLater(
      repository.correctCheckup(
        actor: admin,
        checkup: checkup,
        weeks: checkup.gestationalWeeks + 1,
        notes: 'Admin tidak boleh mengoreksi hasil medis.',
        reason: 'Percobaan Admin',
      ),
      throwsStateError,
    );
    await expectLater(
      repository.addAncSchedule(
        actor: admin,
        motherId: mother.id,
        scheduledAt: serviceTime,
        label: 'Tidak boleh dibuat Admin',
      ),
      throwsStateError,
    );
    await expectLater(
      repository.updateAncStatus(
        actor: admin,
        schedule: schedule,
        status: 'SELESAI',
      ),
      throwsStateError,
    );
    await expectLater(
      repository.addReferral(
        actor: admin,
        motherId: mother.id,
        facility: 'Fasilitas tidak sah',
        reason: 'Admin bukan pengambil keputusan klinis',
        priority: 'NORMAL',
      ),
      throwsStateError,
    );
    await expectLater(
      repository.updateReferralDraft(
        actor: admin,
        referral: referral,
        facility: referral.destinationFacility,
        reason: referral.reason,
        priority: referral.priority,
      ),
      throwsStateError,
    );
    await expectLater(
      repository.completePregnancy(
        actor: admin,
        profile: pregnancy!,
        deliveryOutcome: 'Tidak boleh diubah Admin',
        motherStatus: 'Tidak boleh diubah Admin',
        followUpAt: serviceTime,
      ),
      throwsStateError,
    );

    expect((await repository.checkupsFor(admin)).length, checkupCount);
    expect((await repository.ancSchedulesFor(admin)).length, ancCount);
    expect((await repository.referralsFor(admin)).length, referralCount);
    expect((await repository.pregnancyFor(admin, mother.id))!.isActive, isTrue);
  });

  test(
    'seluruh mutasi administratif menghasilkan audit tanpa secret',
    () async {
      await repository.seed();
      final admin = (await repository.usersByRole('ADMIN')).first;
      const passwordSecret = 'sandi-audit-unik';
      const articleSecret = 'ISI_ARTIKEL_TIDAK_BOLEH_MASUK_AUDIT';
      const settingSecret = 'NILAI_MASTER_TIDAK_BOLEH_MASUK_AUDIT';

      final account = await repository.createUser(
        actor: admin,
        name: 'Akun Audit Admin',
        email: 'akun.audit.admin@sipbumil.id',
        password: passwordSecret,
        role: 'IBU_HAMIL',
      );
      final updatedAccount = await repository.updateUser(
        actor: admin,
        target: account,
        name: 'Akun Audit Diperbarui',
        email: account.email,
        role: account.role,
        newPassword: '$passwordSecret-baru',
      );
      await repository.deleteUser(actor: admin, target: updatedAccount);

      final assignmentMother = await repository.createUser(
        actor: admin,
        name: 'Ibu Audit Assignment',
        email: 'ibu.audit.assignment@sipbumil.id',
        password: passwordSecret,
        role: 'IBU_HAMIL',
      );
      final assignmentMidwife = await repository.createUser(
        actor: admin,
        name: 'Bidan Audit Assignment',
        email: 'bidan.audit.assignment@sipbumil.id',
        password: passwordSecret,
        role: 'BIDAN',
      );
      final assignment = await repository.createAssignment(
        actor: admin,
        motherId: assignmentMother.id,
        midwifeId: assignmentMidwife.id,
      );
      await repository.endAssignment(actor: admin, assignment: assignment);
      final endedAssignment = (await repository.assignmentsForAdmin(
        admin,
      )).firstWhere((row) => row.id == assignment.id);
      await repository.deleteAssignment(
        actor: admin,
        assignment: endedAssignment,
      );

      final article = await repository.addArticle(
        actor: admin,
        title: 'Artikel Audit Administratif',
        summary: 'Ringkasan artikel untuk pengujian audit administratif.',
        content: articleSecret,
        trimester: 'Semua',
      );
      await repository.updateArticle(
        actor: admin,
        article: article,
        title: 'Artikel Audit Diperbarui',
        summary: article.summary,
        content: '$articleSecret-DIPERBARUI',
        trimester: article.trimester,
      );
      final updatedArticle = (await repository.articlesAll()).firstWhere(
        (row) => row.id == article.id,
      );
      await repository.deleteArticle(actor: admin, article: updatedArticle);

      final setting = await repository.createMasterSetting(
        actor: admin,
        key: 'audit_test_value',
        value: settingSecret,
        valueType: 'STRING',
      );
      await repository.updateMasterSetting(
        actor: admin,
        setting: setting,
        value: '$settingSecret-DIPERBARUI',
        valueType: 'STRING',
      );
      final updatedSetting = (await repository.masterSettings(
        admin,
      )).firstWhere((row) => row.id == setting.id);
      await repository.deleteMasterSetting(
        actor: admin,
        setting: updatedSetting,
      );
      await repository.setSetting(
        actor: admin,
        key: 'audit_mode',
        value: settingSecret,
      );
      await repository.addBackupHistory(
        actor: admin,
        fileName: 'audit-test.sipbackup',
        operation: 'BACKUP',
        checksum: 'checksum-audit-test',
        sizeBytes: 128,
        status: 'BERHASIL',
      );
      await repository.importDemoData(admin);

      final logs = (await repository.activityLogs())
          .where((log) => log.actorId == admin.id)
          .toList();
      final actionKeys = logs
          .map((log) => '${log.category}|${log.action}')
          .toSet();
      expect(
        actionKeys,
        containsAll({
          'Pengguna|Tambah',
          'Pengguna|Ubah',
          'Pengguna|Nonaktifkan',
          'Assignment|Tambah',
          'Assignment|Akhiri',
          'Assignment|Arsipkan',
          'Artikel|Tambah',
          'Artikel|Ubah',
          'Artikel|Arsipkan',
          'Data Master|Tambah',
          'Data Master|Ubah',
          'Data Master|Arsipkan',
          'Pengaturan|Ubah',
          'Data|BACKUP',
          'Data|Import demo',
        }),
      );
      expect(logs.every((log) => log.actorRole == 'ADMIN'), isTrue);
      final descriptions = logs.map((log) => log.description).join('\n');
      expect(descriptions, isNot(contains(passwordSecret)));
      expect(descriptions, isNot(contains(articleSecret)));
      expect(descriptions, isNot(contains(settingSecret)));
    },
  );

  test('password menggunakan PBKDF2 bersalt dan login dibatasi', () async {
    await repository.seed();
    final mother = (await repository.usersByRole('IBU_HAMIL')).first;
    expect(mother.passwordSalt, isNotNull);
    expect(mother.passwordHash, isNot('demo123'));
    for (var i = 0; i < 5; i++) {
      expect(await repository.login(mother.email, 'salah'), isNull);
    }
    expect(await repository.login(mother.email, 'demo123'), isNull);
    final refreshed = (await repository.usersByRole('IBU_HAMIL')).first;
    expect(refreshed.lockedUntil, isNotNull);
  });

  test('transaksi janji temu mencegah benturan slot bidan', () async {
    await repository.seed();
    final mother = (await repository.usersByRole('IBU_HAMIL')).first;
    final midwife = (await repository.usersByRole('BIDAN')).first;
    final occupied = (await repository.appointmentsFor(mother)).first;
    expect(
      () => repository.addAppointment(
        actor: mother,
        motherId: mother.id,
        midwifeId: midwife.id,
        at: occupied.requestedAt,
        purpose: 'Jadwal bentrok',
      ),
      throwsStateError,
    );
  });

  test(
    'hanya bidan penerima dengan assignment aktif dapat memproses janji',
    () async {
      await repository.seed();
      final admin = (await repository.usersByRole('ADMIN')).first;
      final mother = (await repository.usersByRole('IBU_HAMIL')).first;
      final designatedMidwife = (await repository.usersByRole('BIDAN')).first;
      final pending = (await repository.appointmentsFor(
        mother,
      )).firstWhere((appointment) => appointment.status == 'PENDING');
      final otherMidwife = await repository.createUser(
        actor: admin,
        name: 'Bidan Bukan Penerima',
        email: 'bidan.bukan.penerima@sipbumil.id',
        password: 'rahasia123',
        role: 'BIDAN',
      );
      final pregnancy = await repository.pregnancyFor(admin, mother.id);
      await database
          .into(database.pregnancyAssignments)
          .insert(
            PregnancyAssignmentsCompanion.insert(
              pregnancyId: pregnancy!.id,
              midwifeId: otherMidwife.id,
            ),
          );

      expect(await repository.appointmentsFor(otherMidwife), isEmpty);
      expect(
        () => repository.updateAppointment(
          actor: otherMidwife,
          id: pending.id,
          status: 'APPROVED',
        ),
        throwsStateError,
      );

      await repository.updateAppointment(
        actor: designatedMidwife,
        id: pending.id,
        status: 'APPROVED',
      );
      final processed = (await repository.appointmentsFor(
        designatedMidwife,
      )).firstWhere((appointment) => appointment.id == pending.id);
      expect(processed.status, 'APPROVED');
      expect(processed.updatedBy, designatedMidwife.id);
      expect(
        () => repository.updateAppointment(
          actor: designatedMidwife,
          id: pending.id,
          status: 'REJECTED',
          reason: 'Tidak boleh setelah disetujui',
        ),
        throwsStateError,
      );
      expect(
        (await database.select(database.appointmentEvents).get()).any(
          (event) =>
              event.appointmentId == pending.id &&
              event.fromStatus == 'PENDING' &&
              event.toStatus == 'APPROVED',
        ),
        isTrue,
      );
      expect(
        (await repository.notificationsFor(mother.id)).any(
          (notification) =>
              notification.title == 'Status janji temu berubah' &&
              notification.message.contains('APPROVED'),
        ),
        isTrue,
      );
      expect(
        (await repository.activityLogs()).any(
          (log) =>
              log.actorId == designatedMidwife.id &&
              log.category == 'Janji Temu' &&
              log.action == 'Ubah status',
        ),
        isTrue,
      );
    },
  );

  test('bidan ditolak mengubah data medis ibu yang tidak ditugaskan', () async {
    await repository.seed();
    final admin = (await repository.usersByRole('ADMIN')).first;
    final midwife = (await repository.usersByRole('BIDAN')).first;
    final otherMother = await repository.createUser(
      actor: admin,
      name: 'Ibu Demo Lain',
      email: 'ibu.lain@sipbumil.id',
      password: 'rahasia123',
      role: 'IBU_HAMIL',
    );
    expect(
      () => repository.addCheckup(
        actor: midwife,
        motherId: otherMother.id,
        midwifeId: midwife.id,
        weeks: 12,
        notes: 'Tidak boleh tersimpan',
      ),
      throwsStateError,
    );
  });

  test(
    'bidan dapat melihat dan mengoreksi pemeriksaan seluruh ibu dampingannya',
    () async {
      await repository.seed();
      final admin = (await repository.usersByRole('ADMIN')).first;
      final mother = (await repository.usersByRole('IBU_HAMIL')).first;
      final secondMidwife = await repository.createUser(
        actor: admin,
        name: 'Bidan Pendamping Kedua',
        email: 'bidan.kedua@sipbumil.id',
        password: 'rahasia123',
        role: 'BIDAN',
      );
      final pregnancy = await repository.pregnancyFor(admin, mother.id);
      await database
          .into(database.pregnancyAssignments)
          .insert(
            PregnancyAssignmentsCompanion.insert(
              pregnancyId: pregnancy!.id,
              midwifeId: secondMidwife.id,
            ),
          );

      final visible = await repository.checkupsFor(secondMidwife);
      expect(visible, isNotEmpty);
      final original = visible.first;
      await repository.correctCheckup(
        actor: secondMidwife,
        checkup: original,
        weeks: original.gestationalWeeks + 1,
        notes: 'Koreksi berdasarkan catatan pemeriksaan fisik.',
        reason: 'Penyesuaian catatan sumber',
      );

      final corrected = (await repository.checkupsFor(secondMidwife)).first;
      expect(corrected.status, 'Dikoreksi');
      expect(corrected.updatedBy, secondMidwife.id);
      expect(corrected.correctionReason, 'Penyesuaian catatan sumber');
      expect(corrected.id, isNot(original.id));
      expect(corrected.revisionOfId, original.id);
      expect(corrected.revisionNumber, original.revisionNumber + 1);
      final immutableOriginal = await (database.select(
        database.checkups,
      )..where((row) => row.id.equals(original.id))).getSingle();
      expect(immutableOriginal.gestationalWeeks, original.gestationalWeeks);
      expect(immutableOriginal.notes, original.notes);
      expect(immutableOriginal.isActive, isFalse);
      expect(immutableOriginal.supersededAt, isNotNull);
      expect(
        (await repository.activityLogs()).any(
          (log) =>
              log.actorId == secondMidwife.id &&
              log.category == 'Pemeriksaan' &&
              log.action == 'Koreksi',
        ),
        isTrue,
      );
    },
  );

  test(
    'bidan hanya mengelola jadwal ANC ibu dengan assignment aktif',
    () async {
      await repository.seed();
      final admin = (await repository.usersByRole('ADMIN')).first;
      final mother = (await repository.usersByRole('IBU_HAMIL')).first;
      final secondMidwife = await repository.createUser(
        actor: admin,
        name: 'Bidan ANC Kedua',
        email: 'bidan.anc.kedua@sipbumil.id',
        password: 'rahasia123',
        role: 'BIDAN',
      );
      final original = (await repository.ancSchedulesFor(admin)).first;
      final rescheduledAt = DateTime.now().add(const Duration(days: 30));
      final serviceTime = DateTime(
        rescheduledAt.year,
        rescheduledAt.month,
        rescheduledAt.day,
        10,
      );

      expect(
        () => repository.updateAncSchedule(
          actor: secondMidwife,
          schedule: original,
          scheduledAt: serviceTime,
          label: 'ANC dijadwalkan ulang',
          status: 'DIJADWALKAN_ULANG',
          notes: 'Penyesuaian jadwal layanan.',
        ),
        throwsStateError,
      );

      final pregnancy = await repository.pregnancyFor(admin, mother.id);
      await database
          .into(database.pregnancyAssignments)
          .insert(
            PregnancyAssignmentsCompanion.insert(
              pregnancyId: pregnancy!.id,
              midwifeId: secondMidwife.id,
            ),
          );
      expect(await repository.ancSchedulesFor(secondMidwife), isNotEmpty);

      await repository.updateAncSchedule(
        actor: secondMidwife,
        schedule: original,
        scheduledAt: serviceTime,
        label: 'ANC dijadwalkan ulang',
        status: 'DIJADWALKAN_ULANG',
        notes: 'Penyesuaian jadwal layanan.',
      );

      final updated = (await repository.ancSchedulesFor(secondMidwife)).first;
      expect(updated.scheduledAt, serviceTime);
      expect(updated.status, 'DIJADWALKAN_ULANG');
      expect(updated.updatedBy, secondMidwife.id);
      expect(
        (await repository.activityLogs()).any(
          (log) =>
              log.actorId == secondMidwife.id &&
              log.category == 'ANC' &&
              log.action == 'Jadwalkan ulang',
        ),
        isTrue,
      );
      expect(
        (await repository.notificationsFor(
          mother.id,
        )).any((notification) => notification.title == 'Jadwal ANC diperbarui'),
        isTrue,
      );
    },
  );

  test('bidan hanya mengelola rujukan ibu dengan assignment aktif', () async {
    await repository.seed();
    final admin = (await repository.usersByRole('ADMIN')).first;
    final mother = (await repository.usersByRole('IBU_HAMIL')).first;
    final originalMidwife = (await repository.usersByRole('BIDAN')).first;
    final draft = await repository.addReferral(
      actor: originalMidwife,
      motherId: mother.id,
      facility: 'Puskesmas Wabula',
      reason: 'Evaluasi lanjutan oleh tenaga kesehatan',
      priority: 'NORMAL',
    );
    final secondMidwife = await repository.createUser(
      actor: admin,
      name: 'Bidan Rujukan Kedua',
      email: 'bidan.rujukan.kedua@sipbumil.id',
      password: 'rahasia123',
      role: 'BIDAN',
    );

    expect(await repository.referralsFor(secondMidwife), isEmpty);
    expect(
      () => repository.updateReferralStatus(
        actor: secondMidwife,
        referral: draft,
        status: 'DIKIRIM',
      ),
      throwsStateError,
    );

    final pregnancy = await repository.pregnancyFor(admin, mother.id);
    await database
        .into(database.pregnancyAssignments)
        .insert(
          PregnancyAssignmentsCompanion.insert(
            pregnancyId: pregnancy!.id,
            midwifeId: secondMidwife.id,
          ),
        );
    expect(
      (await repository.referralsFor(secondMidwife)).map((item) => item.id),
      contains(draft.id),
    );

    final edited = await repository.updateReferralDraft(
      actor: secondMidwife,
      referral: draft,
      facility: 'RSUD Kabupaten',
      reason: 'Evaluasi lanjutan berdasarkan keputusan bidan',
      priority: 'SEGERA',
      notes: 'Draft telah ditinjau ulang.',
    );
    expect(edited.destinationFacility, 'RSUD Kabupaten');
    expect(edited.updatedBy, secondMidwife.id);

    await repository.updateReferralStatus(
      actor: secondMidwife,
      referral: edited,
      status: 'DIKIRIM',
      notes: 'Dikirim ke fasilitas tujuan.',
    );
    final sent = (await repository.referralsFor(
      secondMidwife,
    )).firstWhere((item) => item.id == draft.id);
    expect(sent.status, 'DIKIRIM');
    expect(
      () => repository.updateReferralDraft(
        actor: secondMidwife,
        referral: sent,
        facility: 'Tidak boleh berubah',
        reason: sent.reason,
        priority: sent.priority,
      ),
      throwsStateError,
    );
    expect(
      () => repository.updateReferralStatus(
        actor: secondMidwife,
        referral: sent,
        status: 'SELESAI',
      ),
      throwsStateError,
    );
    expect(
      (await database.select(database.referralEvents).get()).any(
        (event) =>
            event.referralId == draft.id &&
            event.fromStatus == 'DRAFT' &&
            event.toStatus == 'DIKIRIM',
      ),
      isTrue,
    );
    expect(
      (await repository.notificationsFor(mother.id)).any(
        (notification) =>
            notification.title == 'Status rujukan berubah' &&
            notification.message.contains('DIKIRIM'),
      ),
      isTrue,
    );
    expect(
      (await repository.activityLogs()).any(
        (log) =>
            log.actorId == secondMidwife.id &&
            log.category == 'Rujukan' &&
            log.action == 'Ubah status',
      ),
      isTrue,
    );
  });

  test('bidan hanya dapat mengakses chat yang melibatkannya', () async {
    await repository.seed();
    final admin = (await repository.usersByRole('ADMIN')).first;
    final mother = (await repository.usersByRole('IBU_HAMIL')).first;
    final secondMidwife = await repository.createUser(
      actor: admin,
      name: 'Bidan Chat Kedua',
      email: 'bidan.chat.kedua@sipbumil.id',
      password: 'rahasia123',
      role: 'BIDAN',
    );

    await expectLater(
      repository.messagesFor(secondMidwife, mother.id),
      throwsStateError,
    );
    await expectLater(
      repository.sendMessage(
        actor: secondMidwife,
        to: mother.id,
        body: 'Pesan ini tidak boleh terkirim.',
      ),
      throwsStateError,
    );
    await expectLater(
      repository.markConversationRead(secondMidwife, mother.id),
      throwsStateError,
    );
    await expectLater(
      repository.messagesFor(admin, mother.id),
      throwsStateError,
    );

    final pregnancy = await repository.pregnancyFor(admin, mother.id);
    final assignmentId = await database
        .into(database.pregnancyAssignments)
        .insert(
          PregnancyAssignmentsCompanion.insert(
            pregnancyId: pregnancy!.id,
            midwifeId: secondMidwife.id,
          ),
        );

    await repository.sendMessage(
      actor: mother,
      to: secondMidwife.id,
      body: 'Pesan untuk bidan pendamping kedua.',
    );
    expect(await repository.unreadMessages(secondMidwife), 1);
    expect(
      (await repository.messagesFor(secondMidwife, mother.id)).single.body,
      'Pesan untuk bidan pendamping kedua.',
    );
    await repository.markConversationRead(secondMidwife, mother.id);
    expect(await repository.unreadMessages(secondMidwife), 0);

    await repository.sendMessage(
      actor: mother,
      to: secondMidwife.id,
      body: 'Pesan belum dibaca sebelum assignment berakhir.',
    );
    expect(await repository.unreadMessages(secondMidwife), 1);
    await (database.update(
      database.pregnancyAssignments,
    )..where((assignment) => assignment.id.equals(assignmentId))).write(
      PregnancyAssignmentsCompanion(
        status: const Value('SELESAI'),
        endedAt: Value(DateTime.now()),
      ),
    );

    expect(await repository.unreadMessages(secondMidwife), 0);
    await expectLater(
      repository.messagesFor(secondMidwife, mother.id),
      throwsStateError,
    );
    await expectLater(
      repository.sendMessage(
        actor: secondMidwife,
        to: mother.id,
        body: 'Tidak boleh terkirim setelah assignment berakhir.',
      ),
      throwsStateError,
    );
    await expectLater(
      repository.markConversationRead(secondMidwife, mother.id),
      throwsStateError,
    );
  });

  test('ANC, rujukan, dan laporan berasal dari database aktual', () async {
    await repository.seed();
    final mother = (await repository.usersByRole('IBU_HAMIL')).first;
    final midwife = (await repository.usersByRole('BIDAN')).first;
    final date = DateTime.now().add(const Duration(days: 15));
    await repository.addAncSchedule(
      actor: midwife,
      motherId: mother.id,
      scheduledAt: DateTime(date.year, date.month, date.day, 9),
      label: 'ANC Test',
    );
    await repository.addReferral(
      actor: midwife,
      motherId: mother.id,
      facility: 'Fasilitas Demo',
      reason: 'Keputusan pengujian oleh bidan',
      priority: 'NORMAL',
    );
    final report = await repository.reportSummary(midwife);
    expect(report['upcomingAnc'], greaterThanOrEqualTo(1));
    expect((report['referrals'] as Map)['DRAFT'], 1);
  });

  test(
    'backup terenkripsi dapat memulihkan snapshot dan memverifikasi sandi',
    () async {
      await repository.seed();
      final admin = (await repository.usersByRole('ADMIN')).first;
      final service = SecureDataService(repository, backupIterations: 100);
      final backup = await service.encodeEncryptedBackup(admin, 'backup-kuat');
      await repository.createUser(
        actor: admin,
        name: 'Pengguna Setelah Backup',
        email: 'setelah@backup.id',
        password: 'rahasia123',
        role: 'BIDAN',
      );
      await service.restoreEncryptedBackup(admin, backup, 'backup-kuat');
      expect(
        (await repository.allUsers()).any(
          (user) => user.email == 'setelah@backup.id',
        ),
        isFalse,
      );
      expect(
        () => service.restoreEncryptedBackup(admin, backup, 'sandi-salah'),
        throwsStateError,
      );
    },
  );

  testWidgets('admin melihat kontrol CRUD dan halaman aktivitas pada desktop', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await repository.seed();
    final state = AppState(repository)
      ..currentUser = (await repository.usersByRole('ADMIN')).first;
    await tester.pumpWidget(SipBumilApp(state: state));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Data klinis bersifat read-only untuk Admin'),
      findsOneWidget,
    );

    await tester.tap(find.text('Pengguna'));
    await tester.pumpAndSettle();
    expect(find.text('Pengguna Baru'), findsOneWidget);
    expect(find.byTooltip('Ubah pengguna'), findsWidgets);

    await tester.tap(find.text('Master & Assignment'));
    await tester.pumpAndSettle();
    expect(find.text('Assignment Baru'), findsOneWidget);
    expect(find.text('Assignment'), findsWidgets);
    expect(find.text('Data Master'), findsOneWidget);

    await tester.tap(find.text('Aktivitas'));
    await tester.pumpAndSettle();
    expect(find.text('Aktivitas Sistem'), findsOneWidget);
    expect(
      find.text('Jejak audit seluruh aksi pengguna dan perubahan data.'),
      findsOneWidget,
    );
    final navigationAudit = await repository.activityLogs();
    expect(
      navigationAudit.any(
        (log) => log.description == 'Membuka halaman Master & Assignment.',
      ),
      isTrue,
    );
    expect(
      navigationAudit.any(
        (log) => log.description == 'Membuka halaman Aktivitas.',
      ),
      isTrue,
    );
  });

  testWidgets('profil ibu dan bidan menyediakan pengaturan akun mandiri', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await repository.seed();

    for (final role in ['IBU_HAMIL', 'BIDAN']) {
      final state = AppState(repository)
        ..currentUser = (await repository.usersByRole(role)).first
        ..selectedTab = 4;
      await tester.pumpWidget(SipBumilApp(state: state));
      await tester.pumpAndSettle();
      expect(find.text('Ubah foto profil'), findsOneWidget);
      expect(find.text('Ubah nama'), findsOneWidget);
      expect(find.text('Ubah kata sandi'), findsOneWidget);

      await tester.tap(find.text('Ubah kata sandi'));
      await tester.pumpAndSettle();
      expect(find.text('Kata sandi saat ini'), findsOneWidget);
      expect(find.text('Ulangi kata sandi baru'), findsOneWidget);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
    }
  });
}
