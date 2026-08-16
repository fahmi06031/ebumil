import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' show ClientException;

enum OnlineAuthOutcome {
  success,
  invalidCredentials,
  unavailable,
  profileMissing,
  emailNotVerified,
  disabledAccount,
}

class OnlineIdentity {
  const OnlineIdentity({
    required this.id,
    required this.email,
    required this.name,
    required this.role,
  });
  final String id;
  final String email;
  final String name;
  final String role;
}

class OnlineAuthResult {
  const OnlineAuthResult(this.outcome, {this.identity, this.message});
  final OnlineAuthOutcome outcome;
  final OnlineIdentity? identity;
  final String? message;
}

class OnlineRegistrationResult {
  const OnlineRegistrationResult({
    required this.created,
    required this.confirmationRequired,
    this.message,
  });
  final bool created;
  final bool confirmationRequired;
  final String? message;
}

class OnlineActionResult {
  const OnlineActionResult({required this.success, this.message});
  final bool success;
  final String? message;
}

class _DisabledAccountException implements Exception {
  const _DisabledAccountException();
}

abstract interface class OnlineAuthService {
  bool get configured;
  String get providerLabel;
  String? get initializationError;
  DateTime? get sessionExpiresAt;
  bool get lastRestoreWasUnavailable;
  Future<OnlineAuthResult> signIn(String email, String password);
  Future<OnlineRegistrationResult> signUp(
    String name,
    String email,
    String password,
  );
  Future<OnlineIdentity?> restoreIdentity();
  Future<void> signOut();
  Stream<void> get passwordRecoveryEvents;
  Stream<OnlineIdentity?> get tokenRefreshEvents;
  Stream<OnlineIdentity?> get emailVerifiedEvents;
  Stream<void> get sessionEndedEvents;
  Future<OnlineActionResult> requestPasswordReset(String email);
  Future<OnlineActionResult> resendEmailVerification(String email);
  Future<OnlineActionResult> updatePassword(String newPassword);
  Future<void> adminCreateUser({
    required String name,
    required String email,
    required String password,
    required String role,
  });
  Future<void> adminActivateLocalUser({
    required String name,
    required String email,
    required String role,
  });
  Future<void> adminUpdateUser({
    required String currentEmail,
    required String name,
    required String email,
    required String role,
    String? newPassword,
  });
  Future<void> adminDeleteUser(String email);
}

class SupabaseOnlineAuthService implements OnlineAuthService {
  SupabaseOnlineAuthService._({this.client, this.initializationError});

  final SupabaseClient? client;
  bool _lastRestoreWasUnavailable = false;
  @override
  final String? initializationError;

  static const configuredUrl = String.fromEnvironment('SUPABASE_URL');
  static const configuredPublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
  );
  static const configuredAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  static const configuredPasswordRedirectUrl = String.fromEnvironment(
    'SUPABASE_PASSWORD_REDIRECT_URL',
  );
  static const configuredEmailRedirectUrl = String.fromEnvironment(
    'SUPABASE_EMAIL_REDIRECT_URL',
  );

  static Future<SupabaseOnlineAuthService> initialize() async {
    final key = configuredPublishableKey.isNotEmpty
        ? configuredPublishableKey
        : configuredAnonKey;
    if (configuredUrl.isEmpty || key.isEmpty) {
      return SupabaseOnlineAuthService._();
    }
    try {
      await Supabase.initialize(
        url: configuredUrl,
        publishableKey: key,
        authOptions: const FlutterAuthClientOptions(autoRefreshToken: true),
      );
      return SupabaseOnlineAuthService._(client: Supabase.instance.client);
    } catch (error) {
      return SupabaseOnlineAuthService._(
        initializationError: 'Supabase gagal diinisialisasi: $error',
      );
    }
  }

  @override
  bool get configured => client != null;
  @override
  String get providerLabel => configured ? 'Supabase Auth' : 'Offline lokal';

  @override
  DateTime? get sessionExpiresAt {
    final seconds = client?.auth.currentSession?.expiresAt;
    return seconds == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(
            seconds * 1000,
            isUtc: true,
          ).toLocal();
  }

  @override
  bool get lastRestoreWasUnavailable => _lastRestoreWasUnavailable;

  @override
  Stream<void> get passwordRecoveryEvents {
    final supabase = client;
    if (supabase == null) return const Stream.empty();
    return supabase.auth.onAuthStateChange
        .where((event) => event.event == AuthChangeEvent.passwordRecovery)
        .map((_) {});
  }

  @override
  Stream<OnlineIdentity?> get tokenRefreshEvents {
    final supabase = client;
    if (supabase == null) return const Stream.empty();
    return supabase.auth.onAuthStateChange
        .where((event) => event.event == AuthChangeEvent.tokenRefreshed)
        .asyncMap((event) async {
          final user = event.session?.user;
          if (user == null) return null;
          return _identityOrNull(user);
        });
  }

  @override
  Stream<OnlineIdentity?> get emailVerifiedEvents {
    final supabase = client;
    if (supabase == null) return const Stream.empty();
    return supabase.auth.onAuthStateChange
        .where(
          (event) =>
              event.event == AuthChangeEvent.signedIn ||
              event.event == AuthChangeEvent.userUpdated,
        )
        .where((event) => event.session?.user.emailConfirmedAt != null)
        .asyncMap((event) async {
          final user = event.session?.user;
          if (user == null) return null;
          return _identityOrNull(user);
        });
  }

  @override
  Stream<void> get sessionEndedEvents {
    final supabase = client;
    if (supabase == null) return const Stream.empty();
    return supabase.auth.onAuthStateChange
        .where((event) => event.event == AuthChangeEvent.signedOut)
        .map((_) {});
  }

  @override
  Future<OnlineAuthResult> signIn(String email, String password) async {
    final supabase = client;
    if (supabase == null) {
      return const OnlineAuthResult(OnlineAuthOutcome.unavailable);
    }
    try {
      final response = await supabase.auth.signInWithPassword(
        email: email.trim().toLowerCase(),
        password: password,
      );
      final user = response.user;
      if (user == null) {
        return const OnlineAuthResult(
          OnlineAuthOutcome.invalidCredentials,
          message: 'Supabase tidak mengembalikan identitas pengguna.',
        );
      }
      final identity = await _identityFor(user);
      if (identity == null) {
        return const OnlineAuthResult(
          OnlineAuthOutcome.profileMissing,
          message: 'Profil Supabase belum tersedia atau akun dinonaktifkan.',
        );
      }
      return OnlineAuthResult(OnlineAuthOutcome.success, identity: identity);
    } on _DisabledAccountException {
      await signOut();
      return const OnlineAuthResult(
        OnlineAuthOutcome.disabledAccount,
        message: 'Akun telah dinonaktifkan. Hubungi administrator.',
      );
    } on AuthRetryableFetchException catch (error) {
      return OnlineAuthResult(
        OnlineAuthOutcome.unavailable,
        message: error.message,
      );
    } on AuthException catch (error) {
      if (error.code == 'user_banned') {
        return const OnlineAuthResult(
          OnlineAuthOutcome.disabledAccount,
          message: 'Akun telah dinonaktifkan. Hubungi administrator.',
        );
      }
      if (error.code == 'email_not_confirmed') {
        return OnlineAuthResult(
          OnlineAuthOutcome.emailNotVerified,
          message: 'Email belum diverifikasi. Periksa email atau kirim ulang.',
        );
      }
      final unavailable =
          error.statusCode == null ||
          (int.tryParse(error.statusCode!) ?? 0) >= 500;
      return OnlineAuthResult(
        unavailable
            ? OnlineAuthOutcome.unavailable
            : OnlineAuthOutcome.invalidCredentials,
        message: error.message,
      );
    } catch (error) {
      return OnlineAuthResult(OnlineAuthOutcome.unavailable, message: '$error');
    }
  }

  @override
  Future<OnlineRegistrationResult> signUp(
    String name,
    String email,
    String password,
  ) async {
    final supabase = client;
    if (supabase == null) {
      return const OnlineRegistrationResult(
        created: false,
        confirmationRequired: false,
        message: 'Supabase belum dikonfigurasi.',
      );
    }
    try {
      final response = await supabase.auth.signUp(
        email: email.trim().toLowerCase(),
        password: password,
        emailRedirectTo: _emailRedirectUrl,
        data: {'name': name.trim()},
      );
      return OnlineRegistrationResult(
        created: response.user != null,
        confirmationRequired: response.session == null,
      );
    } on AuthException catch (error) {
      return OnlineRegistrationResult(
        created: false,
        confirmationRequired: false,
        message: error.message,
      );
    } catch (error) {
      return OnlineRegistrationResult(
        created: false,
        confirmationRequired: false,
        message: '$error',
      );
    }
  }

  @override
  Future<OnlineIdentity?> restoreIdentity() async {
    _lastRestoreWasUnavailable = false;
    final supabase = client;
    var session = supabase?.auth.currentSession;
    if (supabase == null || session == null) return null;
    try {
      if (session.isExpired) {
        session = (await supabase.auth.refreshSession()).session;
        if (session == null) return null;
      }
      final response = await supabase.auth.getUser(session.accessToken);
      final user = response.user;
      if (user == null) return null;
      return await _identityFor(user);
    } on _DisabledAccountException {
      await signOut();
      return null;
    } on AuthRetryableFetchException {
      _lastRestoreWasUnavailable = true;
      return null;
    } on ClientException {
      _lastRestoreWasUnavailable = true;
      return null;
    } on AuthException catch (error) {
      _lastRestoreWasUnavailable =
          error.statusCode == null ||
          (int.tryParse(error.statusCode!) ?? 0) >= 500;
      return null;
    }
  }

  Future<OnlineIdentity?> _identityFor(User user) async {
    final row = await client!
        .from('profiles')
        .select('name,email,role,is_active,deleted_at')
        .eq('id', user.id)
        .maybeSingle();
    if (row == null) {
      return null;
    }
    if (row['is_active'] != true || row['deleted_at'] != null) {
      throw const _DisabledAccountException();
    }
    final role = row['role']?.toString() ?? '';
    if (!{'IBU_HAMIL', 'BIDAN', 'ADMIN'}.contains(role)) return null;
    return OnlineIdentity(
      id: user.id,
      email: row['email']?.toString() ?? user.email ?? '',
      name: row['name']?.toString() ?? 'Pengguna SIP BUMIL',
      role: role,
    );
  }

  Future<OnlineIdentity?> _identityOrNull(User user) async {
    try {
      return await _identityFor(user);
    } on _DisabledAccountException {
      return null;
    }
  }

  @override
  Future<void> signOut() async {
    try {
      await client?.auth.signOut(scope: SignOutScope.local);
    } catch (_) {
      // Sesi lokal aplikasi tetap ditutup walaupun jaringan sedang putus.
    }
  }

  @override
  Future<OnlineActionResult> requestPasswordReset(String email) async {
    final supabase = client;
    if (supabase == null) {
      return const OnlineActionResult(
        success: false,
        message: 'Reset password memerlukan konfigurasi Supabase.',
      );
    }
    final redirectUrl = configuredPasswordRedirectUrl.isNotEmpty
        ? configuredPasswordRedirectUrl
        : kIsWeb
        ? '${Uri.base.origin}/'
        : null;
    try {
      await supabase.auth.resetPasswordForEmail(
        email.trim().toLowerCase(),
        redirectTo: redirectUrl,
      );
      return const OnlineActionResult(success: true);
    } on AuthException catch (error) {
      return OnlineActionResult(success: false, message: error.message);
    } catch (_) {
      return const OnlineActionResult(
        success: false,
        message: 'Layanan reset password sedang tidak dapat dijangkau.',
      );
    }
  }

  @override
  Future<OnlineActionResult> resendEmailVerification(String email) async {
    final supabase = client;
    if (supabase == null) {
      return const OnlineActionResult(
        success: false,
        message: 'Verifikasi email memerlukan konfigurasi Supabase.',
      );
    }
    try {
      await supabase.auth.resend(
        type: OtpType.signup,
        email: email.trim().toLowerCase(),
        emailRedirectTo: _emailRedirectUrl,
      );
      return const OnlineActionResult(success: true);
    } on AuthException catch (error) {
      return OnlineActionResult(success: false, message: error.message);
    } catch (_) {
      return const OnlineActionResult(
        success: false,
        message: 'Layanan verifikasi email sedang tidak dapat dijangkau.',
      );
    }
  }

  String? get _emailRedirectUrl {
    if (configuredEmailRedirectUrl.isNotEmpty) {
      return configuredEmailRedirectUrl;
    }
    if (configuredPasswordRedirectUrl.isNotEmpty) {
      return configuredPasswordRedirectUrl;
    }
    return kIsWeb ? '${Uri.base.origin}/' : null;
  }

  @override
  Future<OnlineActionResult> updatePassword(String newPassword) async {
    final supabase = client;
    if (supabase == null || supabase.auth.currentSession == null) {
      return const OnlineActionResult(
        success: false,
        message: 'Tautan pemulihan tidak valid atau telah kedaluwarsa.',
      );
    }
    try {
      final response = await supabase.auth.updateUser(
        UserAttributes(password: newPassword),
      );
      if (response.user == null) {
        return const OnlineActionResult(
          success: false,
          message: 'Supabase tidak dapat memperbarui kata sandi.',
        );
      }
      return const OnlineActionResult(success: true);
    } on AuthException catch (error) {
      return OnlineActionResult(success: false, message: error.message);
    } catch (_) {
      return const OnlineActionResult(
        success: false,
        message: 'Layanan pemulihan sedang tidak dapat dijangkau.',
      );
    }
  }

  Future<OnlineActionResult> updateOwnProfileName(String name) async {
    final supabase = client;
    final user = supabase?.auth.currentUser;
    if (supabase == null || user == null) {
      return const OnlineActionResult(
        success: false,
        message: 'Sesi Supabase tidak aktif.',
      );
    }
    final normalized = name.trim().replaceAll(RegExp(r'\s+'), ' ');
    try {
      final row = await supabase
          .from('profiles')
          .select('version')
          .eq('id', user.id)
          .single();
      final version = (row['version'] as num?)?.toInt() ?? 1;
      await supabase
          .from('profiles')
          .update({
            'name': normalized,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
            'updated_by': user.id,
            'version': version + 1,
          })
          .eq('id', user.id)
          .select('id')
          .single();
      return const OnlineActionResult(success: true);
    } on PostgrestException catch (error) {
      return OnlineActionResult(success: false, message: error.message);
    } catch (_) {
      return const OnlineActionResult(
        success: false,
        message: 'Nama belum dapat disimpan ke Supabase.',
      );
    }
  }

  Future<OnlineActionResult> changePasswordWithCurrent({
    required String currentPassword,
    required String newPassword,
  }) async {
    final supabase = client;
    if (supabase == null || supabase.auth.currentSession == null) {
      return const OnlineActionResult(
        success: false,
        message: 'Sesi Supabase tidak aktif.',
      );
    }
    try {
      final response = await supabase.auth.updateUser(
        UserAttributes(password: newPassword, currentPassword: currentPassword),
      );
      return OnlineActionResult(
        success: response.user != null,
        message: response.user == null
            ? 'Supabase tidak dapat memperbarui kata sandi.'
            : null,
      );
    } on AuthException catch (error) {
      return OnlineActionResult(success: false, message: error.message);
    } catch (_) {
      return const OnlineActionResult(
        success: false,
        message: 'Kata sandi belum dapat diperbarui di Supabase.',
      );
    }
  }

  Future<OnlineActionResult> uploadOwnProfilePhoto({
    required Uint8List bytes,
    required String mimeType,
  }) async {
    final supabase = client;
    final user = supabase?.auth.currentUser;
    if (supabase == null || user == null) {
      return const OnlineActionResult(
        success: false,
        message: 'Sesi Supabase tidak aktif.',
      );
    }
    try {
      await supabase.storage
          .from('profile-media')
          .uploadBinary(
            '${user.id}/avatar',
            bytes,
            fileOptions: FileOptions(
              contentType: mimeType,
              cacheControl: '3600',
              upsert: true,
            ),
          );
      return const OnlineActionResult(success: true);
    } on StorageException catch (error) {
      return OnlineActionResult(success: false, message: error.message);
    } catch (_) {
      return const OnlineActionResult(
        success: false,
        message: 'Foto belum dapat diunggah ke Supabase.',
      );
    }
  }

  Future<Uint8List?> downloadOwnProfilePhoto() async {
    final supabase = client;
    final user = supabase?.auth.currentUser;
    if (supabase == null || user == null) return null;
    try {
      return await supabase.storage
          .from('profile-media')
          .download('${user.id}/avatar');
    } on StorageException catch (error) {
      if (error.statusCode == '404' || error.statusCode == '400') return null;
      rethrow;
    }
  }

  @override
  Future<void> adminCreateUser({
    required String name,
    required String email,
    required String password,
    required String role,
  }) => _invokeAdmin({
    'action': 'create',
    'name': name.trim(),
    'email': email.trim().toLowerCase(),
    'password': password,
    'role': role,
  });

  @override
  Future<void> adminActivateLocalUser({
    required String name,
    required String email,
    required String role,
  }) => _invokeAdmin({
    'action': 'activate-local',
    'name': name.trim(),
    'email': email.trim().toLowerCase(),
    'role': role,
  });

  @override
  Future<void> adminUpdateUser({
    required String currentEmail,
    required String name,
    required String email,
    required String role,
    String? newPassword,
  }) => _invokeAdmin({
    'action': 'update',
    'currentEmail': currentEmail.trim().toLowerCase(),
    'name': name.trim(),
    'email': email.trim().toLowerCase(),
    'role': role,
    if (newPassword?.isNotEmpty == true) 'password': newPassword,
  });

  @override
  Future<void> adminDeleteUser(String email) =>
      _invokeAdmin({'action': 'delete', 'email': email.trim().toLowerCase()});

  Future<void> _invokeAdmin(Map<String, dynamic> body) async {
    final supabase = client;
    if (supabase == null || supabase.auth.currentSession == null) {
      throw StateError('Sesi Supabase tidak aktif.');
    }
    final response = await supabase.functions.invoke('admin-users', body: body);
    if (response.status < 200 || response.status >= 300) {
      final data = response.data;
      final message = data is Map ? data['error']?.toString() : null;
      throw StateError(message ?? 'Operasi akun Supabase gagal.');
    }
  }
}
