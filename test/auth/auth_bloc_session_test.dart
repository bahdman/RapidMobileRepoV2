import 'package:flutter_test/flutter_test.dart';
import 'package:rapid_app/core/utils/shared_prefs_helper.dart';
import 'package:rapid_app/features/auth/data/models/auth_models.dart';
import 'package:rapid_app/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:rapid_app/features/auth/presentation/bloc/auth_event.dart';
import 'package:rapid_app/features/auth/presentation/bloc/auth_state.dart';

import 'auth_test_helpers.dart';

void main() {
  CompleteOnboardingRequest request() =>
      CompleteOnboardingRequest(
        onboardingToken: 't',
        firstName: 'Ada',
        lastName: 'Obi',
        dob: '1990-01-01',
        acceptTerms: true,
      );

  test('onboarding request never contains a password', () {
    final json = request().toJson();
    expect(json.containsKey('password'), isFalse);
    expect(json.containsKey('confirmPassword'), isFalse);
  });

  AuthBloc buildBloc(
    FakeAuthRepository repository,
    SharedPrefsHelper prefs, [
    FakeUserService? users,
  ]) {
    final bloc = AuthBloc(
      repository,
      prefs,
      users ?? FakeUserService(),
      FakePushService(),
    );
    addTearDown(bloc.close);
    return bloc;
  }

  test('an unfinished sign-up at login gives the next step', () async {
    final prefs = await buildPrefs();
    final bloc = buildBloc(
      FakeAuthRepository()
        ..loginError = apiError(403, 'ONBOARDING_INCOMPLETE', {
          'nextStep': 'COMPLETE_PROFILE',
          'onboardingToken': 'token-1',
          'firstName': 'Ada',
        }),
      prefs,
    );
    bloc.add(
      AppAuthLoginRequested(AppAuthLoginRequest(email: 'a@b.co', password: 'x')),
    );
    final state =
        await bloc.stream.firstWhere((s) => s is AuthOnboardingRequired)
            as AuthOnboardingRequired;
    expect(state.progress.nextStep, OnboardingStep.completeProfile);
    expect(state.progress.firstName, 'Ada');
    expect(state.progress.email, 'a@b.co');
    expect(prefs.getOnboardingToken(), 'token-1');
    expect(prefs.getToken(), isNull);
  });

  test('a network failure while resuming keeps the token, silently', () async {
    final prefs = await buildPrefs({'onboarding_token': 'token-1'});
    final bloc = buildBloc(
      FakeAuthRepository()..statusError = Exception('offline'),
      prefs,
    );
    bloc.add(OnboardingResumeRequested());
    await bloc.stream.firstWhere((s) => s is AuthInitial);
    expect(prefs.getOnboardingToken(), 'token-1');
  });

  for (final (error, signedOut) in [
    (null, true),
    (apiError(401, 'SESSION_ENDED'), true),
    (apiError(500, 'X'), false),
  ]) {
    test('logout with ${error?.response?.statusCode} signs out: $signedOut', () async {
      final prefs = await buildPrefs({
        'access_token': 'a',
        'refresh_token': 'r',
      });
      final bloc = buildBloc(FakeAuthRepository()..logoutError = error, prefs);
      bloc.add(const LogoutRequested(userId: 'user-1'));
      final state = await bloc.stream.firstWhere((s) => s is! AuthLoading);
      expect(state, signedOut ? isA<AuthLoggedOut>() : isA<AuthError>());
      expect(prefs.getToken(), signedOut ? isNull : 'a');
    });
  }

  test('an expired onboarding token is dropped', () async {
    final prefs = await buildPrefs({'onboarding_token': 'token-1'});
    final bloc = buildBloc(
      FakeAuthRepository()
        ..statusError = apiError(401, 'ONBOARDING_TOKEN_INVALID'),
      prefs,
    );
    bloc.add(OnboardingResumeRequested());
    await bloc.stream.firstWhere((s) => s is AuthError);
    expect(prefs.getOnboardingToken(), isNull);
  });

  for (final savedName in ['', 'Ada']) {
    test('accepting terms with saved name "$savedName" keeps the phone', () async {
      final prefs = await buildPrefs({'onboarding_token': 'token-1'});
      final repository = FakeAuthRepository();
      final users = FakeUserService()..profileFirstName = savedName;
      final bloc = buildBloc(repository, prefs, users);
      bloc.add(
        const TermsAccepted(
          onboardingToken: 'token-1',
          dob: '1995-04-12',
          acceptTerms: true,
        ),
      );
      await bloc.stream.firstWhere((s) => s is AuthAuthenticated);
      expect(repository.acceptedToken, 'token-1');
      expect(users.updatedPhones, savedName.isEmpty ? ['0803'] : isEmpty);
      expect(prefs.isSignedInWithGoogle(), isTrue);
      expect(prefs.getOnboardingToken(), isNull);
    });
  }

  test('completing onboarding saves the user ID', () async {
    final prefs = await buildPrefs();
    final bloc = AuthBloc(
      FakeAuthRepository(),
      prefs,
      FakeUserService(),
      FakePushService(),
    );
    addTearDown(bloc.close);
    bloc.add(CompleteOnboardingRequested(request()));
    await bloc.stream.firstWhere((s) => s is AuthAuthenticated);
    expect(prefs.getUser(), 'user-1');
    expect(prefs.getRefreshToken(), 'refresh');
  });

  for (final profileId in ['user-from-profile', null]) {
    test('code sign-in with profile ID $profileId still signs in', () async {
      final prefs = await buildPrefs();
      final repository = FakeAuthRepository()
        ..verifyResponse = VerifyOtpResponse(
          progress: const OnboardingProgress(nextStep: OnboardingStep.done),
          authCredentials: credentials,
        );
      final bloc = AuthBloc(
        repository,
        prefs,
        FakeUserService()..profileUserId = profileId,
        FakePushService(),
      );
      addTearDown(bloc.close);
      bloc.add(
        VerifyOtpRequested(VerifyOtpRequest(challengeId: 'c', otp: '123456')),
      );
      await bloc.stream.firstWhere((s) => s is AuthAuthenticated);
      expect(prefs.getUser(), profileId);
      expect(prefs.getToken(), 'access');
    });
  }
}
