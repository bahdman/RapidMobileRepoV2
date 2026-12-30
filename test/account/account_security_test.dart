import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:pinput/pinput.dart';
import 'package:rapid_app/core/services/push_notification_service.dart';
import 'package:rapid_app/core/services/session_service.dart';
import 'package:rapid_app/core/services/user_service.dart';
import 'package:rapid_app/core/theme/app_theme.dart';
import 'package:rapid_app/core/theme/theme_cubit.dart';
import 'package:rapid_app/core/utils/shared_prefs_helper.dart';
import 'package:rapid_app/core/utils/snackbar_utils.dart';
import 'package:rapid_app/features/account/presentation/screens/change_email_screen.dart';
import 'package:rapid_app/features/account/presentation/screens/change_password_screen.dart';
import 'package:rapid_app/features/account/presentation/screens/profile_screen.dart';
import 'package:rapid_app/features/account/presentation/screens/sessions_screen.dart';
import 'package:rapid_app/features/account/presentation/screens/settings_screen.dart';
import 'package:rapid_app/features/marketplace/state/marketplace.dart';
import 'package:rapid_app/route_names.dart';

import '../auth/auth_test_helpers.dart';
import '../marketplace/marketplace_test_helpers.dart' show FakeApi;

DeviceSession _session(String id, {String? name, bool current = false}) =>
    DeviceSession(
      sessionId: id,
      deviceName: name,
      platform: 0,
      osVersion: '15',
      appVersion: '1.2.0',
      signInMethod: 'Google',
      lastActiveAt: DateTime.now().subtract(const Duration(hours: 2)),
      isCurrent: current,
    );

class _FakeSessions implements SessionService {
  List<DeviceSession> sessions = [
    _session('a', name: 'Pixel 9', current: true),
    _session('b', name: 'iPhone 14'),
    _session('c'),
  ];
  Object? loadError;
  Object? endError;

  @override
  Future<List<DeviceSession>> getSessions() async {
    if (loadError != null) throw loadError!;
    return [...sessions];
  }

  @override
  Future<void> endSession(String id) async {
    if (endError != null) throw endError!;
    sessions = sessions.where((s) => s.sessionId != id).toList();
  }

  @override
  Future<void> endOtherSessions() async =>
      sessions = sessions.where((s) => s.isCurrent).toList();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeUsers implements UserService {
  final List<Map<String, String?>> calls = [];
  Object? passwordError;

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
    required String confirmPassword,
  }) async {
    calls.add({
      'current': currentPassword,
      'new': newPassword,
      'confirm': confirmPassword,
    });
    if (passwordError != null) throw passwordError!;
  }

  @override
  Future<UserProfile?> getUserProfile({bool refresh = false}) async =>
      UserProfile.fromJson({'firstName': 'Ada', 'email': 'ada@example.com'});

  @override
  Future<UserProfile?> updateUserProfile({
    required String email,
    required String firstName,
    required String lastName,
    required String phoneNumber,
  }) async {
    calls.add({'first': firstName, 'last': lastName});
    return getUserProfile();
  }

  @override
  Future<String> requestEmailChange({
    required String newEmail,
    String? currentPassword,
  }) async {
    calls.add({'email': newEmail, 'password': currentPassword});
    return 'challenge-1';
  }

  @override
  Future<void> confirmEmailChange({
    required String challengeId,
    required String otp,
  }) async => calls.add({'challenge': challengeId, 'otp': otp});

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(loadAppFonts);

  Future<void> pump(
    WidgetTester tester,
    Widget screen, {
    SessionService? sessions,
    UserService? users,
    SharedPrefsHelper? prefs,
    ThemeMode mode = ThemeMode.light,
    ValueChanged<Object?>? onResult,
  }) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final savedPrefs = prefs ?? await buildPrefs();
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, _) => Scaffold(
            body: TextButton(
              onPressed: () async {
                final result = await context.push('/s');
                onResult?.call(result);
              },
              child: const Text('open'),
            ),
          ),
        ),
        GoRoute(path: '/s', builder: (_, _) => screen),
        GoRoute(
          path: '/change-password',
          name: AppRoutes.changePassword,
          builder: (_, _) => const ChangePasswordScreen(),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<SessionService>.value(
            value: sessions ?? _FakeSessions(),
          ),
          RepositoryProvider<UserService>.value(value: users ?? _FakeUsers()),
          RepositoryProvider.value(value: savedPrefs),
          RepositoryProvider(
            create: (_) => Marketplace(FakeApi({}), savedPrefs),
          ),
          RepositoryProvider<PushNotificationService>.value(
            value: FakePushService(),
          ),
        ],
        child: BlocProvider(
          create: (_) => ThemeCubit(savedPrefs),
          child: ScreenUtilInit(
            designSize: const Size(430, 932),
            builder: (_, _) => MaterialApp.router(
              scaffoldMessengerKey: scaffoldMessengerKey,
              theme: AppTheme.lightTheme,
              darkTheme: AppTheme.darkTheme,
              themeMode: mode,
              routerConfig: router,
            ),
          ),
        ),
      ),
    );
    await settle(tester);
    await tester.tap(find.text('open'));
    await settle(tester);
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder.hitTestable());
    await settle(tester);
  }

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('signs out one device, then all others ($mode)', (tester) async {
      await pump(tester, const SessionsScreen(), mode: mode);
      expect(find.text('Pixel 9'), findsOneWidget);
      expect(find.text('Active now'), findsOneWidget);
      expect(find.text('Unknown device'), findsOneWidget);
      expect(find.text('Android 15 · Rapid 1.2.0'), findsNWidgets(3));
      expect(find.text('Last active 2 hours ago'), findsNWidgets(2));
      expect(find.text('Sign out'), findsNWidgets(2));

      await tap(tester, find.text('Sign out').first);
      expect(find.text('Sign out iPhone 14?'), findsOneWidget);
      await tap(tester, find.text('Yes, sign out'));
      expect(find.text('iPhone 14'), findsNothing);

      await tap(tester, find.text('Sign out all other devices'));
      await tap(tester, find.text('Yes, sign out'));
      expect(find.text("You're not signed in anywhere else."), findsOneWidget);
      expect(find.text('Sign out all other devices'), findsNothing);
    });
  }

  testWidgets('cancelling or failing keeps the device', (tester) async {
    final sessions = _FakeSessions()..endError = apiError(500, 'X');
    await pump(tester, const SessionsScreen(), sessions: sessions);
    await tap(tester, find.text('Sign out').first);
    await tap(tester, find.text('Cancel'));
    expect(find.text('iPhone 14'), findsOneWidget);
    await tap(tester, find.text('Sign out').first);
    await tap(tester, find.text('Yes, sign out'));
    expect(find.text('iPhone 14'), findsOneWidget);
    expect(find.text('backend text'), findsOneWidget);
  });

  testWidgets('a failed load can be tried again', (tester) async {
    final sessions = _FakeSessions()..loadError = apiError(500, 'X');
    await pump(tester, const SessionsScreen(), sessions: sessions);
    expect(find.text('backend text'), findsOneWidget);
    sessions.loadError = null;
    await tap(tester, find.text('Try again'));
    expect(find.text('Pixel 9'), findsOneWidget);
  });

  testWidgets('changes the password from Settings', (tester) async {
    final users = _FakeUsers()
      ..passwordError = apiError(400, 'INVALID_CREDENTIALS');
    await pump(tester, const SettingsScreen(), users: users);
    await tester.ensureVisible(find.text('Change password'));
    await tap(tester, find.text('Change password'));
    expect(find.byType(ChangePasswordScreen), findsOneWidget);

    Future<void> submit(String current, String next, String confirmation) async {
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), current);
      await tester.enterText(fields.at(1), next);
      await tester.enterText(fields.at(2), confirmation);
      await tap(tester, find.text('Save password'));
    }

    await submit('', 'Secret123!', 'Secret123!');
    await submit('Old123!x', 'weak', 'weak');
    await submit('Old123!x', 'Secret123!', 'Secret123?');
    await submit('Secret123!', 'Secret123!', 'Secret123!');
    expect(users.calls, isEmpty);

    await submit('Old123!x', 'Secret123!', 'Secret123!');
    expect(find.text('Your current password is wrong.'), findsOneWidget);
    expect(find.byType(ChangePasswordScreen), findsOneWidget);

    users.passwordError = null;
    await submit('Old123!x', 'Secret123!', 'Secret123!');
    expect(users.calls.last, {
      'current': 'Old123!x',
      'new': 'Secret123!',
      'confirm': 'Secret123!',
    });
    expect(find.byType(ChangePasswordScreen), findsNothing);
    expect(find.text('Password changed'), findsOneWidget);
  });

  testWidgets('Google users are not offered a password change', (tester) async {
    await pump(
      tester,
      const SettingsScreen(),
      prefs: await buildPrefs({'signed_in_with_google': true}),
    );
    expect(find.text('Dark Mode'), findsOneWidget);
    expect(find.text('Change password'), findsNothing);
    expect(find.text('Devices & sessions'), findsOneWidget);
  });

  for (final google in [false, true]) {
    testWidgets('last name is optional only for Google ($google)', (tester) async {
      final users = _FakeUsers();
      await pump(
        tester,
        const ProfileScreen(),
        users: users,
        prefs: await buildPrefs({'signed_in_with_google': google}),
      );
      Future<void> save(String name) async {
        await tester.enterText(find.byType(TextField).first, name);
        await tap(tester, find.text('Save Changes'));
      }

      await save(' ');
      expect(users.calls, isEmpty);
      await save('Ada');
      expect(users.calls, google ? [{'first': 'Ada', 'last': ''}] : isEmpty);
      await save('Ada  Obi');
      expect(users.calls.last, {'first': 'Ada', 'last': 'Obi'});
    });

    testWidgets('changes the email with a code (google: $google)', (tester) async {
      final users = _FakeUsers();
      Object? result;
      await pump(
        tester,
        const ChangeEmailScreen(),
        users: users,
        prefs: await buildPrefs({'signed_in_with_google': google}),
        onResult: (r) => result = r,
      );
      await tester.enterText(find.byType(TextField).first, 'new@example.com');
      if (google) {
        expect(find.byType(TextField), findsOneWidget);
      } else {
        await tap(tester, find.text('Send code'));
        expect(users.calls, isEmpty);
        await tester.enterText(find.byType(TextField).at(1), 'secret123');
      }
      await tap(tester, find.text('Send code'));
      expect(users.calls.single, {
        'email': 'new@example.com',
        'password': google ? null : 'secret123',
      });

      await tester.enterText(find.byType(Pinput), '739204');
      await settle(tester);
      await tap(tester, find.text('Confirm'));
      expect(users.calls.last, {'challenge': 'challenge-1', 'otp': '739204'});
      expect(result, 'new@example.com');
    });
  }
}
