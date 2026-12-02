import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heliumapp/core/helium_exception.dart';
import 'package:heliumapp/core/last_oauth_provider_store.dart';
import 'package:heliumapp/core/oauth_sign_in_service.dart';
import 'package:heliumapp/data/models/auth/api_token_model.dart';
import 'package:heliumapp/data/models/auth/oauth_authorization_model.dart';
import 'package:heliumapp/data/models/auth/token_response_model.dart';
import 'package:heliumapp/data/models/no_content_response_model.dart';
import 'package:heliumapp/presentation/features/auth/bloc/auth_bloc.dart';
import 'package:heliumapp/presentation/features/auth/bloc/auth_event.dart';
import 'package:heliumapp/presentation/features/auth/bloc/auth_state.dart';
import 'package:mocktail/mocktail.dart';

import '../../../mocks/mock_models.dart';
import '../../../mocks/mock_repositories.dart';
import '../../../mocks/mock_services.dart';
import '../../../mocks/register_fallbacks.dart';

void main() {
  late MockAuthRepository mockAuthRepository;
  late MockDioClient mockDioClient;
  late AuthBloc authBloc;

  setUpAll(() {
    registerFallbackValues();
  });

  setUp(() {
    mockAuthRepository = MockAuthRepository();
    mockDioClient = MockDioClient();
    authBloc = AuthBloc(
      authRepository: mockAuthRepository,
      dioClient: mockDioClient,
    );

    final mockLastOAuthPrefs = MockSharedPreferencesAsync();
    when(
      () => mockLastOAuthPrefs.remove(any()),
    ).thenAnswer((_) async {});
    LastOAuthProviderStore.setInstanceForTesting(
      LastOAuthProviderStore.forTesting(prefs: mockLastOAuthPrefs),
    );
  });

  tearDown(() {
    authBloc.close();
    LastOAuthProviderStore.resetForTesting();
  });

  group('AuthBloc', () {
    test('initial state is AuthInitial', () {
      expect(authBloc.state, isA<AuthInitial>());
    });

    group('RegisterEvent', () {
      const email = 'test@example.com';
      const password = 'password123';
      const timezone = 'America/New_York';

      blocTest<AuthBloc, AuthState>(
        'emits [AuthLoading, AuthRegistered] when registration succeeds',
        build: () {
          when(() => mockAuthRepository.register(any())).thenAnswer(
            (_) async => NoContentResponseModel(
              message: 'Success',
              email: 'test@example.com',
            ),
          );
          return authBloc;
        },
        act: (bloc) => bloc.add(
          RegisterEvent(email: email, password: password, timezone: timezone, language: 'en'),
        ),
        expect: () => [isA<AuthLoading>(), isA<AuthRegistered>()],
        verify: (_) {
          verify(() => mockAuthRepository.register(any())).called(1);
        },
      );

      blocTest<AuthBloc, AuthState>(
        'emits [AuthLoading, AuthError] when registration fails with ValidationException',
        build: () {
          when(
            () => mockAuthRepository.register(any()),
          ).thenThrow(ValidationException(message: 'Email already exists'));
          return authBloc;
        },
        act: (bloc) => bloc.add(
          RegisterEvent(email: email, password: password, timezone: timezone, language: 'en'),
        ),
        expect: () => [
          isA<AuthLoading>(),
          isA<AuthError>().having(
            (e) => e.message,
            'message',
            'Email already exists',
          ),
        ],
      );

      blocTest<AuthBloc, AuthState>(
        'emits [AuthLoading, AuthError] when registration fails with unexpected error',
        build: () {
          when(
            () => mockAuthRepository.register(any()),
          ).thenThrow(Exception('Network error'));
          return authBloc;
        },
        act: (bloc) => bloc.add(
          RegisterEvent(email: email, password: password, timezone: timezone, language: 'en'),
        ),
        expect: () => [
          isA<AuthLoading>(),
          isA<AuthError>().having(
            (e) => e.message,
            'message',
            contains('unexpected error'),
          ),
        ],
      );
    });

    group('LoginEvent', () {
      const email = 'test@example.com';
      const password = 'password123';

      blocTest<AuthBloc, AuthState>(
        'emits [AuthLoading, AuthLoggedIn] when login succeeds',
        build: () {
          when(() => mockAuthRepository.login(any())).thenAnswer(
            (_) async => TokenResponseModel(
              access: 'access_token',
              refresh: 'refresh_token',
            ),
          );
          return authBloc;
        },
        act: (bloc) => bloc.add(LoginEvent(email: email, password: password)),
        expect: () => [isA<AuthLoading>(), isA<AuthLoggedIn>()],
        verify: (_) {
          verify(() => mockAuthRepository.login(any())).called(1);
        },
      );

      blocTest<AuthBloc, AuthState>(
        'emits [AuthLoading, AuthError] when login fails with invalid credentials',
        build: () {
          when(
            () => mockAuthRepository.login(any()),
          ).thenThrow(UnauthorizedException(message: 'Invalid credentials'));
          return authBloc;
        },
        act: (bloc) => bloc.add(LoginEvent(email: email, password: password)),
        expect: () => [
          isA<AuthLoading>(),
          isA<AuthError>().having(
            (e) => e.message,
            'message',
            'Invalid credentials',
          ),
        ],
      );

      blocTest<AuthBloc, AuthState>(
        'emits [AuthLoading, AuthError] when login fails with network error',
        build: () {
          when(
            () => mockAuthRepository.login(any()),
          ).thenThrow(NetworkException(message: 'Connection timeout'));
          return authBloc;
        },
        act: (bloc) => bloc.add(LoginEvent(email: email, password: password)),
        expect: () => [
          isA<AuthLoading>(),
          isA<AuthError>().having(
            (e) => e.message,
            'message',
            'Connection timeout',
          ),
        ],
      );
    });

    group('ForcedLogoutEvent', () {
      blocTest<AuthBloc, AuthState>(
        'emits [AuthLoggedOut] when DioClient signals a forced logout',
        build: () => authBloc,
        act: (bloc) {
          final signal = verify(
            () => mockDioClient.addForcedLogoutListener(captureAny()),
          ).captured.single as VoidCallback;
          signal();
        },
        expect: () => [isA<AuthLoggedOut>()],
        verify: (_) {
          verifyNever(() => mockAuthRepository.logout());
        },
      );

      test('close unregisters the forced logout listener', () async {
        // GIVEN
        final signal = verify(
          () => mockDioClient.addForcedLogoutListener(captureAny()),
        ).captured.single as VoidCallback;

        // WHEN
        await authBloc.close();

        // THEN
        verify(() => mockDioClient.removeForcedLogoutListener(signal)).called(1);
      });
    });

    group('LogoutEvent', () {
      blocTest<AuthBloc, AuthState>(
        'emits [AuthLoading, AuthLoggedOut] when logout succeeds',
        build: () {
          when(() => mockAuthRepository.logout()).thenAnswer((_) async {});
          return authBloc;
        },
        act: (bloc) => bloc.add(LogoutEvent()),
        expect: () => [isA<AuthLoading>(), isA<AuthLoggedOut>()],
        verify: (_) {
          verify(() => mockAuthRepository.logout()).called(1);
        },
      );

      blocTest<AuthBloc, AuthState>(
        'emits [AuthLoading, AuthError] when logout fails',
        build: () {
          when(
            () => mockAuthRepository.logout(),
          ).thenThrow(ServerException(message: 'Server error'));
          return authBloc;
        },
        act: (bloc) => bloc.add(LogoutEvent()),
        expect: () => [
          isA<AuthLoading>(),
          isA<AuthError>().having((e) => e.message, 'message', 'Server error'),
        ],
      );
    });

    group('CheckAuthEvent', () {
      blocTest<AuthBloc, AuthState>(
        'emits [AuthAuthenticated] when valid tokens exist and user fetch succeeds',
        build: () {
          when(
            () => mockDioClient.getAccessToken(),
          ).thenAnswer((_) async => 'valid_access_token');
          when(
            () => mockDioClient.getRefreshToken(),
          ).thenAnswer((_) async => 'valid_refresh_token');
          when(
            () => mockDioClient.getSettings(forceRefresh: true),
          ).thenAnswer((_) async => MockModels.createUser().settings);
          return authBloc;
        },
        act: (bloc) => bloc.add(CheckAuthEvent()),
        expect: () => [isA<AuthAuthenticated>()],
      );

      blocTest<AuthBloc, AuthState>(
        'emits [AuthUnauthenticated] when no access token exists',
        build: () {
          when(
            () => mockDioClient.getAccessToken(),
          ).thenAnswer((_) async => null);
          when(
            () => mockDioClient.getRefreshToken(),
          ).thenAnswer((_) async => null);
          return authBloc;
        },
        act: (bloc) => bloc.add(CheckAuthEvent()),
        expect: () => [
          isA<AuthUnauthenticated>(),
        ],
      );

      blocTest<AuthBloc, AuthState>(
        'emits [AuthUnauthenticated] when access token is empty',
        build: () {
          when(
            () => mockDioClient.getAccessToken(),
          ).thenAnswer((_) async => '');
          when(
            () => mockDioClient.getRefreshToken(),
          ).thenAnswer((_) async => '');
          return authBloc;
        },
        act: (bloc) => bloc.add(CheckAuthEvent()),
        expect: () => [isA<AuthUnauthenticated>()],
      );
    });

    group('RefreshTokenEvent', () {
      blocTest<AuthBloc, AuthState>(
        'emits [AuthLoading, AuthTokenRefreshed] when token refresh succeeds',
        build: () {
          when(
            () => mockDioClient.getRefreshToken(),
          ).thenAnswer((_) async => 'valid_refresh_token');
          when(() => mockAuthRepository.refreshToken(any())).thenAnswer(
            (_) async => TokenResponseModel(
              access: 'new_access_token',
              refresh: 'new_refresh_token',
            ),
          );
          return authBloc;
        },
        act: (bloc) => bloc.add(RefreshTokenEvent()),
        expect: () => [isA<AuthLoading>(), isA<AuthTokenRefreshed>()],
      );

      blocTest<AuthBloc, AuthState>(
        'emits [AuthLoading, AuthUnauthenticated] when no refresh token exists',
        build: () {
          when(
            () => mockDioClient.getRefreshToken(),
          ).thenAnswer((_) async => null);
          return authBloc;
        },
        act: (bloc) => bloc.add(RefreshTokenEvent()),
        expect: () => [
          isA<AuthLoading>(),
          isA<AuthUnauthenticated>(),
        ],
      );

      blocTest<AuthBloc, AuthState>(
        'emits [AuthLoading, AuthUnauthenticated] and clears storage when refresh fails with UnauthorizedException',
        build: () {
          when(
            () => mockDioClient.getRefreshToken(),
          ).thenAnswer((_) async => 'expired_refresh_token');
          when(
            () => mockAuthRepository.refreshToken(any()),
          ).thenThrow(UnauthorizedException(message: 'Refresh token expired'));
          when(() => mockDioClient.clearStorage()).thenAnswer((_) async {
            return null;
          });
          return authBloc;
        },
        act: (bloc) => bloc.add(RefreshTokenEvent()),
        expect: () => [
          isA<AuthLoading>(),
          isA<AuthUnauthenticated>(),
        ],
        verify: (_) {
          verify(() => mockDioClient.clearStorage()).called(1);
        },
      );

      blocTest<AuthBloc, AuthState>(
        'keeps the session when refresh fails because the network is down',
        build: () {
          when(
            () => mockDioClient.getRefreshToken(),
          ).thenAnswer((_) async => 'valid_refresh_token');
          when(
            () => mockAuthRepository.refreshToken(any()),
          ).thenThrow(NetworkException(message: 'No connection'));
          return authBloc;
        },
        act: (bloc) => bloc.add(RefreshTokenEvent()),
        expect: () => [isA<AuthLoading>(), isA<AuthError>()],
        verify: (_) {
          verifyNever(() => mockDioClient.clearStorage());
        },
      );

      blocTest<AuthBloc, AuthState>(
        'keeps the session when refresh fails because the server errored',
        build: () {
          when(
            () => mockDioClient.getRefreshToken(),
          ).thenAnswer((_) async => 'valid_refresh_token');
          when(
            () => mockAuthRepository.refreshToken(any()),
          ).thenThrow(ServerException(message: 'Server error'));
          return authBloc;
        },
        act: (bloc) => bloc.add(RefreshTokenEvent()),
        expect: () => [isA<AuthLoading>(), isA<AuthError>()],
        verify: (_) {
          verifyNever(() => mockDioClient.clearStorage());
        },
      );
    });

    group('FetchProfileEvent', () {
      blocTest<AuthBloc, AuthState>(
        'emits [AuthLoading, AuthProfileFetched] when profile fetch succeeds',
        build: () {
          final mockUser = MockModels.createUser(
            id: 1,
            email: 'test@example.com',
          );
          when(
            () => mockAuthRepository.getUser(),
          ).thenAnswer((_) async => mockUser);
          return authBloc;
        },
        act: (bloc) => bloc.add(FetchProfileEvent()),
        expect: () => [
          isA<AuthLoading>(),
          isA<AuthProfileFetched>().having(
            (s) => s.user.email,
            'email',
            'test@example.com',
          ),
        ],
      );

      blocTest<AuthBloc, AuthState>(
        'emits [AuthLoading, AuthError] when profile fetch fails',
        build: () {
          when(
            () => mockAuthRepository.getUser(),
          ).thenThrow(UnauthorizedException(message: 'Session expired'));
          return authBloc;
        },
        act: (bloc) => bloc.add(FetchProfileEvent()),
        expect: () => [
          isA<AuthLoading>(),
          isA<AuthError>().having(
            (e) => e.message,
            'message',
            'Session expired',
          ),
        ],
      );

      blocTest<AuthBloc, AuthState>(
        'emits [AuthProfileFetched] when a background profile fetch succeeds',
        build: () {
          when(
            () => mockAuthRepository.getUser(),
          ).thenAnswer((_) async => MockModels.createUser());
          return authBloc;
        },
        act: (bloc) => bloc.add(FetchProfileEvent(background: true)),
        expect: () => [isA<AuthProfileFetched>()],
      );

      blocTest<AuthBloc, AuthState>(
        'emits [] when a background profile fetch fails',
        build: () {
          when(
            () => mockAuthRepository.getUser(),
          ).thenThrow(NetworkException(message: 'Offline'));
          return authBloc;
        },
        act: (bloc) => bloc.add(FetchProfileEvent(background: true)),
        expect: () => <AuthState>[],
      );
    });

    group('ChangePasswordEvent', () {
      const oldPassword = 'oldpass123';
      const newPassword = 'newpass456';

      blocTest<AuthBloc, AuthState>(
        'emits [AuthLoading, AuthPasswordChanged] when password change succeeds',
        build: () {
          when(
            () => mockAuthRepository.changePassword(any()),
          ).thenAnswer((_) async => MockModels.createUser());
          return authBloc;
        },
        act: (bloc) => bloc.add(
          ChangePasswordEvent(
            oldPassword: oldPassword,
            newPassword: newPassword,
          ),
        ),
        expect: () => [isA<AuthLoading>(), isA<AuthPasswordChanged>()],
      );

      blocTest<AuthBloc, AuthState>(
        'emits [AuthLoading, AuthError] when old password is incorrect',
        build: () {
          when(() => mockAuthRepository.changePassword(any())).thenThrow(
            ValidationException(message: 'Current password is incorrect'),
          );
          return authBloc;
        },
        act: (bloc) => bloc.add(
          ChangePasswordEvent(
            oldPassword: oldPassword,
            newPassword: newPassword,
          ),
        ),
        expect: () => [
          isA<AuthLoading>(),
          isA<AuthError>().having(
            (e) => e.message,
            'message',
            'Current password is incorrect',
          ),
        ],
      );
    });

    group('ForgotPasswordEvent', () {
      const email = 'test@example.com';

      blocTest<AuthBloc, AuthState>(
        'emits [AuthLoading, AuthPasswordReset] when forgot password succeeds',
        build: () {
          when(() => mockAuthRepository.forgotPassword(any())).thenAnswer(
            (_) async => NoContentResponseModel(message: 'Email sent'),
          );
          return authBloc;
        },
        act: (bloc) => bloc.add(ForgotPasswordEvent(email: email)),
        expect: () => [isA<AuthLoading>(), isA<AuthPasswordReset>()],
      );

      blocTest<AuthBloc, AuthState>(
        'emits [AuthLoading, AuthError] when email not found',
        build: () {
          when(
            () => mockAuthRepository.forgotPassword(any()),
          ).thenThrow(NotFoundException(message: 'Email not registered'));
          return authBloc;
        },
        act: (bloc) => bloc.add(ForgotPasswordEvent(email: email)),
        expect: () => [
          isA<AuthLoading>(),
          isA<AuthError>().having(
            (e) => e.message,
            'message',
            'Email not registered',
          ),
        ],
      );
    });

    group('ResetPasswordEvent', () {
      const uid = 'abc123';
      const token = 'valid-token';
      const password = 'newpassword123';

      blocTest<AuthBloc, AuthState>(
        'emits [AuthLoading, AuthLoggedIn] when reset succeeds',
        build: () {
          when(
            () => mockAuthRepository.confirmPasswordReset(any()),
          ).thenAnswer(
            (_) async => TokenResponseModel(
              access: 'reset_access_token',
              refresh: 'reset_refresh_token',
            ),
          );
          return authBloc;
        },
        act: (bloc) => bloc.add(
          ResetPasswordEvent(uid: uid, token: token, password: password),
        ),
        expect: () => [isA<AuthLoading>(), isA<AuthLoggedIn>()],
        verify: (_) {
          verify(
            () => mockAuthRepository.confirmPasswordReset(any()),
          ).called(1);
        },
      );

      blocTest<AuthBloc, AuthState>(
        'emits [AuthLoading, AuthError] when token is invalid',
        build: () {
          when(
            () => mockAuthRepository.confirmPasswordReset(any()),
          ).thenThrow(
            ValidationException(message: 'Invalid or expired token'),
          );
          return authBloc;
        },
        act: (bloc) => bloc.add(
          ResetPasswordEvent(
            uid: uid,
            token: 'expired-token',
            password: password,
          ),
        ),
        expect: () => [
          isA<AuthLoading>(),
          isA<AuthError>().having(
            (e) => e.message,
            'message',
            'Invalid or expired token',
          ),
        ],
      );

      blocTest<AuthBloc, AuthState>(
        'emits [AuthLoading, AuthError] when unexpected error occurs',
        build: () {
          when(
            () => mockAuthRepository.confirmPasswordReset(any()),
          ).thenThrow(Exception('Network error'));
          return authBloc;
        },
        act: (bloc) => bloc.add(
          ResetPasswordEvent(uid: uid, token: token, password: password),
        ),
        expect: () => [
          isA<AuthLoading>(),
          isA<AuthError>().having(
            (e) => e.message,
            'message',
            contains('unexpected error'),
          ),
        ],
      );
    });

    group('DeleteAccountEvent', () {
      const password = 'password123';

      blocTest<AuthBloc, AuthState>(
        'emits [AuthLoading, AuthAccountDeleted] when account deletion succeeds',
        build: () {
          when(() => mockAuthRepository.deleteAccount(any())).thenAnswer(
            (_) async => NoContentResponseModel(message: 'Account deleted'),
          );
          return authBloc;
        },
        act: (bloc) => bloc.add(DeleteAccountEvent(password: password)),
        expect: () => [isA<AuthLoading>(), isA<AuthAccountDeleted>()],
      );

      blocTest<AuthBloc, AuthState>(
        'emits [AuthLoading, AuthError] with code when ValidationException is thrown',
        build: () {
          when(() => mockAuthRepository.deleteAccount(any())).thenThrow(
            ValidationException(message: 'Invalid password', code: '400'),
          );
          return authBloc;
        },
        act: (bloc) => bloc.add(DeleteAccountEvent(password: password)),
        expect: () => [
          isA<AuthLoading>(),
          isA<AuthError>()
              .having((e) => e.message, 'message', 'Invalid password')
              .having((e) => e.code, 'code', '400'),
        ],
      );

      blocTest<AuthBloc, AuthState>(
        'emits [AuthLoading, AuthError] when network error occurs',
        build: () {
          when(
            () => mockAuthRepository.deleteAccount(any()),
          ).thenThrow(NetworkException(message: 'No internet connection'));
          return authBloc;
        },
        act: (bloc) => bloc.add(DeleteAccountEvent(password: password)),
        expect: () => [
          isA<AuthLoading>(),
          isA<AuthError>().having(
            (e) => e.message,
            'message',
            'No internet connection',
          ),
        ],
      );
    });

    group('DeleteExampleScheduleEvent', () {
      const message =
          'The example schedule was cleared, except for anything that changed.';

      setUp(() {
        TestWidgetsFlutterBinding.ensureInitialized();
        when(
          () => mockDioClient.getSettings(forceRefresh: true),
        ).thenAnswer((_) async => null);
      });

      blocTest<AuthBloc, AuthState>(
        'emits [AuthLoading, AuthScheduleDataRefreshed] without a message when everything was cleared',
        build: () {
          when(
            () => mockAuthRepository.deleteExampleSchedule(),
          ).thenAnswer((_) async => null);
          return authBloc;
        },
        act: (bloc) => bloc.add(DeleteExampleScheduleEvent()),
        expect: () => [
          isA<AuthLoading>(),
          isA<AuthScheduleDataRefreshed>().having(
            (state) => state.message,
            'message',
            isNull,
          ),
        ],
      );

      blocTest<AuthBloc, AuthState>(
        'emits [AuthLoading, AuthScheduleDataRefreshed] carrying the message when edited items were kept',
        build: () {
          when(
            () => mockAuthRepository.deleteExampleSchedule(),
          ).thenAnswer((_) async => message);
          return authBloc;
        },
        act: (bloc) => bloc.add(DeleteExampleScheduleEvent()),
        expect: () => [
          isA<AuthLoading>(),
          isA<AuthScheduleDataRefreshed>().having(
            (state) => state.message,
            'message',
            message,
          ),
        ],
      );

      blocTest<AuthBloc, AuthState>(
        'emits [AuthLoading, AuthError] when clearing fails',
        build: () {
          when(
            () => mockAuthRepository.deleteExampleSchedule(),
          ).thenThrow(ServerException(message: 'Server error'));
          return authBloc;
        },
        act: (bloc) => bloc.add(DeleteExampleScheduleEvent()),
        expect: () => [isA<AuthLoading>(), isA<AuthError>()],
      );
    });

    group('EnablePrivateFeedsEvent', () {
      blocTest<AuthBloc, AuthState>(
        'emits [AuthLoading, AuthProfileFetched] when enabling private feeds succeeds',
        build: () {
          when(
            () => mockAuthRepository.enablePrivateFeeds(),
          ).thenAnswer((_) async => MockModels.createPrivateFeed());
          when(
            () => mockAuthRepository.getUser(),
          ).thenAnswer((_) async => MockModels.createUser());
          return authBloc;
        },
        act: (bloc) => bloc.add(EnablePrivateFeedsEvent()),
        expect: () => [isA<AuthLoading>(), isA<AuthProfileFetched>()],
      );
    });

    group('DisablePrivateFeedsEvent', () {
      blocTest<AuthBloc, AuthState>(
        'emits [AuthLoading, AuthProfileFetched] when disabling private feeds succeeds',
        build: () {
          when(
            () => mockAuthRepository.disablePrivateFeeds(),
          ).thenAnswer((_) async {});
          when(
            () => mockAuthRepository.getUser(),
          ).thenAnswer((_) async => MockModels.createUser());
          return authBloc;
        },
        act: (bloc) => bloc.add(DisablePrivateFeedsEvent()),
        expect: () => [isA<AuthLoading>(), isA<AuthProfileFetched>()],
      );
    });

    group('CreateApiTokenEvent', () {
      blocTest<AuthBloc, AuthState>(
        'emits [AuthLoading, AuthApiTokenCreated] with the token and refreshed user',
        build: () {
          when(() => mockAuthRepository.createApiToken()).thenAnswer(
            (_) async => ApiTokenModel(
              token: 'plaintext-token',
              createdAt: DateTime.utc(2026, 11, 1),
            ),
          );
          when(
            () => mockAuthRepository.getUser(),
          ).thenAnswer((_) async => MockModels.createUser());
          return authBloc;
        },
        act: (bloc) => bloc.add(CreateApiTokenEvent()),
        expect: () => [
          isA<AuthLoading>(),
          isA<AuthApiTokenCreated>().having(
            (state) => state.apiToken.token,
            'token',
            'plaintext-token',
          ),
        ],
      );

      blocTest<AuthBloc, AuthState>(
        'emits [AuthLoading, AuthError] when creating the token fails',
        build: () {
          when(
            () => mockAuthRepository.createApiToken(),
          ).thenThrow(ServerException(message: 'Server error'));
          return authBloc;
        },
        act: (bloc) => bloc.add(CreateApiTokenEvent()),
        expect: () => [isA<AuthLoading>(), isA<AuthError>()],
      );
    });

    group('RevokeApiTokenEvent', () {
      blocTest<AuthBloc, AuthState>(
        'emits [AuthLoading, AuthApiTokenRevoked] when revoking succeeds',
        build: () {
          when(
            () => mockAuthRepository.revokeApiToken(),
          ).thenAnswer((_) async {});
          when(
            () => mockAuthRepository.getUser(),
          ).thenAnswer((_) async => MockModels.createUser());
          return authBloc;
        },
        act: (bloc) => bloc.add(RevokeApiTokenEvent()),
        expect: () => [isA<AuthLoading>(), isA<AuthApiTokenRevoked>()],
      );
    });

    group('Apple sign-in', () {
      late MockOAuthSignInService mockOAuthSignInService;

      setUp(() {
        mockOAuthSignInService = MockOAuthSignInService();
        when(
          () => mockOAuthSignInService.takeLinkedProvider(),
        ).thenReturn(null);
      });

      blocTest<AuthBloc, AuthState>(
        'sends the Apple authorization code with an Apple sign-in',
        build: () {
          when(
            () => mockOAuthSignInService.signInWithApple(),
          ).thenAnswer((_) async => 'apple-firebase-token');
          when(
            () => mockOAuthSignInService.takeAppleAuthorizationCode(),
          ).thenReturn('apple-code');
          when(
            () => mockAuthRepository.loginWithApple(
              any(),
              authorizationCode: any(named: 'authorizationCode'),
            ),
          ).thenAnswer(
            (_) async => TokenResponseModel(access: 'access', refresh: 'refresh'),
          );
          return AuthBloc(
            authRepository: mockAuthRepository,
            dioClient: mockDioClient,
            oauthSignInService: mockOAuthSignInService,
          );
        },
        act: (bloc) => bloc.add(
          AppleLoginEvent(onRelinkProvider: (provider, {required removed}) async => false),
        ),
        expect: () => [isA<AuthLoading>(), isA<AuthLoggedIn>()],
        verify: (_) {
          verify(
            () => mockAuthRepository.loginWithApple(
              'apple-firebase-token',
              authorizationCode: 'apple-code',
            ),
          ).called(1);
        },
      );
    });

    group('OAuth sign-in that unlinked a provider', () {
      late MockOAuthSignInService mockOAuthSignInService;

      setUp(() {
        mockOAuthSignInService = MockOAuthSignInService();
        when(
          () => mockOAuthSignInService.signInWithGoogle(
            onChooseAccount: any(named: 'onChooseAccount'),
          ),
        ).thenAnswer((_) async => 'google-firebase-token');
        when(
          () => mockOAuthSignInService.takeLinkedProvider(),
        ).thenReturn(null);
      });

      AuthBloc givenGoogleSignInUnlinks(List<String> unlinkedProviders) {
        when(() => mockAuthRepository.loginWithGoogle(any())).thenAnswer(
          (_) async => TokenResponseModel(
            access: 'access',
            refresh: 'refresh',
            unlinkedProviders: unlinkedProviders,
          ),
        );
        return AuthBloc(
          authRepository: mockAuthRepository,
          dioClient: mockDioClient,
          oauthSignInService: mockOAuthSignInService,
        );
      }

      blocTest<AuthBloc, AuthState>(
        'links the provider and syncs it when the user chooses to link it',
        build: () {
          when(
            () => mockOAuthSignInService.linkProvider(OAuthProvider.microsoft),
          ).thenAnswer((_) async => 'linked-firebase-token');
          when(
            () => mockAuthRepository.syncOAuthProviders(any()),
          ).thenAnswer((_) async {});
          return givenGoogleSignInUnlinks(['microsoft']);
        },
        act: (bloc) => bloc.add(
          GoogleLoginEvent(onRelinkProvider: (provider, {required removed}) async => true),
        ),
        expect: () => [
          isA<AuthLoading>(),
          isA<AuthLoggedIn>()
              .having((s) => s.linkedProviders, 'linkedProviders', [
                'Microsoft',
              ])
              .having((s) => s.notLinkedProviders, 'notLinkedProviders', []),
        ],
        verify: (_) {
          verify(
            () => mockAuthRepository.syncOAuthProviders(
              'linked-firebase-token',
            ),
          ).called(1);
        },
      );

      blocTest<AuthBloc, AuthState>(
        'stays signed in without linking when the user declines',
        build: () => givenGoogleSignInUnlinks(['microsoft']),
        act: (bloc) => bloc.add(
          GoogleLoginEvent(onRelinkProvider: (provider, {required removed}) async => false),
        ),
        expect: () => [
          isA<AuthLoading>(),
          isA<AuthLoggedIn>().having(
            (s) => s.notLinkedProviders,
            'notLinkedProviders',
            ['Microsoft'],
          ),
        ],
        verify: (_) {
          verifyNever(() => mockOAuthSignInService.linkProvider(any()));
        },
      );

      blocTest<AuthBloc, AuthState>(
        'stays signed in when the link is cancelled or fails',
        build: () {
          when(
            () => mockOAuthSignInService.linkProvider(OAuthProvider.microsoft),
          ).thenAnswer((_) async => null);
          return givenGoogleSignInUnlinks(['microsoft']);
        },
        act: (bloc) => bloc.add(
          GoogleLoginEvent(onRelinkProvider: (provider, {required removed}) async => true),
        ),
        expect: () => [
          isA<AuthLoading>(),
          isA<AuthLoggedIn>().having(
            (s) => s.notLinkedProviders,
            'notLinkedProviders',
            ['Microsoft'],
          ),
        ],
        verify: (_) {
          verifyNever(() => mockAuthRepository.syncOAuthProviders(any()));
        },
      );

      blocTest<AuthBloc, AuthState>(
        'reports the provider linked when only the sync fails',
        build: () {
          when(
            () => mockOAuthSignInService.linkProvider(OAuthProvider.microsoft),
          ).thenAnswer((_) async => 'linked-firebase-token');
          when(
            () => mockAuthRepository.syncOAuthProviders(any()),
          ).thenThrow(HeliumException(message: 'Server error'));
          return givenGoogleSignInUnlinks(['microsoft']);
        },
        act: (bloc) => bloc.add(
          GoogleLoginEvent(onRelinkProvider: (provider, {required removed}) async => true),
        ),
        expect: () => [
          isA<AuthLoading>(),
          isA<AuthLoggedIn>().having(
            (s) => s.linkedProviders,
            'linkedProviders',
            ['Microsoft'],
          ),
        ],
      );

      blocTest<AuthBloc, AuthState>(
        'asks nothing when the sign-in unlinked no provider',
        build: () => givenGoogleSignInUnlinks([]),
        act: (bloc) => bloc.add(
          GoogleLoginEvent(
            onRelinkProvider: (provider, {required removed}) async =>
                fail('should not ask to link $provider'),
          ),
        ),
        expect: () => [
          isA<AuthLoading>(),
          isA<AuthLoggedIn>()
              .having((s) => s.linkedProviders, 'linkedProviders', [])
              .having((s) => s.notLinkedProviders, 'notLinkedProviders', []),
        ],
      );

      blocTest<AuthBloc, AuthState>(
        'asks about each provider the sign-in unlinked, in turn',
        build: () {
          when(
            () => mockOAuthSignInService.linkProvider(OAuthProvider.apple),
          ).thenAnswer((_) async => 'linked-firebase-token');
          when(
            () => mockAuthRepository.syncOAuthProviders(any()),
          ).thenAnswer((_) async {});
          return givenGoogleSignInUnlinks(['apple', 'microsoft']);
        },
        act: (bloc) => bloc.add(
          GoogleLoginEvent(
            onRelinkProvider: (provider, {required removed}) async => provider == 'Apple',
          ),
        ),
        expect: () => [
          isA<AuthLoading>(),
          isA<AuthLoggedIn>()
              .having((s) => s.linkedProviders, 'linkedProviders', ['Apple'])
              .having((s) => s.notLinkedProviders, 'notLinkedProviders', [
                'Microsoft',
              ]),
        ],
      );

      blocTest<AuthBloc, AuthState>(
        'syncs a re-linked Apple sign-in with its authorization code',
        build: () {
          when(
            () => mockOAuthSignInService.linkProvider(OAuthProvider.apple),
          ).thenAnswer((_) async => 'linked-firebase-token');
          when(
            () => mockOAuthSignInService.takeAppleAuthorizationCode(),
          ).thenReturn('apple-code');
          when(
            () => mockAuthRepository.syncOAuthProviders(
              any(),
              authorizationCode: any(named: 'authorizationCode'),
            ),
          ).thenAnswer((_) async {});
          return givenGoogleSignInUnlinks(['apple']);
        },
        act: (bloc) => bloc.add(
          GoogleLoginEvent(onRelinkProvider: (provider, {required removed}) async => true),
        ),
        verify: (_) {
          verify(
            () => mockAuthRepository.syncOAuthProviders(
              'linked-firebase-token',
              authorizationCode: 'apple-code',
            ),
          ).called(1);
        },
      );

      blocTest<AuthBloc, AuthState>(
        'keeps a pending link the same sign-in completed',
        build: () {
          when(
            () => mockOAuthSignInService.takeLinkedProvider(),
          ).thenReturn('Apple');
          return givenGoogleSignInUnlinks(['microsoft']);
        },
        act: (bloc) => bloc.add(
          GoogleLoginEvent(onRelinkProvider: (provider, {required removed}) async => false),
        ),
        expect: () => [
          isA<AuthLoading>(),
          isA<AuthLoggedIn>()
              .having((s) => s.linkedProviders, 'linkedProviders', ['Apple'])
              .having((s) => s.notLinkedProviders, 'notLinkedProviders', [
                'Microsoft',
              ]),
        ],
      );

      blocTest<AuthBloc, AuthState>(
        'asks nothing about a provider this app does not know',
        build: () => givenGoogleSignInUnlinks(['github']),
        act: (bloc) => bloc.add(
          GoogleLoginEvent(
            onRelinkProvider: (provider, {required removed}) async =>
                fail('should not ask to link $provider'),
          ),
        ),
        expect: () => [isA<AuthLoading>(), isA<AuthLoggedIn>()],
      );
    });

    group('RemoveOAuthProviderEvent', () {
      late MockSharedPreferencesAsync mockLastOAuthPrefs;

      setUp(() {
        mockLastOAuthPrefs = MockSharedPreferencesAsync();
        when(() => mockLastOAuthPrefs.remove(any())).thenAnswer((_) async {});
        LastOAuthProviderStore.setInstanceForTesting(
          LastOAuthProviderStore.forTesting(prefs: mockLastOAuthPrefs),
        );
      });

      blocTest<AuthBloc, AuthState>(
        'forgets the removed provider as the last one used to sign in',
        build: () {
          when(
            () => mockLastOAuthPrefs.getString(any()),
          ).thenAnswer((_) async => 'microsoft');
          when(
            () => mockAuthRepository.removeOAuthProvider('microsoft'),
          ).thenAnswer((_) async {});
          when(
            () => mockAuthRepository.getUser(),
          ).thenAnswer((_) async => MockModels.createUser());
          return authBloc;
        },
        act: (bloc) => bloc.add(
          RemoveOAuthProviderEvent(provider: OAuthProvider.microsoft),
        ),
        verify: (_) {
          verify(() => mockLastOAuthPrefs.remove(any())).called(1);
        },
      );

      blocTest<AuthBloc, AuthState>(
        'keeps a different provider as the last one used to sign in',
        build: () {
          when(
            () => mockLastOAuthPrefs.getString(any()),
          ).thenAnswer((_) async => 'google');
          when(
            () => mockAuthRepository.removeOAuthProvider('microsoft'),
          ).thenAnswer((_) async {});
          when(
            () => mockAuthRepository.getUser(),
          ).thenAnswer((_) async => MockModels.createUser());
          return authBloc;
        },
        act: (bloc) => bloc.add(
          RemoveOAuthProviderEvent(provider: OAuthProvider.microsoft),
        ),
        verify: (_) {
          verifyNever(() => mockLastOAuthPrefs.remove(any()));
        },
      );

      blocTest<AuthBloc, AuthState>(
        'emits [AuthLoading, AuthOAuthProviderRemoved] when removing succeeds',
        build: () {
          when(
            () => mockLastOAuthPrefs.getString(any()),
          ).thenAnswer((_) async => null);
          when(
            () => mockAuthRepository.removeOAuthProvider('microsoft'),
          ).thenAnswer((_) async {});
          when(
            () => mockAuthRepository.getUser(),
          ).thenAnswer((_) async => MockModels.createUser());
          return authBloc;
        },
        act: (bloc) => bloc.add(
          RemoveOAuthProviderEvent(provider: OAuthProvider.microsoft),
        ),
        expect: () => [
          isA<AuthLoading>(),
          isA<AuthOAuthProviderRemoved>().having(
            (s) => s.provider,
            'provider',
            OAuthProvider.microsoft,
          ),
        ],
      );

      blocTest<AuthBloc, AuthState>(
        'emits [AuthLoading, AuthError] when removing fails',
        build: () {
          when(
            () => mockAuthRepository.removeOAuthProvider('microsoft'),
          ).thenThrow(
            HeliumException(
              message: "That sign-in method couldn't be removed right now.",
            ),
          );
          return authBloc;
        },
        act: (bloc) => bloc.add(
          RemoveOAuthProviderEvent(provider: OAuthProvider.microsoft),
        ),
        expect: () => [isA<AuthLoading>(), isA<AuthError>()],
      );
    });

    group('DescribeAuthorizationEvent', () {
      const query = 'client_id=abc&state=xyz';
      const errorRedirect = 'https://claude.ai/api/mcp/auth_callback?error=invalid_scope&state=xyz';

      blocTest<AuthBloc, AuthState>(
        'emits [AuthLoading, AuthAuthorizationDescribed] when the request is valid',
        build: () {
          when(() => mockAuthRepository.describeAuthorization(query)).thenAnswer(
            (_) async => OAuthAuthorizationModel(
              clientName: 'Claude',
              redirectUri: 'https://claude.ai/api/mcp/auth_callback',
              scopes: [],
            ),
          );
          return authBloc;
        },
        act: (bloc) => bloc.add(DescribeAuthorizationEvent(query: query)),
        expect: () => [
          isA<AuthLoading>(),
          isA<AuthAuthorizationDescribed>().having(
            (s) => s.authorization.clientName,
            'clientName',
            'Claude',
          ),
        ],
      );

      blocTest<AuthBloc, AuthState>(
        'emits AuthAuthorizationRejected with the redirect when the client may be told',
        build: () {
          when(() => mockAuthRepository.describeAuthorization(query)).thenThrow(
            ValidationException(
              message: 'Invalid scope.',
              httpStatusCode: 400,
              details: {'error': 'invalid_scope', 'redirect_uri': errorRedirect},
            ),
          );
          return authBloc;
        },
        act: (bloc) => bloc.add(DescribeAuthorizationEvent(query: query)),
        expect: () => [
          isA<AuthLoading>(),
          isA<AuthAuthorizationRejected>().having(
            (s) => s.redirectUri,
            'redirectUri',
            errorRedirect,
          ),
        ],
      );

      blocTest<AuthBloc, AuthState>(
        'emits AuthAuthorizationRejected without a redirect when the client is unknown',
        build: () {
          when(() => mockAuthRepository.describeAuthorization(query)).thenThrow(
            ValidationException(
              message: 'Invalid client_id parameter value.',
              httpStatusCode: 400,
              details: {'error': 'invalid_request'},
            ),
          );
          return authBloc;
        },
        act: (bloc) => bloc.add(DescribeAuthorizationEvent(query: query)),
        expect: () => [
          isA<AuthLoading>(),
          isA<AuthAuthorizationRejected>()
              .having((s) => s.redirectUri, 'redirectUri', isNull)
              .having((s) => s.message, 'message', AuthBloc.invalidAuthorizationMessage),
        ],
      );

      blocTest<AuthBloc, AuthState>(
        'emits AuthError when the request fails otherwise',
        build: () {
          when(() => mockAuthRepository.describeAuthorization(query)).thenThrow(
            NetworkException(message: 'Network error'),
          );
          return authBloc;
        },
        act: (bloc) => bloc.add(DescribeAuthorizationEvent(query: query)),
        expect: () => [isA<AuthLoading>(), isA<AuthError>()],
      );
    });

    group('DecideAuthorizationEvent', () {
      const query = 'client_id=abc&state=xyz';
      const redirect = 'https://claude.ai/api/mcp/auth_callback?code=c&state=xyz';

      blocTest<AuthBloc, AuthState>(
        'emits [AuthLoading, AuthAuthorizationDecided] with the redirect',
        build: () {
          when(
            () => mockAuthRepository.decideAuthorization(query, allow: false),
          ).thenAnswer((_) async => redirect);
          return authBloc;
        },
        act: (bloc) => bloc.add(DecideAuthorizationEvent(query: query, allow: false)),
        expect: () => [
          isA<AuthLoading>(),
          isA<AuthAuthorizationDecided>().having((s) => s.redirectUri, 'redirectUri', redirect),
        ],
      );

      blocTest<AuthBloc, AuthState>(
        'passes the approved scopes to the repository',
        build: () {
          when(
            () => mockAuthRepository.decideAuthorization(query, allow: true, scopes: ['planner:read']),
          ).thenAnswer((_) async => redirect);
          return authBloc;
        },
        act: (bloc) => bloc.add(DecideAuthorizationEvent(query: query, allow: true, scopes: ['planner:read'])),
        expect: () => [isA<AuthLoading>(), isA<AuthAuthorizationDecided>()],
        verify: (_) {
          verify(
            () => mockAuthRepository.decideAuthorization(query, allow: true, scopes: ['planner:read']),
          ).called(1);
        },
      );

      blocTest<AuthBloc, AuthState>(
        'shows the server text when the request is valid but the choice is not',
        build: () {
          when(
            () => mockAuthRepository.decideAuthorization(query, allow: true, scopes: []),
          ).thenThrow(
            ValidationException(
              message: 'Check at least one item to allow, or choose Deny.',
              httpStatusCode: 400,
              details: {
                'scopes': [
                  {'message': 'Check at least one item to allow, or choose Deny.', 'code': 'scopes_none_approved'},
                ],
              },
            ),
          );
          return authBloc;
        },
        act: (bloc) => bloc.add(DecideAuthorizationEvent(query: query, allow: true, scopes: [])),
        expect: () => [
          isA<AuthLoading>(),
          isA<AuthError>().having(
            (s) => s.message,
            'message',
            'Check at least one item to allow, or choose Deny.',
          ),
        ],
      );
    });
  });
}
