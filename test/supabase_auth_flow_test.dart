import 'dart:async';

import 'package:drift/native.dart';
import 'package:drift/drift.dart' as drift;
import 'package:flutter_test/flutter_test.dart';
import 'package:sip_bumil_flutter/data/app_database.dart';
import 'package:sip_bumil_flutter/data/app_repository.dart';
import 'package:sip_bumil_flutter/services/online_auth_service.dart';
import 'package:sip_bumil_flutter/state/app_state.dart';

class _FakeOnlineAuth implements OnlineAuthService {
  _FakeOnlineAuth(
    this.result, {
    this.restoredIdentity,
    this.restoreUnavailable = false,
    this.signInError,
    this.registrationResult = const OnlineRegistrationResult(
      created: false,
      confirmationRequired: false,
    ),
  });

  final OnlineAuthResult result;
  OnlineIdentity? restoredIdentity;
  final bool restoreUnavailable;
  final Object? signInError;
  final OnlineRegistrationResult registrationResult;
  int signInCalls = 0;
  int adminCreateCalls = 0;
  int adminActivateCalls = 0;
  int resetRequestCalls = 0;
  int updatePasswordCalls = 0;
  int signOutCalls = 0;
  int resendVerificationCalls = 0;
  String? requestedResetEmail;
  String? updatedPassword;
  final recoveryController = StreamController<void>.broadcast();
  final tokenRefreshController = StreamController<OnlineIdentity?>.broadcast();
  final emailVerifiedController = StreamController<OnlineIdentity?>.broadcast();
  final sessionEndedController = StreamController<void>.broadcast();

  @override
  Future<void> adminCreateUser({
    required String name,
    required String email,
    required String password,
    required String role,
  }) async {
    adminCreateCalls++;
  }

  @override
  Future<void> adminActivateLocalUser({
    required String name,
    required String email,
    required String role,
  }) async {
    adminActivateCalls++;
  }

  @override
  Future<void> adminDeleteUser(String email) async {}

  @override
  Future<void> adminUpdateUser({
    required String currentEmail,
    required String name,
    required String email,
    required String role,
    String? newPassword,
  }) async {}

  @override
  bool get configured => true;

  @override
  String? get initializationError => null;

  @override
  String get providerLabel => 'Supabase Auth';

  @override
  DateTime? get sessionExpiresAt => DateTime(2030, 1, 1, 12);

  @override
  bool get lastRestoreWasUnavailable => restoreUnavailable;

  @override
  Stream<OnlineIdentity?> get emailVerifiedEvents =>
      emailVerifiedController.stream;

  @override
  Stream<void> get passwordRecoveryEvents => recoveryController.stream;

  @override
  Stream<void> get sessionEndedEvents => sessionEndedController.stream;

  @override
  Stream<OnlineIdentity?> get tokenRefreshEvents =>
      tokenRefreshController.stream;

  @override
  Future<OnlineActionResult> requestPasswordReset(String email) async {
    resetRequestCalls++;
    requestedResetEmail = email;
    return const OnlineActionResult(success: true);
  }

  @override
  Future<OnlineActionResult> resendEmailVerification(String email) async {
    resendVerificationCalls++;
    return const OnlineActionResult(success: true);
  }

  @override
  Future<OnlineIdentity?> restoreIdentity() async => restoredIdentity;

  @override
  Future<OnlineAuthResult> signIn(String email, String password) async {
    signInCalls++;
    if (signInError != null) throw signInError!;
    return result;
  }

  @override
  Future<void> signOut() async {
    signOutCalls++;
  }

  @override
  Future<OnlineRegistrationResult> signUp(
    String name,
    String email,
    String password,
  ) async => registrationResult;

  @override
  Future<OnlineActionResult> updatePassword(String newPassword) async {
    updatePasswordCalls++;
    updatedPassword = newPassword;
    return const OnlineActionResult(success: true);
  }

  Future<void> close() async {
    await recoveryController.close();
    await tokenRefreshController.close();
    await emailVerifiedController.close();
    await sessionEndedController.close();
  }
}

void main() {
  test(
    'identitas dan peran Supabase menjadi sumber utama saat login',
    () async {
      final database = AppDatabase.forTesting(NativeDatabase.memory());
      final repository = AppRepository(database, passwordIterations: 100);
      final onlineAuth = _FakeOnlineAuth(
        const OnlineAuthResult(
          OnlineAuthOutcome.success,
          identity: OnlineIdentity(
            id: 'cloud-user-id',
            email: 'ibu@sipbumil.id',
            name: 'Nama dari Supabase',
            role: 'ADMIN',
          ),
        ),
      );
      final state = AppState(repository, onlineAuth: onlineAuth);
      addTearDown(() async {
        state.dispose();
        await database.close();
      });

      await state.initialize();
      expect(await state.login('ibu@sipbumil.id', 'password-cloud'), isTrue);

      expect(onlineAuth.signInCalls, 1);
      expect(state.onlineAuthActive, isTrue);
      expect(state.currentUser?.name, 'Nama dari Supabase');
      expect(state.currentUser?.role, 'ADMIN');
    },
  );

  test(
    'penolakan Supabase tidak dapat dibypass oleh kata sandi lokal',
    () async {
      final database = AppDatabase.forTesting(NativeDatabase.memory());
      final repository = AppRepository(database, passwordIterations: 100);
      final onlineAuth = _FakeOnlineAuth(
        const OnlineAuthResult(
          OnlineAuthOutcome.invalidCredentials,
          message: 'Kredensial Supabase ditolak.',
        ),
      );
      final state = AppState(repository, onlineAuth: onlineAuth);
      addTearDown(() async {
        state.dispose();
        await database.close();
      });

      await state.initialize();
      expect(await state.login('ibu@sipbumil.id', 'demo123'), isFalse);

      expect(onlineAuth.signInCalls, 1);
      expect(state.currentUser, isNull);
      expect(state.error, 'Kredensial Supabase ditolak.');
    },
  );

  test(
    'cache lokal hanya dipakai setelah validasi Supabase berhasil',
    () async {
      final database = AppDatabase.forTesting(NativeDatabase.memory());
      final repository = AppRepository(database, passwordIterations: 100);
      final validatingAuth = _FakeOnlineAuth(
        const OnlineAuthResult(
          OnlineAuthOutcome.success,
          identity: OnlineIdentity(
            id: 'validated-offline-id',
            email: 'ibu@sipbumil.id',
            name: 'Ibu Tervalidasi',
            role: 'IBU_HAMIL',
          ),
        ),
      );
      final validatingState = AppState(repository, onlineAuth: validatingAuth);
      await validatingState.initialize();
      expect(await validatingState.login('ibu@sipbumil.id', 'demo123'), isTrue);
      validatingState.dispose();

      final unavailableAuth = _FakeOnlineAuth(
        const OnlineAuthResult(
          OnlineAuthOutcome.unavailable,
          message: 'Jaringan terputus.',
        ),
      );
      final state = AppState(repository, onlineAuth: unavailableAuth);
      addTearDown(() async {
        state.dispose();
        await validatingAuth.close();
        await unavailableAuth.close();
        await database.close();
      });

      await state.initialize();
      expect(await state.login('ibu@sipbumil.id', 'demo123'), isTrue);

      expect(unavailableAuth.signInCalls, 1);
      expect(state.onlineAuthActive, isFalse);
      expect(state.offlineValidatedSession, isTrue);
      expect(state.authNotice, contains('Sesi tervalidasi'));
    },
  );

  test('akun seed yang belum divalidasi ditolak saat offline', () async {
    final database = AppDatabase.forTesting(NativeDatabase.memory());
    final repository = AppRepository(database, passwordIterations: 100);
    final onlineAuth = _FakeOnlineAuth(
      const OnlineAuthResult(OnlineAuthOutcome.unavailable),
    );
    final state = AppState(repository, onlineAuth: onlineAuth);
    addTearDown(() async {
      state.dispose();
      await onlineAuth.close();
      await database.close();
    });

    await state.initialize();
    expect(await state.login('ibu@sipbumil.id', 'demo123'), isFalse);

    expect(state.currentUser, isNull);
    expect(state.offlineValidatedSession, isFalse);
    expect(state.error, contains('sudah divalidasi Supabase'));
    final audit = await repository.activityLogs();
    expect(audit.any((row) => row.action == 'Mode offline ditolak'), isTrue);
  });

  test('grant offline yang kedaluwarsa tidak dapat digunakan', () async {
    final database = AppDatabase.forTesting(NativeDatabase.memory());
    final repository = AppRepository(database, passwordIterations: 100);
    addTearDown(database.close);
    await repository.seed();
    final validated = await repository.ensureOnlineUser(
      name: 'Ibu Grant Kedaluwarsa',
      email: 'ibu@sipbumil.id',
      role: 'IBU_HAMIL',
      password: 'demo123',
    );
    await (database.update(
      database.users,
    )..where((row) => row.id.equals(validated.id))).write(
      UsersCompanion(
        offlineAccessExpiresAt: drift.Value(
          DateTime.now().subtract(const Duration(minutes: 1)),
        ),
      ),
    );

    expect(
      await repository.loginOfflineValidated('ibu@sipbumil.id', 'demo123'),
      isNull,
    );
  });

  test(
    'sesi tervalidasi dipulihkan hanya ketika restore gagal karena jaringan',
    () async {
      final database = AppDatabase.forTesting(NativeDatabase.memory());
      final repository = AppRepository(database, passwordIterations: 100);
      final validatingAuth = _FakeOnlineAuth(
        const OnlineAuthResult(
          OnlineAuthOutcome.success,
          identity: OnlineIdentity(
            id: 'restorable-offline-id',
            email: 'ibu@sipbumil.id',
            name: 'Ibu Sesi Offline',
            role: 'IBU_HAMIL',
          ),
        ),
      );
      final validatingState = AppState(repository, onlineAuth: validatingAuth);
      await validatingState.initialize();
      expect(await validatingState.login('ibu@sipbumil.id', 'demo123'), isTrue);
      validatingState.dispose();

      final unavailableAuth = _FakeOnlineAuth(
        const OnlineAuthResult(OnlineAuthOutcome.unavailable),
        restoreUnavailable: true,
      );
      final restoredState = AppState(repository, onlineAuth: unavailableAuth);
      addTearDown(() async {
        restoredState.dispose();
        await validatingAuth.close();
        await unavailableAuth.close();
        await database.close();
      });

      await restoredState.initialize();

      expect(restoredState.currentUser?.email, 'ibu@sipbumil.id');
      expect(restoredState.onlineAuthActive, isFalse);
      expect(restoredState.offlineValidatedSession, isTrue);
      expect(restoredState.authNotice, contains('Mode offline'));
    },
  );

  test('CRUD akun admin diarahkan ke Supabase sebelum SQLite', () async {
    final database = AppDatabase.forTesting(NativeDatabase.memory());
    final repository = AppRepository(database, passwordIterations: 100);
    final onlineAuth = _FakeOnlineAuth(
      const OnlineAuthResult(
        OnlineAuthOutcome.success,
        identity: OnlineIdentity(
          id: 'cloud-admin-id',
          email: 'admin@sipbumil.id',
          name: 'Admin Supabase',
          role: 'ADMIN',
        ),
      ),
    );
    final state = AppState(repository, onlineAuth: onlineAuth);
    addTearDown(() async {
      state.dispose();
      await database.close();
    });

    await state.initialize();
    expect(await state.login('admin@sipbumil.id', 'password-cloud'), isTrue);
    final created = await state.adminCreateUser(
      name: 'Bidan Cloud',
      email: 'bidan.cloud@example.test',
      password: 'password-aman',
      role: 'BIDAN',
    );

    expect(onlineAuth.adminCreateCalls, 1);
    expect(created.email, 'bidan.cloud@example.test');
  });

  test('non-admin tidak dapat memanggil fungsi pembuatan akun', () async {
    final database = AppDatabase.forTesting(NativeDatabase.memory());
    final repository = AppRepository(database, passwordIterations: 100);
    final onlineAuth = _FakeOnlineAuth(
      const OnlineAuthResult(
        OnlineAuthOutcome.success,
        identity: OnlineIdentity(
          id: 'cloud-mother-id',
          email: 'ibu@sipbumil.id',
          name: 'Ibu Cloud',
          role: 'IBU_HAMIL',
        ),
      ),
    );
    final state = AppState(repository, onlineAuth: onlineAuth);
    addTearDown(() async {
      state.dispose();
      await onlineAuth.close();
      await database.close();
    });

    await state.initialize();
    expect(await state.login('ibu@sipbumil.id', 'password-cloud'), isTrue);
    expect(
      () => state.adminCreateUser(
        name: 'Admin Tidak Sah',
        email: 'admin.tidak.sah@example.test',
        password: 'password-aman',
        role: 'ADMIN',
      ),
      throwsStateError,
    );
    expect(onlineAuth.adminCreateCalls, 0);
  });

  test(
    'admin mengaktivasi akun lokal tanpa mengirim sandi ke layanan',
    () async {
      final database = AppDatabase.forTesting(NativeDatabase.memory());
      final repository = AppRepository(database, passwordIterations: 100);
      final onlineAuth = _FakeOnlineAuth(
        const OnlineAuthResult(
          OnlineAuthOutcome.success,
          identity: OnlineIdentity(
            id: 'cloud-admin-activation-id',
            email: 'admin@sipbumil.id',
            name: 'Admin Aktivasi',
            role: 'ADMIN',
          ),
        ),
      );
      final state = AppState(repository, onlineAuth: onlineAuth);
      addTearDown(() async {
        state.dispose();
        await onlineAuth.close();
        await database.close();
      });

      await state.initialize();
      expect(await state.login('admin@sipbumil.id', 'password-cloud'), isTrue);
      final target = (await repository.usersByRole('BIDAN')).first;

      await state.adminActivateLocalUser(target);

      expect(onlineAuth.adminActivateCalls, 1);
      final logs = await repository.activityLogs();
      expect(
        logs.any(
          (log) =>
              log.action == 'Aktivasi Online' &&
              log.description.contains('tanpa memindahkan sandi lokal'),
        ),
        isTrue,
      );
    },
  );

  test(
    'signup publik menolak profil cloud dengan role selain ibu hamil',
    () async {
      final database = AppDatabase.forTesting(NativeDatabase.memory());
      final repository = AppRepository(database, passwordIterations: 100);
      final onlineAuth = _FakeOnlineAuth(
        const OnlineAuthResult(OnlineAuthOutcome.invalidCredentials),
        registrationResult: const OnlineRegistrationResult(
          created: true,
          confirmationRequired: false,
        ),
      );
      final state = AppState(repository, onlineAuth: onlineAuth);
      addTearDown(() async {
        state.dispose();
        await onlineAuth.close();
        await database.close();
      });

      await state.initialize();
      onlineAuth.restoredIdentity = const OnlineIdentity(
        id: 'forged-role-id',
        email: 'forged-role@example.test',
        name: 'Role Tidak Sah',
        role: 'ADMIN',
      );
      expect(
        await state.register(
          'Role Tidak Sah',
          'forged-role@example.test',
          'password-aman',
        ),
        isFalse,
      );

      expect(state.currentUser, isNull);
      expect(state.error, contains('hanya dapat membuat akun IBU_HAMIL'));
      expect(onlineAuth.signOutCalls, 1);
      expect(await repository.userByEmail('forged-role@example.test'), isNull);
      final audit = await repository.activityLogs();
      expect(
        audit.any((row) => row.action == 'Role pendaftaran ditolak'),
        isTrue,
      );
    },
  );

  test('permintaan reset password dikirim melalui Supabase', () async {
    final database = AppDatabase.forTesting(NativeDatabase.memory());
    final repository = AppRepository(database, passwordIterations: 100);
    final onlineAuth = _FakeOnlineAuth(
      const OnlineAuthResult(OnlineAuthOutcome.invalidCredentials),
    );
    final state = AppState(repository, onlineAuth: onlineAuth);
    addTearDown(() async {
      state.dispose();
      await onlineAuth.close();
      await database.close();
    });

    await state.initialize();
    expect(await state.requestPasswordReset('ibu@example.test'), isTrue);
    expect(onlineAuth.resetRequestCalls, 1);
    expect(onlineAuth.requestedResetEmail, 'ibu@example.test');
    expect(state.authNotice, contains('Jika email terdaftar'));
  });

  test('recovery session dapat mengganti password lalu logout', () async {
    final database = AppDatabase.forTesting(NativeDatabase.memory());
    final repository = AppRepository(database, passwordIterations: 100);
    final onlineAuth = _FakeOnlineAuth(
      const OnlineAuthResult(OnlineAuthOutcome.invalidCredentials),
    );
    final state = AppState(repository, onlineAuth: onlineAuth);
    addTearDown(() async {
      state.dispose();
      await onlineAuth.close();
      await database.close();
    });

    await state.initialize();
    onlineAuth.recoveryController.add(null);
    await Future<void>.delayed(Duration.zero);
    expect(state.passwordRecoveryPending, isTrue);

    expect(await state.completePasswordReset('password-baru'), isTrue);
    expect(onlineAuth.updatePasswordCalls, 1);
    expect(onlineAuth.updatedPassword, 'password-baru');
    expect(onlineAuth.signOutCalls, 1);
    expect(state.passwordRecoveryPending, isFalse);
  });

  test(
    'sesi Supabase dipulihkan dan membuat mirror profil bila perlu',
    () async {
      final database = AppDatabase.forTesting(NativeDatabase.memory());
      final repository = AppRepository(database, passwordIterations: 100);
      final onlineAuth = _FakeOnlineAuth(
        const OnlineAuthResult(OnlineAuthOutcome.invalidCredentials),
        restoredIdentity: const OnlineIdentity(
          id: 'restored-cloud-id',
          email: 'pemulihan@example.test',
          name: 'Pengguna Dipulihkan',
          role: 'BIDAN',
        ),
      );
      final state = AppState(repository, onlineAuth: onlineAuth);
      addTearDown(() async {
        state.dispose();
        await onlineAuth.close();
        await database.close();
      });

      await state.initialize();

      expect(state.onlineAuthActive, isTrue);
      expect(state.currentUser?.email, 'pemulihan@example.test');
      expect(state.currentUser?.name, 'Pengguna Dipulihkan');
      expect(state.currentUser?.role, 'BIDAN');
      expect(state.authNotice, contains('berhasil dipulihkan'));
      expect(
        await repository.login('pemulihan@example.test', 'demo123'),
        isNull,
      );
    },
  );

  test('event refresh token memverifikasi ulang profil dan peran', () async {
    final database = AppDatabase.forTesting(NativeDatabase.memory());
    final repository = AppRepository(database, passwordIterations: 100);
    final onlineAuth = _FakeOnlineAuth(
      const OnlineAuthResult(OnlineAuthOutcome.invalidCredentials),
      restoredIdentity: const OnlineIdentity(
        id: 'refreshed-cloud-id',
        email: 'refresh@example.test',
        name: 'Sebelum Refresh',
        role: 'IBU_HAMIL',
      ),
    );
    final state = AppState(repository, onlineAuth: onlineAuth);
    addTearDown(() async {
      state.dispose();
      await onlineAuth.close();
      await database.close();
    });

    await state.initialize();
    onlineAuth.tokenRefreshController.add(
      const OnlineIdentity(
        id: 'refreshed-cloud-id',
        email: 'refresh@example.test',
        name: 'Setelah Refresh',
        role: 'BIDAN',
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(state.onlineAuthActive, isTrue);
    expect(state.currentUser?.name, 'Setelah Refresh');
    expect(state.currentUser?.role, 'BIDAN');
    expect(state.authNotice, contains('Token sesi diperbarui'));
  });

  test(
    'email verification dapat dikirim ulang dan mengaktifkan akun',
    () async {
      final database = AppDatabase.forTesting(NativeDatabase.memory());
      final repository = AppRepository(database, passwordIterations: 100);
      final onlineAuth = _FakeOnlineAuth(
        const OnlineAuthResult(OnlineAuthOutcome.invalidCredentials),
        registrationResult: const OnlineRegistrationResult(
          created: true,
          confirmationRequired: true,
        ),
      );
      final state = AppState(repository, onlineAuth: onlineAuth);
      addTearDown(() async {
        state.dispose();
        await onlineAuth.close();
        await database.close();
      });

      await state.initialize();
      expect(
        await state.register(
          'Ibu Verifikasi',
          'verifikasi@example.test',
          'password-aman',
        ),
        isFalse,
      );
      expect(state.pendingVerificationEmail, 'verifikasi@example.test');
      expect(state.authNotice, contains('Periksa email'));

      expect(await state.resendEmailVerification(), isTrue);
      expect(onlineAuth.resendVerificationCalls, 1);
      onlineAuth.emailVerifiedController.add(
        const OnlineIdentity(
          id: 'verified-cloud-id',
          email: 'verifikasi@example.test',
          name: 'Ibu Verifikasi',
          role: 'IBU_HAMIL',
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(state.pendingVerificationEmail, isNull);
      expect(state.onlineAuthActive, isTrue);
      expect(state.currentUser?.email, 'verifikasi@example.test');
      expect(state.authNotice, contains('berhasil diverifikasi'));
    },
  );

  test('session expiration menutup akses dan membersihkan status', () async {
    final database = AppDatabase.forTesting(NativeDatabase.memory());
    final repository = AppRepository(database, passwordIterations: 100);
    final onlineAuth = _FakeOnlineAuth(
      const OnlineAuthResult(OnlineAuthOutcome.invalidCredentials),
      restoredIdentity: const OnlineIdentity(
        id: 'expired-cloud-id',
        email: 'expired@example.test',
        name: 'Sesi Kedaluwarsa',
        role: 'IBU_HAMIL',
      ),
    );
    final state = AppState(repository, onlineAuth: onlineAuth);
    addTearDown(() async {
      state.dispose();
      await onlineAuth.close();
      await database.close();
    });

    await state.initialize();
    expect(state.currentUser, isNotNull);
    expect(state.onlineSessionExpiresAt, DateTime(2030, 1, 1, 12));

    onlineAuth.sessionEndedController.add(null);
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(state.currentUser, isNull);
    expect(state.onlineAuthActive, isFalse);
    expect(state.onlineSessionExpiresAt, isNull);
    expect(state.error, contains('Sesi Supabase telah berakhir'));
  });

  test(
    'akun Supabase nonaktif tidak dapat bypass memakai cache lokal',
    () async {
      final database = AppDatabase.forTesting(NativeDatabase.memory());
      final repository = AppRepository(database, passwordIterations: 100);
      final onlineAuth = _FakeOnlineAuth(
        const OnlineAuthResult(
          OnlineAuthOutcome.disabledAccount,
          message: 'Akun telah dinonaktifkan. Hubungi administrator.',
        ),
      );
      final state = AppState(repository, onlineAuth: onlineAuth);
      addTearDown(() async {
        state.dispose();
        await onlineAuth.close();
        await database.close();
      });

      await state.initialize();
      expect(await state.login('ibu@sipbumil.id', 'demo123'), isFalse);

      expect(state.currentUser, isNull);
      expect(state.error, contains('dinonaktifkan'));
      final audit = await repository.activityLogs();
      expect(audit.any((row) => row.action == 'Akun nonaktif ditolak'), isTrue);
    },
  );

  test(
    'loading login berhenti dan error tampil saat layanan melempar',
    () async {
      final database = AppDatabase.forTesting(NativeDatabase.memory());
      final repository = AppRepository(database, passwordIterations: 100);
      final onlineAuth = _FakeOnlineAuth(
        const OnlineAuthResult(OnlineAuthOutcome.unavailable),
        signInError: StateError('jaringan terputus'),
      );
      final state = AppState(repository, onlineAuth: onlineAuth);
      addTearDown(() async {
        state.dispose();
        await onlineAuth.close();
        await database.close();
      });

      await state.initialize();
      final busyTransitions = <bool>[];
      state.addListener(() => busyTransitions.add(state.busy));

      expect(await state.login('ibu@sipbumil.id', 'demo123'), isFalse);

      expect(busyTransitions, containsAllInOrder([true, false]));
      expect(state.busy, isFalse);
      expect(state.currentUser, isNull);
      expect(state.error, contains('Periksa koneksi'));
    },
  );

  test('deaktivasi yang terdeteksi saat refresh menutup sesi aktif', () async {
    final database = AppDatabase.forTesting(NativeDatabase.memory());
    final repository = AppRepository(database, passwordIterations: 100);
    final onlineAuth = _FakeOnlineAuth(
      const OnlineAuthResult(OnlineAuthOutcome.invalidCredentials),
      restoredIdentity: const OnlineIdentity(
        id: 'disabled-cloud-id',
        email: 'disabled@example.test',
        name: 'Akun Dinonaktifkan',
        role: 'BIDAN',
      ),
    );
    final state = AppState(repository, onlineAuth: onlineAuth);
    addTearDown(() async {
      state.dispose();
      await onlineAuth.close();
      await database.close();
    });

    await state.initialize();
    expect(state.currentUser, isNotNull);
    onlineAuth.tokenRefreshController.add(null);
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(onlineAuth.signOutCalls, 1);
    expect(state.currentUser, isNull);
    expect(state.onlineAuthActive, isFalse);
    expect(state.error, contains('dinonaktifkan'));
  });
}
