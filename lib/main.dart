import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:rapid_app/core/theme/app_theme.dart';
import 'package:rapid_app/core/theme/theme_cubit.dart';
import 'package:rapid_app/core/services/api_service.dart';
import 'package:rapid_app/core/services/auth_event_bus.dart';
import 'package:rapid_app/core/services/obd_service.dart';
import 'package:rapid_app/core/services/device_info_service.dart';
import 'package:rapid_app/core/services/device_service.dart';
import 'package:rapid_app/core/services/push_notification_service.dart';
import 'package:rapid_app/core/services/user_service.dart';
import 'package:rapid_app/core/services/schedule_service.dart';
import 'package:rapid_app/core/services/session_service.dart';
import 'package:rapid_app/core/utils/shared_prefs_helper.dart';
import 'package:rapid_app/features/notifications/presentation/screens/bloc/notification_bloc.dart';
import 'package:rapid_app/features/bluetooth/presentation/screens/bloc/bluetooth_bloc.dart';
import 'package:rapid_app/features/bluetooth/presentation/screens/bloc/obd_scan_bloc.dart';
import 'package:rapid_app/core/services/obd_connection_service.dart';
import 'package:rapid_app/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:rapid_app/features/auth/domain/repositories/auth_repository.dart';
import 'package:rapid_app/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:rapid_app/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:rapid_app/features/auth/presentation/bloc/auth_state.dart';
import 'package:rapid_app/features/marketplace/marketplace_navigation.dart';
import 'package:rapid_app/features/marketplace/presentation/widgets/maps.dart';
import 'package:rapid_app/features/marketplace/state/marketplace.dart';
import 'package:rapid_app/route_names.dart';
import 'package:rapid_app/router.dart';
import 'package:rapid_app/core/utils/snackbar_utils.dart';
import 'package:rapid_app/firebase_options.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:rapid_app/core/widgets/notification_banner_overlay.dart';
import 'package:rapid_app/core/widgets/offline_banner_overlay.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize Firebase
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // Register background message handler (must be top-level)
  FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

  final prefs = await SharedPreferences.getInstance();
  final sharedPrefsHelper = SharedPrefsHelper(prefs);
  final deviceInfoService = DeviceInfoService(sharedPrefsHelper);
  final apiService = ApiService(
    sharedPrefsHelper,
    prefs,
    deviceInfo: deviceInfoService,
  );
  final obdService = ObdService(apiService);
  final obdConnectionService = ObdConnectionService();
  final deviceService = DeviceService(apiService);
  final pushNotificationService = PushNotificationService(deviceService, sharedPrefsHelper);
  final userService = UserService(apiService);
  final scheduleService = ScheduleService(apiService);
  final sessionService = SessionService(apiService);
  final marketplace = Marketplace(apiService, sharedPrefsHelper);
  await MapSupport.check();

  // Initialize FCM permissions and listeners (non-blocking)
  unawaited(pushNotificationService.initialize());

  // Set preferred orientations
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  final router = buildRouter('/${AppRoutes.splash}');

  // Auth Dependencies
  final authRemoteDataSource = AuthRemoteDataSourceImpl(apiService, deviceInfoService);
  final AuthRepository authRepository = AuthRepositoryImpl(
    authRemoteDataSource,
  );

  runApp(
    MultiRepositoryProvider(
      providers: [
        RepositoryProvider.value(value: sharedPrefsHelper),
        RepositoryProvider.value(value: apiService),
        RepositoryProvider.value(value: authRepository),
        RepositoryProvider.value(value: obdService),
        RepositoryProvider.value(value: obdConnectionService),
        RepositoryProvider.value(value: deviceService),
        RepositoryProvider.value(value: pushNotificationService),
        RepositoryProvider.value(value: userService),
        RepositoryProvider.value(value: scheduleService),
        RepositoryProvider.value(value: sessionService),
        RepositoryProvider.value(value: marketplace),
      ],
      child: MultiBlocProvider(
        providers: [
          BlocProvider(create: (context) => NotificationBloc(apiService)),
          BlocProvider(
            create: (context) => BluetoothBloc(obdConnectionService),
          ),
          BlocProvider(
            create: (context) => ObdScanBloc(obdService, obdConnectionService),
          ),
          BlocProvider(
            create: (context) => AuthBloc(
              authRepository,
              sharedPrefsHelper,
              userService,
              pushNotificationService,
            ),
          ),
          BlocProvider(create: (context) => ThemeCubit(sharedPrefsHelper)),
        ],
        child: MainApp(router: router),
      ),
    ),
  );
}

class MainApp extends StatefulWidget {
  final GoRouter router;
  const MainApp({super.key, required this.router});

  @override
  State<MainApp> createState() => _MainAppState();
}

class _MainAppState extends State<MainApp> with WidgetsBindingObserver {
  late final StreamSubscription<AuthEvent> _authSubscription;
  late final Marketplace _marketplace = context.read<Marketplace>();
  late final PushNotificationService _push = context
      .read<PushNotificationService>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _authSubscription = AuthEventBus.instance.stream.listen(_onAuthEvent);
    _push.opened.addListener(_openTappedNotification);
    // A tap that started the app waits until the first real screen is there
    widget.router.routerDelegate.addListener(_openTappedNotification);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _marketplace.enterForeground();
    } else if (state == AppLifecycleState.paused) {
      _marketplace.enterBackground();
    }
  }

  void _openTappedNotification() {
    if (_push.opened.value == null || !_marketplace.isSignedIn) return;
    if (!_isInsideApp()) return;
    final data = _push.takeOpened()!;
    final target = notificationTarget(
      data['category']?.toString(),
      data['entity_id']?.toString(),
      data['audience']?.toString(),
    );
    // The router may be in the middle of a change
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (target == null) {
        widget.router.pushNamed(AppRoutes.notification);
      } else {
        openNotificationTarget(widget.router, _marketplace.prefs, target);
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  /// Whether the user is past the splash and sign-in screens.
  bool _isInsideApp() {
    final open = widget.router.routerDelegate.currentConfiguration;
    if (open.isEmpty) return false;
    final first = open.matches.first;
    return first is ShellRouteMatch;
  }

  void _signOutOfMarketplace() {
    context.read<ObdService>().clearCache();
    unawaited(_marketplace.signOut());
  }

  void _onAuthEvent(AuthEvent event) {
    _signOutOfMarketplace();
    final (title, message) = switch (event) {
      AuthEvent.sessionExpired => (
        'Session Expired',
        'Your session has expired. Please log in again to continue.',
      ),
      AuthEvent.sessionEnded => (
        'Signed Out',
        'Your session was ended. Please log in again to continue.',
      ),
      AuthEvent.termsRequired => (
        'Accept Our Terms',
        'Sign in with Google again to accept the terms and continue.',
      ),
      AuthEvent.accountDeactivated => (
        'Account Deactivated',
        'Your account has been deactivated. Please contact support.',
      ),
    };

    // Navigate to the auth screen, clearing the entire stack.
    // GoRouter.go replaces the entire navigation stack.
    final ctx = rootNavigatorKey.currentContext;
    if (ctx != null) {
      GoRouter.of(ctx).go('/${AppRoutes.auth}');
    }

    // Show a non-blocking dialog on top of the auth screen.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = rootNavigatorKey.currentContext;
      if (ctx == null) return;
      showDialog<void>(
        context: ctx,
        barrierDismissible: false,
        builder: (dialogCtx) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _push.opened.removeListener(_openTappedNotification);
    widget.router.routerDelegate.removeListener(_openTappedNotification);
    _authSubscription.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScreenUtilInit(
      designSize: const Size(430, 932),
      minTextAdapt: true,
      splitScreenMode: true,
      builder: (context, child) {
        return BlocBuilder<ThemeCubit, ThemeMode>(
          builder: (context, themeMode) {
            return MaterialApp.router(
              scaffoldMessengerKey: scaffoldMessengerKey,
              debugShowCheckedModeBanner: false,
              theme: AppTheme.lightTheme,
              darkTheme: AppTheme.darkTheme,
              themeMode: themeMode,
              routerConfig: widget.router,
              builder: (context, routerChild) {
                return BlocListener<AuthBloc, AuthState>(
                  listenWhen: (_, state) => state is AuthLoggedOut,
                  listener: (_, _) => _signOutOfMarketplace(),
                  child: OfflineBannerOverlay(
                    child: NotificationBannerOverlay(
                      child: routerChild ?? const SizedBox.shrink(),
                    ),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }
}
