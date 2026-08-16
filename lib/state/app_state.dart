import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';
import '../data/app_database.dart';
import '../data/app_repository.dart';
import '../domain/repositories/sync_repository.dart';
import '../services/backend_api_client.dart';
import '../services/connectivity_service.dart';
import '../services/online_auth_service.dart';
import '../services/realtime_chat_service.dart';
import 'sync_status_provider.dart';

class AppState extends ChangeNotifier {
  AppState(
    this.repository, {
    this.backend,
    this.syncService,
    this.connectivity,
    this.realtime,
    this.onlineAuth,
    SyncStatusProvider? syncStatusProvider,
  }) : syncStatus = syncStatusProvider ?? SyncStatusProvider() {
    _realtimeSubscription = realtime?.events.listen(_handleRealtimeEvent);
    _connectivitySubscription = connectivity?.changes.listen(
      _handleConnectivityChanged,
    );
    _passwordRecoverySubscription = onlineAuth?.passwordRecoveryEvents.listen(
      (_) {
        passwordRecoveryPending = true;
        currentUser = null;
        profilePhotoBytes = null;
        _profilePhotoUserId = null;
        error = null;
        notifyListeners();
      },
      onError: (_) =>
          authNotice = 'Status sesi Supabase perlu diperiksa ulang.',
    );
    _tokenRefreshSubscription = onlineAuth?.tokenRefreshEvents.listen(
      (identity) => unawaited(_handleTokenRefreshed(identity)),
      onError: (_) {
        authNotice = 'Refresh token tertunda karena Supabase tidak terjangkau.';
        notifyListeners();
      },
    );
    _emailVerificationSubscription = onlineAuth?.emailVerifiedEvents.listen(
      (identity) => unawaited(_handleEmailVerified(identity)),
      onError: (_) {
        authNotice = 'Status verifikasi email belum dapat diperiksa.';
        notifyListeners();
      },
    );
    _sessionEndedSubscription = onlineAuth?.sessionEndedEvents.listen(
      (_) => unawaited(_handleOnlineSessionEnded()),
      onError: (_) {
        authNotice = 'Status kedaluwarsa sesi belum dapat diperiksa.';
        notifyListeners();
      },
    );
  }
  final AppRepository repository;
  final BackendApiClient? backend;
  final SyncRepository? syncService;
  final ConnectivityService? connectivity;
  final RealtimeChatService? realtime;
  final OnlineAuthService? onlineAuth;
  final SyncStatusProvider syncStatus;

  User? currentUser;
  Uint8List? profilePhotoBytes;
  int? _profilePhotoUserId;
  bool initializing = true;
  String? initializationError;
  bool _initializationRunning = false;
  bool busy = false;
  String? error;
  int selectedTab = 0;
  int? selectedMotherId;
  int sessionTimeoutMinutes = 30;
  Timer? _sessionTimer;
  Timer? _syncTimer;
  Timer? _realtimeCatchupTimer;
  Timer? _typingClearTimer;
  StreamSubscription<Map<String, dynamic>>? _realtimeSubscription;
  StreamSubscription<void>? _passwordRecoverySubscription;
  StreamSubscription<OnlineIdentity?>? _tokenRefreshSubscription;
  StreamSubscription<OnlineIdentity?>? _emailVerificationSubscription;
  StreamSubscription<void>? _sessionEndedSubscription;
  StreamSubscription<ConnectivitySnapshot>? _connectivitySubscription;
  bool online = false;
  bool onlineAuthActive = false;
  bool offlineValidatedSession = false;
  bool passwordRecoveryPending = false;
  String? pendingVerificationEmail;
  String? authNotice;
  DateTime? onlineSessionExpiresAt;
  bool _manualLogout = false;
  bool _disposed = false;
  bool get syncing => syncStatus.isSyncing;
  bool peerTyping = false;
  bool peerOnline = false;
  String? get syncError => syncStatus.errorMessage;
  DateTime? get lastSyncAt => syncStatus.lastSyncAt;
  int get pendingSync => syncStatus.pendingOperations;
  int get syncConflicts => syncStatus.pendingConflicts;
  String get backendUrl => syncService?.transportLabel ?? 'Mode lokal';
  String get authProviderLabel => onlineAuthActive
      ? 'Supabase Auth'
      : offlineValidatedSession
      ? 'Mode offline • sesi pernah divalidasi Supabase'
      : onlineAuth?.configured == true
      ? 'Supabase Auth • offline memerlukan validasi sebelumnya'
      : 'Autentikasi lokal (Supabase belum dikonfigurasi)';

  Future<void> initialize() async {
    if (_initializationRunning) return;
    _initializationRunning = true;
    initializing = true;
    initializationError = null;
    notifyListeners();
    try {
      await connectivity?.start();
      await repository.seed();
      sessionTimeoutMinutes =
          int.tryParse(
            await repository.setting('session_timeout_minutes') ?? '',
          ) ??
          30;
      syncStatus.updateCounts(
        pending: await syncService?.pendingCount() ?? 0,
        conflicts: await syncService?.conflictCount() ?? 0,
      );
      if (onlineAuth?.configured == true) {
        final restored = await onlineAuth!.restoreIdentity();
        if (restored != null) {
          currentUser = await repository.ensureRestoredOnlineUser(
            name: restored.name,
            email: restored.email,
            role: restored.role,
          );
          onlineAuthActive = true;
          online = syncService?.transportReady == true;
          offlineValidatedSession = false;
          onlineSessionExpiresAt = onlineAuth!.sessionExpiresAt;
          authNotice = 'Sesi Supabase sebelumnya berhasil dipulihkan.';
          _restartSessionTimer();
          _startSyncTimer();
          unawaited(loadProfilePhoto());
          if (online) unawaited(synchronizeNow());
        } else if (onlineAuth!.lastRestoreWasUnavailable) {
          currentUser = await repository.restoreValidatedOfflineSession();
          if (currentUser != null) {
            onlineAuthActive = false;
            offlineValidatedSession = true;
            authNotice =
                'Mode offline: sesi perangkat yang sebelumnya divalidasi '
                'Supabase berhasil dipulihkan.';
            _restartSessionTimer();
            _startSyncTimer();
            unawaited(loadProfilePhoto());
          }
        }
      }
    } catch (exception, stackTrace) {
      debugPrint('Inisialisasi aplikasi gagal: $exception\n$stackTrace');
      initializationError =
          'Data aplikasi belum dapat disiapkan. Periksa ruang penyimpanan '
          'dan koneksi, lalu coba lagi.';
    } finally {
      _initializationRunning = false;
      initializing = false;
      notifyListeners();
    }
  }

  Future<bool> login(String email, String password) async {
    busy = true;
    error = null;
    authNotice = null;
    currentUser = null;
    profilePhotoBytes = null;
    _profilePhotoUserId = null;
    notifyListeners();
    try {
      final normalizedEmail = email.trim().toLowerCase();
      if (onlineAuth?.configured == true) {
        final result = await onlineAuth!.signIn(normalizedEmail, password);
        if (result.outcome == OnlineAuthOutcome.success) {
          final identity = result.identity!;
          currentUser = await repository.ensureOnlineUser(
            name: identity.name,
            email: identity.email,
            role: identity.role,
            password: password,
          );
          onlineAuthActive = true;
          offlineValidatedSession = false;
          onlineSessionExpiresAt = onlineAuth!.sessionExpiresAt;
          online = syncService?.transportReady == true;
        } else if (result.outcome == OnlineAuthOutcome.unavailable) {
          currentUser = await repository.loginOfflineValidated(
            normalizedEmail,
            password,
          );
          offlineValidatedSession = currentUser != null;
          authNotice = currentUser == null
              ? 'Mode offline ditolak karena akun belum pernah divalidasi '
                    'Supabase atau masa akses offline telah berakhir.'
              : 'Supabase tidak terjangkau. Sesi tervalidasi dibuka dari '
                    'perangkat ini.';
          if (currentUser == null) {
            error =
                'Akses offline hanya tersedia untuk akun yang sudah '
                'divalidasi Supabase pada perangkat ini.';
          }
        } else {
          if (result.outcome == OnlineAuthOutcome.emailNotVerified) {
            pendingVerificationEmail = normalizedEmail;
          }
          if (result.outcome == OnlineAuthOutcome.disabledAccount) {
            await repository.recordActivity(
              category: 'Autentikasi',
              action: 'Akun nonaktif ditolak',
              description: 'Akses akun $normalizedEmail ditolak oleh Supabase.',
            );
          }
          error = result.message ?? 'Autentikasi Supabase ditolak.';
          return false;
        }
      } else {
        currentUser = await repository.login(normalizedEmail, password);
      }
      if (currentUser != null && onlineAuth?.configured != true) {
        await _connectLegacySync(normalizedEmail, password);
      }
      if (currentUser == null && error == null) {
        error = 'Email atau kata sandi tidak sesuai.';
      }
      selectedTab = 0;
      if (currentUser != null) {
        unawaited(loadProfilePhoto());
        _restartSessionTimer();
        if (syncService?.transportReady == true) {
          online = true;
          realtime?.connect();
          unawaited(synchronizeNow());
        }
        _startSyncTimer();
      }
      return currentUser != null;
    } catch (exception, stackTrace) {
      debugPrint('Login gagal: $exception\n$stackTrace');
      currentUser = null;
      profilePhotoBytes = null;
      _profilePhotoUserId = null;
      onlineAuthActive = false;
      offlineValidatedSession = false;
      error =
          'Login belum dapat diproses. Periksa koneksi Anda lalu coba lagi.';
      return false;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> _handleTokenRefreshed(OnlineIdentity? identity) async {
    if (identity == null) {
      await _closeRejectedOnlineSession(
        'Akun dinonaktifkan atau profil tidak lagi tersedia.',
      );
      return;
    }
    final previousRole = currentUser?.role;
    currentUser = await repository.ensureRestoredOnlineUser(
      name: identity.name,
      email: identity.email,
      role: identity.role,
    );
    onlineAuthActive = true;
    online = syncService?.transportReady == true;
    offlineValidatedSession = false;
    if (previousRole != null && previousRole != currentUser?.role) {
      selectedTab = 0;
    }
    onlineSessionExpiresAt = onlineAuth?.sessionExpiresAt;
    unawaited(loadProfilePhoto(forceRemote: true));
    authNotice = 'Token sesi diperbarui dan profil telah diverifikasi ulang.';
    _restartSessionTimer();
    if (online) unawaited(synchronizeNow());
    notifyListeners();
  }

  Future<void> _handleEmailVerified(OnlineIdentity? identity) async {
    final pending = pendingVerificationEmail;
    if (pending == null) return;
    if (identity == null) {
      await _closeRejectedOnlineSession(
        'Akun tidak dapat diaktifkan karena profil dinonaktifkan.',
      );
      pendingVerificationEmail = null;
      return;
    }
    if (identity.email.trim().toLowerCase() != pending) {
      return;
    }
    currentUser = await repository.ensureRestoredOnlineUser(
      name: identity.name,
      email: identity.email,
      role: identity.role,
    );
    pendingVerificationEmail = null;
    onlineAuthActive = true;
    online = syncService?.transportReady == true;
    offlineValidatedSession = false;
    onlineSessionExpiresAt = onlineAuth?.sessionExpiresAt;
    unawaited(loadProfilePhoto(forceRemote: true));
    error = null;
    authNotice = 'Email berhasil diverifikasi dan akun telah diaktifkan.';
    selectedTab = 0;
    _restartSessionTimer();
    if (online) unawaited(synchronizeNow());
    notifyListeners();
  }

  Future<void> _closeRejectedOnlineSession(String message) async {
    final actor = currentUser;
    if (actor != null) {
      await repository.recordActivity(
        actor: actor,
        category: 'Autentikasi',
        action: 'Sesi akun nonaktif ditutup',
        description: message,
      );
      await repository.logout(actor);
    }
    _manualLogout = true;
    try {
      await onlineAuth?.signOut();
    } finally {
      _manualLogout = false;
    }
    _sessionTimer?.cancel();
    _syncTimer?.cancel();
    realtime?.disconnect();
    backend?.clearSession();
    currentUser = null;
    profilePhotoBytes = null;
    _profilePhotoUserId = null;
    onlineAuthActive = false;
    offlineValidatedSession = false;
    onlineSessionExpiresAt = null;
    online = false;
    selectedTab = 0;
    selectedMotherId = null;
    error = '$message Hubungi administrator.';
    notifyListeners();
  }

  Future<bool> resendEmailVerification([String? email]) async {
    final target = (email ?? pendingVerificationEmail)?.trim().toLowerCase();
    if (target == null || !target.contains('@')) {
      error = 'Email yang akan diverifikasi belum tersedia.';
      notifyListeners();
      return false;
    }
    busy = true;
    error = null;
    notifyListeners();
    try {
      final result =
          await onlineAuth?.resendEmailVerification(target) ??
          const OnlineActionResult(
            success: false,
            message: 'Verifikasi email hanya tersedia melalui Supabase Auth.',
          );
      if (result.success) {
        pendingVerificationEmail = target;
        authNotice =
            'Jika akun belum aktif, email verifikasi telah dikirim ulang.';
      } else {
        error = result.message;
      }
      return result.success;
    } catch (exception, stackTrace) {
      debugPrint('Kirim ulang verifikasi gagal: $exception\n$stackTrace');
      error = 'Email verifikasi belum dapat dikirim. Coba lagi.';
      return false;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<bool> register(String name, String email, String password) async {
    busy = true;
    error = null;
    authNotice = null;
    notifyListeners();
    try {
      final normalizedEmail = email.trim().toLowerCase();
      if (onlineAuth?.configured == true) {
        final result = await onlineAuth!.signUp(
          name,
          normalizedEmail,
          password,
        );
        if (!result.created) {
          error = result.message ?? 'Pendaftaran Supabase gagal.';
          return false;
        }
        if (result.confirmationRequired) {
          pendingVerificationEmail = normalizedEmail;
          authNotice =
              'Pendaftaran berhasil. Periksa email untuk mengaktifkan akun.';
          return false;
        }
        final identity = await onlineAuth!.restoreIdentity();
        if (identity == null) {
          error = 'Akun dibuat, tetapi profil Supabase belum tersedia.';
          return false;
        }
        if (identity.role != 'IBU_HAMIL') {
          await onlineAuth!.signOut();
          currentUser = null;
          profilePhotoBytes = null;
          _profilePhotoUserId = null;
          onlineAuthActive = false;
          offlineValidatedSession = false;
          error =
              'Pendaftaran publik hanya dapat membuat akun IBU_HAMIL. '
              'Pembuatan akun Bidan dan Admin harus dilakukan oleh Admin.';
          await repository.recordActivity(
            category: 'Keamanan',
            action: 'Role pendaftaran ditolak',
            description:
                'Profil signup $normalizedEmail mengembalikan role yang '
                'tidak diizinkan.',
          );
          return false;
        }
        currentUser = await repository.ensureOnlineUser(
          name: identity.name,
          email: identity.email,
          role: identity.role,
          password: password,
        );
        onlineAuthActive = true;
        online = syncService?.transportReady == true;
        offlineValidatedSession = false;
        onlineSessionExpiresAt = onlineAuth!.sessionExpiresAt;
      } else {
        currentUser = await repository.registerMother(
          name,
          normalizedEmail,
          password,
        );
      }
      if (onlineAuth?.configured != true) {
        await _connectLegacySync(normalizedEmail, password);
      }
      _startSyncTimer();
      if (online) unawaited(synchronizeNow());
      selectedTab = 0;
      unawaited(loadProfilePhoto());
      _restartSessionTimer();
      return true;
    } on BackendException catch (e) {
      error = e.message;
      return false;
    } catch (exception, stackTrace) {
      debugPrint('Pendaftaran gagal: $exception\n$stackTrace');
      error = 'Email sudah digunakan atau data belum lengkap.';
      return false;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> logout() async {
    final actor = currentUser;
    if (actor != null) {
      await repository.logout(actor);
    }
    _sessionTimer?.cancel();
    _syncTimer?.cancel();
    realtime?.disconnect();
    backend?.clearSession();
    _manualLogout = true;
    try {
      await onlineAuth?.signOut();
    } finally {
      _manualLogout = false;
    }
    online = false;
    onlineAuthActive = false;
    offlineValidatedSession = false;
    onlineSessionExpiresAt = null;
    currentUser = null;
    profilePhotoBytes = null;
    _profilePhotoUserId = null;
    selectedTab = 0;
    selectedMotherId = null;
    notifyListeners();
  }

  Future<void> loadProfilePhoto({bool forceRemote = false}) async {
    final actor = currentUser;
    if (actor == null || !{'IBU_HAMIL', 'BIDAN'}.contains(actor.role)) return;
    final shouldRefresh = _profilePhotoUserId != actor.id || forceRemote;
    if (shouldRefresh) {
      final localPhoto = await repository.profilePhotoFor(actor.id);
      if (_disposed || currentUser?.id != actor.id) return;
      profilePhotoBytes = localPhoto;
      _profilePhotoUserId = actor.id;
      notifyListeners();
    }
    if (!shouldRefresh) return;
    final auth = onlineAuth;
    if (auth is! SupabaseOnlineAuthService || !onlineAuthActive) return;
    try {
      final downloaded = await auth.downloadOwnProfilePhoto();
      if (downloaded == null || downloaded.isEmpty) return;
      await repository.saveProfilePhoto(
        actor: actor,
        bytes: downloaded,
        mimeType: 'image/jpeg',
        recordAudit: false,
      );
      if (!_disposed && currentUser?.id == actor.id) {
        profilePhotoBytes = downloaded;
        _profilePhotoUserId = actor.id;
        notifyListeners();
      }
    } catch (exception, stackTrace) {
      debugPrint(
        'Foto profil cloud belum dapat dimuat: $exception\n$stackTrace',
      );
    }
  }

  Future<void> updateOwnProfileName(String name) async {
    final actor = currentUser;
    if (actor == null || !{'IBU_HAMIL', 'BIDAN'}.contains(actor.role)) {
      throw StateError('Profil mandiri hanya tersedia untuk Ibu dan Bidan.');
    }
    final normalized = name.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (normalized.length < 2 || normalized.length > 120) {
      throw ArgumentError('Nama harus terdiri dari 2 sampai 120 karakter.');
    }
    var remoteCommitted = false;
    if (onlineAuth?.configured == true) {
      if (!onlineAuthActive || onlineAuth is! SupabaseOnlineAuthService) {
        throw StateError('Perubahan nama memerlukan sesi Supabase yang aktif.');
      }
      final result = await (onlineAuth! as SupabaseOnlineAuthService)
          .updateOwnProfileName(normalized);
      if (!result.success) {
        throw StateError(result.message ?? 'Nama belum dapat diperbarui.');
      }
      remoteCommitted = true;
    } else if (backend?.authenticated == true) {
      await backend!.updateOwnName(normalized);
      remoteCommitted = true;
    }
    currentUser = await repository.updateOwnName(
      actor: actor,
      name: normalized,
      remoteCommitted: remoteCommitted,
    );
    _restartSessionTimer();
    notifyListeners();
    if (!remoteCommitted && online) unawaited(synchronizeNow());
  }

  Future<void> changeOwnPassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final actor = currentUser;
    if (actor == null || !{'IBU_HAMIL', 'BIDAN'}.contains(actor.role)) {
      throw StateError('Profil mandiri hanya tersedia untuk Ibu dan Bidan.');
    }
    if (!await repository.verifyOwnPassword(actor, currentPassword)) {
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
    if (onlineAuth?.configured == true) {
      if (!onlineAuthActive || onlineAuth is! SupabaseOnlineAuthService) {
        throw StateError(
          'Perubahan kata sandi memerlukan sesi Supabase yang aktif.',
        );
      }
      final result = await (onlineAuth! as SupabaseOnlineAuthService)
          .changePasswordWithCurrent(
            currentPassword: currentPassword,
            newPassword: newPassword,
          );
      if (!result.success) {
        throw StateError(
          result.message ?? 'Kata sandi belum dapat diperbarui.',
        );
      }
    } else if (backend?.authenticated == true) {
      await backend!.changeOwnPassword(
        currentPassword: currentPassword,
        newPassword: newPassword,
      );
    }
    currentUser = await repository.changeOwnPassword(
      actor: actor,
      currentPassword: currentPassword,
      newPassword: newPassword,
    );
    _restartSessionTimer();
    notifyListeners();
  }

  Future<void> updateOwnProfilePhoto({
    required Uint8List bytes,
    required String mimeType,
  }) async {
    final actor = currentUser;
    if (actor == null || !{'IBU_HAMIL', 'BIDAN'}.contains(actor.role)) {
      throw StateError('Profil mandiri hanya tersedia untuk Ibu dan Bidan.');
    }
    if (!{'image/jpeg', 'image/png', 'image/webp'}.contains(mimeType)) {
      throw ArgumentError('Format foto harus JPG, PNG, atau WebP.');
    }
    if (bytes.isEmpty || bytes.lengthInBytes > 5 * 1024 * 1024) {
      throw ArgumentError('Ukuran foto harus lebih kecil dari 5 MB.');
    }
    if (onlineAuth?.configured == true) {
      if (!onlineAuthActive || onlineAuth is! SupabaseOnlineAuthService) {
        throw StateError('Unggah foto memerlukan sesi Supabase yang aktif.');
      }
      final result = await (onlineAuth! as SupabaseOnlineAuthService)
          .uploadOwnProfilePhoto(bytes: bytes, mimeType: mimeType);
      if (!result.success) {
        throw StateError(result.message ?? 'Foto belum dapat diunggah.');
      }
    }
    await repository.saveProfilePhoto(
      actor: actor,
      bytes: bytes,
      mimeType: mimeType,
    );
    profilePhotoBytes = bytes;
    _profilePhotoUserId = actor.id;
    _restartSessionTimer();
    notifyListeners();
  }

  Future<void> _handleOnlineSessionEnded() async {
    if (_manualLogout) return;
    final actor = currentUser;
    if (actor != null) await repository.logout(actor);
    _sessionTimer?.cancel();
    _syncTimer?.cancel();
    realtime?.disconnect();
    backend?.clearSession();
    online = false;
    onlineAuthActive = false;
    offlineValidatedSession = false;
    onlineSessionExpiresAt = null;
    currentUser = null;
    profilePhotoBytes = null;
    _profilePhotoUserId = null;
    selectedTab = 0;
    selectedMotherId = null;
    if (!_manualLogout) {
      error = 'Sesi Supabase telah berakhir. Silakan masuk kembali.';
    }
    notifyListeners();
  }

  Future<bool> requestPasswordReset(String email) async {
    error = null;
    authNotice = null;
    if (!email.contains('@')) {
      error = 'Masukkan alamat email yang valid.';
      notifyListeners();
      return false;
    }
    busy = true;
    notifyListeners();
    try {
      final result =
          await onlineAuth?.requestPasswordReset(email.trim().toLowerCase()) ??
          const OnlineActionResult(
            success: false,
            message: 'Reset password hanya tersedia melalui Supabase Auth.',
          );
      if (result.success) {
        authNotice =
            'Jika email terdaftar, tautan pemulihan telah dikirim. Periksa kotak masuk dan spam.';
      } else {
        error = result.message;
      }
      return result.success;
    } catch (exception, stackTrace) {
      debugPrint('Reset password gagal: $exception\n$stackTrace');
      error =
          'Tautan reset belum dapat dikirim. Periksa koneksi dan coba lagi.';
      return false;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<bool> completePasswordReset(String newPassword) async {
    error = null;
    if (newPassword.length < 8) {
      error = 'Kata sandi baru minimal 8 karakter.';
      notifyListeners();
      return false;
    }
    busy = true;
    notifyListeners();
    try {
      final result =
          await onlineAuth?.updatePassword(newPassword) ??
          const OnlineActionResult(
            success: false,
            message: 'Sesi pemulihan Supabase tidak tersedia.',
          );
      if (result.success) {
        await onlineAuth?.signOut();
        passwordRecoveryPending = false;
        onlineAuthActive = false;
        offlineValidatedSession = false;
        authNotice = 'Kata sandi berhasil diperbarui. Silakan masuk kembali.';
      } else {
        error = result.message;
      }
      return result.success;
    } catch (exception, stackTrace) {
      debugPrint('Pembaruan password gagal: $exception\n$stackTrace');
      error =
          'Kata sandi belum dapat diperbarui. Minta tautan baru dan coba lagi.';
      return false;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> _connectLegacySync(String email, String password) async {
    online = false;
    if (backend == null || syncService == null || !await backend!.health()) {
      return;
    }
    try {
      await backend!.login(
        email: email,
        password: password,
        deviceId: await syncService!.deviceId(),
      );
      online = true;
    } catch (_) {
      backend!.clearSession();
      online = false;
    }
  }

  Future<void> synchronizeNow() async {
    final actor = currentUser;
    if (actor == null || syncService == null || syncing) return;
    if (!syncService!.transportReady) {
      online = false;
      final message = offlineValidatedSession
          ? 'Mode offline aktif. Antrean akan dikirim setelah sesi Supabase tersambung kembali.'
          : 'Transport sinkronisasi belum memiliki sesi online yang valid.';
      syncStatus.unavailable(
        message,
        pending: await syncService!.pendingCount(),
      );
      notifyListeners();
      return;
    }
    if (connectivity?.current.status == ConnectivityStatus.offline) {
      online = false;
      syncStatus.unavailable(
        'Perangkat sedang offline. Data tetap tersimpan di Drift.',
        pending: await syncService!.pendingCount(),
      );
      notifyListeners();
      return;
    }
    syncStatus.begin();
    notifyListeners();
    try {
      final result = await syncService!.synchronize(actor.email, actor.role);
      online = true;
      if (realtime?.connected == false) realtime?.connect();
      syncStatus.complete(result);
      await repository.recordActivity(
        actor: actor,
        category: 'Sinkronisasi',
        action: 'Sinkronisasi selesai',
        description:
            '${result.pushed} perubahan dikirim, ${result.pulled} diterima, ${result.conflicts} konflik.',
      );
    } catch (e) {
      online = false;
      syncStatus.fail('Data aman di perangkat. Sinkronisasi tertunda: $e');
    } finally {
      syncStatus.updateCounts(
        pending: await syncService!.pendingCount(),
        conflicts: await syncService!.conflictCount(),
      );
      notifyListeners();
    }
  }

  void _startSyncTimer() {
    _syncTimer?.cancel();
    if (syncService == null) return;
    _syncTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => unawaited(synchronizeNow()),
    );
  }

  void _handleConnectivityChanged(ConnectivitySnapshot snapshot) {
    syncStatus.updateConnectivity(snapshot);
    final wasOnline = online;
    online = snapshot.canSync && syncService?.transportReady == true;
    if (!wasOnline && online && currentUser != null) {
      unawaited(synchronizeNow());
    }
    notifyListeners();
  }

  Future<void> retryConflicts() async {
    await syncService?.retryConflictsWithLocalVersion();
    syncStatus.updateCounts(
      pending: await syncService?.pendingCount() ?? 0,
      conflicts: await syncService?.conflictCount() ?? 0,
    );
    await synchronizeNow();
  }

  Future<List<SyncConflictItem>> pendingConflictDetails() =>
      syncService?.pendingConflicts() ?? Future.value(const []);

  Future<void> acceptServerConflict(String operationId) async {
    final actor = currentUser;
    if (actor == null || syncService == null) return;
    await syncService!.acceptConflictServerVersion(operationId, actor.role);
    syncStatus.updateCounts(
      pending: await syncService!.pendingCount(),
      conflicts: await syncService!.conflictCount(),
    );
    notifyListeners();
  }

  Future<void> retryLocalConflict(String operationId) async {
    await syncService?.retryConflictWithLocalVersion(operationId);
    await synchronizeNow();
  }

  Future<void> sendChat({required User peer, required String body}) async {
    final actor = currentUser;
    if (actor == null) return;
    final sentAt = DateTime.now();
    final row = await repository.sendMessage(
      actor: actor,
      to: peer.id,
      body: body,
    );
    final key = 'message:${row.clientMessageId ?? const Uuid().v4()}';
    await syncService?.registerRealtimeIdentity(key, row.id, 0);
    realtime?.send(
      messageId: key,
      receiverEmail: peer.email,
      body: body,
      sentAt: sentAt,
    );
    if (online) unawaited(synchronizeNow());
    notifyListeners();
  }

  Future<void> retryChatMessage(int messageId) async {
    final actor = currentUser;
    if (actor == null) return;
    await repository.retryMessage(actor, messageId);
    await synchronizeNow();
    notifyListeners();
  }

  Future<void> openRealtimeConversation(User peer) async {
    final actor = currentUser;
    if (actor == null) return;
    final motherId = actor.role == 'IBU_HAMIL' ? actor.id : peer.id;
    final midwifeId = actor.role == 'BIDAN' ? actor.id : peer.id;
    final thread =
        await (repository.db.select(repository.db.chatThreads)
              ..where(
                (t) =>
                    t.motherId.equals(motherId) &
                    t.midwifeId.equals(midwifeId) &
                    t.isActive.equals(true),
              )
              ..orderBy([(thread) => OrderingTerm.desc(thread.updatedAt)])
              ..limit(1))
            .getSingleOrNull();
    if (thread?.remoteId != null)
      await realtime?.joinConversation(thread!.remoteId!);
  }

  Future<void> sendTyping(bool value) =>
      realtime?.sendTyping(value) ?? Future.value();

  Future<void> closeRealtimeConversation() async {
    peerTyping = false;
    peerOnline = false;
    await realtime?.leaveConversation();
  }

  Future<User> adminCreateUser({
    required String name,
    required String email,
    required String password,
    required String role,
  }) async {
    final actor = currentUser!;
    if (actor.role != 'ADMIN') {
      throw StateError('Hanya Admin yang dapat membuat akun pengguna.');
    }
    final privilegedRole = role == 'BIDAN' || role == 'ADMIN';
    if (onlineAuth?.configured == true) {
      if (!onlineAuthActive) {
        throw StateError(
          'CRUD akun memerlukan sesi Supabase aktif. Coba lagi saat online.',
        );
      }
      await onlineAuth!.adminCreateUser(
        name: name,
        email: email,
        password: password,
        role: role,
      );
    } else if (online) {
      await backend?.adminCreateUser(
        name: name,
        email: email,
        password: password,
        role: role,
      );
    } else if (privilegedRole) {
      throw StateError(
        'Akun BIDAN dan ADMIN hanya dapat dibuat oleh Admin melalui '
        'fungsi server yang aman. Sambungkan backend lalu coba lagi.',
      );
    }
    final result = await repository.createUser(
      actor: actor,
      name: name,
      email: email,
      password: password,
      role: role,
    );
    if (online) unawaited(synchronizeNow());
    return result;
  }

  Future<void> adminActivateLocalUser(User target) async {
    final actor = currentUser!;
    if (actor.role != 'ADMIN') {
      throw StateError('Hanya Admin yang dapat mengaktivasi akun online.');
    }
    if (onlineAuth?.configured != true || !onlineAuthActive) {
      throw StateError(
        'Aktivasi akun online memerlukan sesi Supabase Admin yang aktif.',
      );
    }
    await onlineAuth!.adminActivateLocalUser(
      name: target.name,
      email: target.email,
      role: target.role,
    );
    await repository.recordActivity(
      actor: actor,
      category: 'Pengguna',
      action: 'Aktivasi Online',
      description:
          'Mengirim undangan aktivasi Supabase kepada ${target.name} '
          '(${target.email}) tanpa memindahkan sandi lokal.',
    );
    notifyListeners();
  }

  Future<User> adminUpdateUser({
    required User target,
    required String name,
    required String email,
    required String role,
    String? newPassword,
  }) async {
    final actor = currentUser!;
    if (onlineAuth?.configured == true) {
      if (!onlineAuthActive) {
        throw StateError(
          'CRUD akun memerlukan sesi Supabase aktif. Coba lagi saat online.',
        );
      }
      await onlineAuth!.adminUpdateUser(
        currentEmail: target.email,
        name: name,
        email: email,
        role: role,
        newPassword: newPassword,
      );
    } else if (online) {
      await backend?.adminUpdateUser(
        currentEmail: target.email,
        name: name,
        email: email,
        password: newPassword,
        role: role,
      );
    }
    final result = await repository.updateUser(
      actor: actor,
      target: target,
      name: name,
      email: email,
      role: role,
      newPassword: newPassword,
    );
    if (online) unawaited(synchronizeNow());
    return result;
  }

  Future<void> adminDeleteUser(User target) async {
    if (onlineAuth?.configured == true) {
      if (!onlineAuthActive) {
        throw StateError(
          'CRUD akun memerlukan sesi Supabase aktif. Coba lagi saat online.',
        );
      }
      await onlineAuth!.adminDeleteUser(target.email);
    } else if (online) {
      await backend?.adminDeleteUser(target.email);
    }
    await repository.deleteUser(actor: currentUser!, target: target);
    if (online) unawaited(synchronizeNow());
  }

  Future<void> _handleRealtimeEvent(Map<String, dynamic> event) async {
    final actor = currentUser;
    if (event['type'] == 'database_change' ||
        event['type'] == 'realtime_connected') {
      _realtimeCatchupTimer?.cancel();
      _realtimeCatchupTimer = Timer(const Duration(milliseconds: 250), () {
        if (currentUser != null) unawaited(synchronizeNow());
      });
      return;
    }
    if (event['type'] == 'typing') {
      final ownRemoteId = actor?.remoteId;
      if (event['userId'] != ownRemoteId) {
        peerTyping = event['typing'] == true;
        _typingClearTimer?.cancel();
        if (peerTyping) {
          _typingClearTimer = Timer(const Duration(seconds: 3), () {
            peerTyping = false;
            notifyListeners();
          });
        }
        notifyListeners();
      }
      return;
    }
    if (event['type'] == 'presence') {
      final ownRemoteId = actor?.remoteId;
      final ids = (event['onlineUserIds'] as List? ?? const []).map(
        (e) => '$e',
      );
      peerOnline = ids.any((id) => id != ownRemoteId);
      notifyListeners();
      return;
    }
    if (actor == null ||
        event['type'] != 'message' ||
        event['senderEmail'] == actor.email)
      return;
    final key = event['messageId']?.toString();
    if (key == null) return;
    final exists =
        await (repository.db.select(repository.db.remoteIdentities)..where(
              (t) => t.entityType.equals('message') & t.entityKey.equals(key),
            ))
            .getSingleOrNull();
    if (exists != null) return;
    final sender =
        await (repository.db.select(repository.db.users)
              ..where((t) => t.email.equals(event['senderEmail'].toString())))
            .getSingleOrNull();
    if (sender == null) return;
    final id = await repository.db
        .into(repository.db.messages)
        .insert(
          MessagesCompanion.insert(
            senderId: sender.id,
            receiverId: actor.id,
            body: event['body'].toString(),
            status: const Value('DELIVERED'),
            sentAt: Value(
              DateTime.tryParse(event['sentAt']?.toString() ?? '')?.toLocal() ??
                  DateTime.now(),
            ),
          ),
        );
    await syncService?.registerRealtimeIdentity(
      key,
      id,
      0,
      syncedFromRemote: true,
    );
    await repository.recordActivity(
      actor: actor,
      category: 'Chat',
      action: 'Pesan real-time diterima',
      description: 'Pesan baru dari ${sender.name}.',
    );
    notifyListeners();
  }

  void registerUserActivity() {
    if (currentUser != null) _restartSessionTimer();
  }

  Future<void> updateSessionTimeout(int minutes) async {
    final actor = currentUser;
    if (actor == null ||
        actor.role != 'ADMIN' ||
        minutes < 5 ||
        minutes > 240) {
      throw StateError('Timeout sesi harus 5-240 menit dan diubah oleh admin.');
    }
    await repository.setSetting(
      actor: actor,
      key: 'session_timeout_minutes',
      value: '$minutes',
    );
    sessionTimeoutMinutes = minutes;
    _restartSessionTimer();
    notifyListeners();
  }

  Future<void> resetDemoData() async {
    final actor = currentUser;
    if (actor == null) return;
    currentUser = await repository.resetDemoData(actor);
    selectedTab = 0;
    _restartSessionTimer();
    notifyListeners();
  }

  void _restartSessionTimer() {
    _sessionTimer?.cancel();
    _sessionTimer = Timer(
      Duration(minutes: sessionTimeoutMinutes),
      _autoLogout,
    );
  }

  Future<void> _autoLogout() async {
    final actor = currentUser;
    if (actor == null) return;
    await repository.logout(actor);
    _manualLogout = true;
    try {
      await onlineAuth?.signOut();
    } finally {
      _manualLogout = false;
    }
    await repository.recordActivity(
      actor: actor,
      category: 'Autentikasi',
      action: 'Sesi berakhir',
      description: 'Sesi ditutup otomatis karena tidak ada aktivitas.',
    );
    currentUser = null;
    onlineAuthActive = false;
    offlineValidatedSession = false;
    onlineSessionExpiresAt = null;
    _syncTimer?.cancel();
    _realtimeCatchupTimer?.cancel();
    _typingClearTimer?.cancel();
    realtime?.disconnect();
    backend?.clearSession();
    online = false;
    selectedTab = 0;
    selectedMotherId = null;
    error = 'Sesi berakhir. Silakan masuk kembali.';
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _sessionTimer?.cancel();
    _syncTimer?.cancel();
    _realtimeSubscription?.cancel();
    _passwordRecoverySubscription?.cancel();
    _tokenRefreshSubscription?.cancel();
    _emailVerificationSubscription?.cancel();
    _sessionEndedSubscription?.cancel();
    _connectivitySubscription?.cancel();
    connectivity?.dispose();
    syncStatus.dispose();
    realtime?.dispose();
    backend?.close();
    super.dispose();
  }

  void selectTab(int value) {
    if (selectedTab == value) return;
    selectedTab = value;
    notifyListeners();
    final actor = currentUser;
    if (actor != null) {
      repository.recordActivity(
        actor: actor,
        category: 'Navigasi',
        action: 'Buka halaman',
        description: 'Membuka halaman ${_tabLabel(actor.role, value)}.',
      );
    }
  }

  Future<void> refresh() async {
    final actor = currentUser;
    if (actor != null) {
      await repository.recordActivity(
        actor: actor,
        category: 'Navigasi',
        action: 'Muat ulang',
        description: 'Memuat ulang data halaman aktif.',
      );
    }
    notifyListeners();
  }

  void trackPage(String page) {
    final actor = currentUser;
    if (actor == null) return;
    repository.recordActivity(
      actor: actor,
      category: 'Navigasi',
      action: 'Buka detail',
      description: 'Membuka halaman $page.',
    );
  }

  String _tabLabel(String role, int index) {
    final labels = switch (role) {
      'IBU_HAMIL' => [
        'Beranda',
        'Pemeriksaan',
        'Janji Temu',
        'Edukasi',
        'Profil',
      ],
      'BIDAN' => [
        'Beranda',
        'Ibu Hamil',
        'Pemeriksaan',
        'Janji Temu',
        'Profil',
      ],
      'ADMIN' => [
        'Dashboard',
        'Pengguna',
        'Artikel',
        'Master & Assignment',
        'Aktivitas',
        'Profil',
      ],
      _ => <String>[],
    };
    return index >= 0 && index < labels.length ? labels[index] : 'Menu';
  }
}
