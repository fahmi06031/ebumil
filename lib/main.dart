import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' as riverpod;
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';

import 'app/design_system/app_theme.dart';
import 'data/app_database.dart';
import 'data/app_repository.dart';
import 'data/remote_data_source.dart';
import 'state/app_state.dart';
import 'state/sync_status_provider.dart';
import 'services/backend_api_client.dart';
import 'services/connectivity_service.dart';
import 'services/online_auth_service.dart';
import 'services/realtime_chat_service.dart';
import 'services/sync_service.dart';
import 'services/supabase_sync_transport.dart';
import 'ui/screens/auth_screens.dart';
import 'ui/screens/role_shell.dart';
import 'ui/components/app_components.dart';

final appStateProvider = riverpod.ChangeNotifierProvider<AppState>(
  (_) => throw StateError('AppState harus diberikan pada root aplikasi.'),
);

String roleHomeForRole(String role) => switch (role) {
  'ADMIN' => '/app/admin',
  'BIDAN' => '/app/bidan',
  _ => '/app/ibu',
};

String? appRedirectFor({
  required String location,
  required String? role,
  required bool passwordRecoveryPending,
}) {
  final recoveryRoute = location == '/reset-password';
  if (passwordRecoveryPending && !recoveryRoute) return '/reset-password';
  if (!passwordRecoveryPending && recoveryRoute) return '/login';

  final authRoute =
      location == '/login' ||
      location == '/register' ||
      location == '/forgot-password' ||
      recoveryRoute;
  if (role == null) return authRoute ? null : '/login';

  final expectedHome = roleHomeForRole(role);
  if (authRoute || location == '/app') return expectedHome;
  if (location.startsWith('/app/') && !location.startsWith(expectedHome)) {
    return expectedHome;
  }
  return null;
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('id_ID');
  final database = AppDatabase();
  final onlineAuth = await SupabaseOnlineAuthService.initialize();
  final backend = BackendApiClient();
  final syncTransport = onlineAuth.client == null
      ? backend
      : SupabaseSyncTransport(onlineAuth.client!);
  final remoteDataSource = RemoteDataSource(syncTransport);
  final connectivity = ConnectivityService(remoteDataSource);
  final state = AppState(
    AppRepository(database),
    backend: backend,
    syncService: SyncService(
      database,
      syncTransport,
      remoteDataSource: remoteDataSource,
    ),
    connectivity: connectivity,
    realtime: RealtimeChatService(backend, supabase: onlineAuth.client),
    onlineAuth: onlineAuth,
  );
  runApp(SipBumilApp(state: state));
}

class SipBumilApp extends StatefulWidget {
  const SipBumilApp({super.key, required this.state});

  final AppState state;

  @override
  State<SipBumilApp> createState() => _SipBumilAppState();
}

class _SipBumilAppState extends State<SipBumilApp> {
  late final GoRouter router;

  @override
  void initState() {
    super.initState();
    router = GoRouter(
      initialLocation: '/login',
      refreshListenable: widget.state,
      redirect: (_, route) {
        return appRedirectFor(
          location: route.matchedLocation,
          role: widget.state.currentUser?.role,
          passwordRecoveryPending: widget.state.passwordRecoveryPending,
        );
      },
      routes: [
        GoRoute(path: '/login', builder: (_, __) => const LoginScreen()),
        GoRoute(path: '/register', builder: (_, __) => const RegisterScreen()),
        GoRoute(
          path: '/forgot-password',
          builder: (_, __) => const ForgotPasswordScreen(),
        ),
        GoRoute(
          path: '/reset-password',
          builder: (_, __) => const ResetPasswordScreen(),
        ),
        GoRoute(path: '/app', builder: (_, __) => const RoleShell()),
        GoRoute(path: '/app/ibu', builder: (_, __) => const RoleShell()),
        GoRoute(path: '/app/bidan', builder: (_, __) => const RoleShell()),
        GoRoute(path: '/app/admin', builder: (_, __) => const RoleShell()),
      ],
    );
    unawaited(widget.state.initialize());
  }

  @override
  void dispose() {
    router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => riverpod.ProviderScope(
    overrides: [appStateProvider.overrideWith((_) => widget.state)],
    child: riverpod.Consumer(
      builder: (_, ref, __) {
        final state = ref.watch(appStateProvider);
        return MultiProvider(
          providers: [
            ChangeNotifierProvider<AppState>.value(value: state),
            ChangeNotifierProvider<SyncStatusProvider>.value(
              value: state.syncStatus,
            ),
          ],
          child: MaterialApp.router(
            title: 'SIP BUMIL Wabula',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light,
            routerConfig: router,
            builder: (_, child) {
              final content = state.initializing
                  ? const AppSoftGradientScaffold(
                      child: AppLoadingState(
                        message: 'Menyiapkan SIP BUMIL...',
                      ),
                    )
                  : state.initializationError != null
                  ? AppSoftGradientScaffold(
                      child: AppErrorState(
                        message: state.initializationError!,
                        onRetry: () => unawaited(state.initialize()),
                      ),
                    )
                  : child ?? const SizedBox.shrink();
              return Listener(
                behavior: HitTestBehavior.translucent,
                onPointerDown: (_) => state.registerUserActivity(),
                child: content,
              );
            },
          ),
        );
      },
    ),
  );
}
