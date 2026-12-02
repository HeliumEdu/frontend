import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heliumapp/core/cache_service.dart';
import 'package:heliumapp/core/dio_client.dart';
import 'package:heliumapp/core/helium_exception.dart';
import 'package:heliumapp/data/models/auth/request/change_password_request_model.dart';
import 'package:heliumapp/data/models/auth/request/delete_account_request_model.dart';
import 'package:heliumapp/data/models/auth/request/forgot_password_request_model.dart';
import 'package:heliumapp/data/models/auth/request/reset_password_request_model.dart';
import 'package:heliumapp/data/models/auth/request/refresh_token_request_model.dart';
import 'package:heliumapp/data/models/auth/register_request_model.dart';
import 'package:heliumapp/data/models/auth/user_settings_model.dart';
import 'package:heliumapp/data/sources/auth_remote_data_source.dart';
import 'package:mocktail/mocktail.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;

import '../../helpers/auth_helper.dart';
import '../../mocks/mock_dio.dart';

class MockDioClient extends Mock implements DioClient {}

class MockCacheService extends Mock implements CacheService {}

class _FakeUserSettingsModel extends Fake implements UserSettingsModel {}

void main() {
  late AuthRemoteDataSourceImpl dataSource;
  late MockDioClient mockDioClient;
  late MockDio mockDio;
  late MockCacheService mockCacheService;

  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    tz_data.initializeTimeZones();
    registerFallbackValue(Uri());
    registerFallbackValue(_FakeUserSettingsModel());
  });

  setUp(() {
    mockDioClient = MockDioClient();
    mockDio = MockDio();
    mockCacheService = MockCacheService();
    when(() => mockDioClient.dio).thenReturn(mockDio);
    when(() => mockDioClient.cacheService).thenReturn(mockCacheService);
    when(() => mockCacheService.clearAll()).thenAnswer((_) async {});
    when(() => mockDioClient.saveTokens(any(), any())).thenAnswer((_) async {});
    when(
      () => mockDioClient.saveSettings(any()),
    ).thenAnswer((_) async => <void>[]);
    when(() => mockDioClient.clearStorage()).thenAnswer((_) async => <void>[]);
    when(() => mockDioClient.getRefreshToken()).thenAnswer((_) async => null);
    when(
      () => mockDioClient.getSettings(forceRefresh: true),
    ).thenAnswer((_) async => null);
    dataSource = AuthRemoteDataSourceImpl(dioClient: mockDioClient);
  });

  group('AuthRemoteDataSource', () {
    group('register', () {
      test('returns NoContentResponseModel on 201 response', () async {
        // GIVEN
        when(
          () => mockDio.post(any(), data: any(named: 'data')),
        ).thenAnswer((_) async => givenSuccessResponse({}, statusCode: 201));

        final request = RegisterRequestModel(
          email: 'newuser@test.com',
          password: 'password123',
          timezone: 'America/New_York',
          language: 'en',
        );

        // WHEN
        final result = await dataSource.register(request);

        // THEN
        expect(result.message, contains('account registered'));
      });

      test('throws ValidationException on 400 response', () async {
        // GIVEN
        when(() => mockDio.post(any(), data: any(named: 'data'))).thenThrow(
          givenValidationException({
            'email': ['This email is already taken'],
          }),
        );

        final request = RegisterRequestModel(
          email: 'existing@test.com',
          password: 'password123',
          timezone: 'America/New_York',
          language: 'en',
        );

        // WHEN/THEN
        expect(
          () => dataSource.register(request),
          throwsA(isA<ValidationException>()),
        );
      });
    });

    group('refreshToken', () {
      test('returns TokenResponseModel on 200 response', () async {
        // GIVEN
        final json = givenTokenResponseJson(
          access: 'new_access_token',
          refresh: 'new_refresh_token',
        );
        when(
          () => mockDio.post(any(), data: any(named: 'data')),
        ).thenAnswer((_) async => givenSuccessResponse(json));

        final request = RefreshTokenRequestModel(refresh: 'old_refresh_token');

        // WHEN
        final result = await dataSource.refreshToken(request);

        // THEN
        verifyTokenResponseMatchesJson(result, json);
        verify(
          () =>
              mockDioClient.saveTokens('new_access_token', 'new_refresh_token'),
        ).called(1);
      });

      test('throws UnauthorizedException on 401 response', () async {
        // GIVEN
        when(() => mockDio.post(any(), data: any(named: 'data'))).thenThrow(
          givenUnauthorizedException(message: 'Token is blacklisted'),
        );

        final request = RefreshTokenRequestModel(refresh: 'invalid_token');

        // WHEN/THEN
        expect(
          () => dataSource.refreshToken(request),
          throwsA(isA<UnauthorizedException>()),
        );
      });
    });

    group('getUser', () {
      test('returns UserModel on 200 response', () async {
        // GIVEN
        final json = givenUserJson(id: 1, email: 'test@heliumedu.com');
        when(
          () => mockDio.get(any()),
        ).thenAnswer((_) async => givenSuccessResponse(json));

        // WHEN
        final result = await dataSource.getUser();

        // THEN
        verifyUserMatchesJson(result, json);
      });

      test('parses nested settings correctly', () async {
        // GIVEN
        final settingsJson = givenUserSettingsJson(
          timeZone: 'Europe/London',
          colorByCategory: true,
        );
        final json = givenUserJson(settings: settingsJson);
        when(
          () => mockDio.get(any()),
        ).thenAnswer((_) async => givenSuccessResponse(json));

        // WHEN
        final result = await dataSource.getUser();

        // THEN
        expect(result.settings, isNotNull);
        expect(result.settings.timeZone.name, equals('Europe/London'));
        expect(result.settings.colorByCategory, isTrue);
      });

      test('throws UnauthorizedException on 401 response', () async {
        // GIVEN
        when(() => mockDio.get(any())).thenThrow(givenUnauthorizedException());

        // WHEN/THEN
        expect(
          () => dataSource.getUser(),
          throwsA(isA<UnauthorizedException>()),
        );
      });
    });

    group('logout', () {
      test('clears storage on logout', () async {
        // GIVEN
        when(
          () => mockDioClient.getRefreshToken(),
        ).thenAnswer((_) async => null);

        // WHEN
        await dataSource.logout();

        // THEN
        verify(() => mockDioClient.clearStorage()).called(1);
      });

      test('blacklists refresh token if available', () async {
        // GIVEN
        when(
          () => mockDioClient.getRefreshToken(),
        ).thenAnswer((_) async => 'valid_token');
        when(
          () => mockDio.post(any(), data: any(named: 'data')),
        ).thenAnswer((_) async => givenSuccessResponse({}));

        // WHEN
        await dataSource.logout();

        // THEN
        verify(() => mockDioClient.clearStorage()).called(1);
        verify(
          () => mockDio.post(any(), data: {'refresh': 'valid_token'}),
        ).called(1);
      });
    });

    group('enablePrivateFeeds', () {
      test('returns PrivateFeedModel on 200 response', () async {
        // GIVEN
        final json = givenPrivateFeedJson();
        when(
          () => mockDio.put(any()),
        ).thenAnswer((_) async => givenSuccessResponse(json));

        // WHEN
        final result = await dataSource.enablePrivateFeeds();

        // THEN
        verifyPrivateFeedMatchesJson(result, json);
      });
    });

    group('disablePrivateFeeds', () {
      test('completes successfully on 204 response', () async {
        // GIVEN
        when(
          () => mockDio.put(any()),
        ).thenAnswer((_) async => givenSuccessResponse(null, statusCode: 204));

        // WHEN/THEN
        expect(dataSource.disablePrivateFeeds(), completes);
      });
    });

    group('createApiToken', () {
      test('returns the plaintext token on 201 response', () async {
        // GIVEN
        when(() => mockDio.post(any())).thenAnswer(
          (_) async => givenSuccessResponse({
            'token': 'plaintext-token',
            'created_at': '2026-11-01T15:30:00Z',
          }, statusCode: 201),
        );

        // WHEN
        final result = await dataSource.createApiToken();

        // THEN
        expect(result.token, 'plaintext-token');
        expect(result.createdAt, DateTime.utc(2026, 11, 1, 15, 30));
      });

      test('throws HeliumException on an unexpected status', () async {
        // GIVEN
        when(
          () => mockDio.post(any()),
        ).thenAnswer((_) async => givenSuccessResponse(null, statusCode: 200));

        // WHEN/THEN
        expect(dataSource.createApiToken(), throwsA(isA<HeliumException>()));
      });
    });

    group('revokeApiToken', () {
      test('completes successfully on 204 response', () async {
        // GIVEN
        when(
          () => mockDio.delete(any()),
        ).thenAnswer((_) async => givenSuccessResponse(null, statusCode: 204));

        // WHEN/THEN
        expect(dataSource.revokeApiToken(), completes);
      });
    });

    group('loginWithApple', () {
      const timezoneChannel = MethodChannel('flutter_timezone');

      setUp(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(timezoneChannel, (call) async => 'America/Chicago');
      });

      tearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(timezoneChannel, null);
      });

      test('posts the Apple authorization code when given', () async {
        // GIVEN
        when(
          () => mockDio.post(any(), data: any(named: 'data')),
        ).thenThrow(givenDioException(statusCode: 401, message: 'Unauthorized'));

        // WHEN
        await expectLater(
          dataSource.loginWithApple(
            'firebase-id-token',
            authorizationCode: 'apple-code',
          ),
          throwsA(isA<HeliumException>()),
        );

        // THEN
        final data =
            verify(
                  () => mockDio.post(any(), data: captureAny(named: 'data')),
                ).captured.single
                as Map<String, dynamic>;
        expect(data['provider'], 'apple');
        expect(data['authorization_code'], 'apple-code');
      });

      test('omits the authorization code when there is none', () async {
        // GIVEN
        when(
          () => mockDio.post(any(), data: any(named: 'data')),
        ).thenThrow(givenDioException(statusCode: 401, message: 'Unauthorized'));

        // WHEN
        await expectLater(
          dataSource.loginWithApple('firebase-id-token'),
          throwsA(isA<HeliumException>()),
        );

        // THEN
        final data =
            verify(
                  () => mockDio.post(any(), data: captureAny(named: 'data')),
                ).captured.single
                as Map<String, dynamic>;
        expect(data.containsKey('authorization_code'), isFalse);
      });
    });

    group('syncOAuthProviders', () {
      test('posts the Firebase ID token', () async {
        // GIVEN
        when(
          () => mockDio.post(any(), data: any(named: 'data')),
        ).thenAnswer((_) async => givenSuccessResponse(null, statusCode: 204));

        // WHEN
        await dataSource.syncOAuthProviders('firebase-id-token');

        // THEN
        verify(
          () => mockDio.post(
            '/auth/user/oauthproviders/sync/',
            data: {'id_token': 'firebase-id-token'},
          ),
        ).called(1);
      });

      test('posts the Apple authorization code when given', () async {
        // GIVEN
        when(
          () => mockDio.post(any(), data: any(named: 'data')),
        ).thenAnswer((_) async => givenSuccessResponse(null, statusCode: 204));

        // WHEN
        await dataSource.syncOAuthProviders(
          'firebase-id-token',
          authorizationCode: 'apple-code',
        );

        // THEN
        verify(
          () => mockDio.post(
            '/auth/user/oauthproviders/sync/',
            data: {
              'id_token': 'firebase-id-token',
              'authorization_code': 'apple-code',
            },
          ),
        ).called(1);
      });
    });

    group('removeOAuthProvider', () {
      test('deletes the provider', () async {
        // GIVEN
        when(
          () => mockDio.delete(any()),
        ).thenAnswer((_) async => givenSuccessResponse(null, statusCode: 204));

        // WHEN
        await dataSource.removeOAuthProvider('microsoft');

        // THEN
        verify(
          () => mockDio.delete('/auth/user/oauthproviders/microsoft/'),
        ).called(1);
      });
    });

    group('deleteAccount', () {
      test(
        'returns NoContentResponseModel and clears storage on 204',
        () async {
          // GIVEN
          when(
            () => mockDio.delete(any(), data: any(named: 'data')),
          ).thenAnswer(
            (_) async => givenSuccessResponse(null, statusCode: 204),
          );

          final request = DeleteAccountRequestModel(password: 'password123');

          // WHEN
          final result = await dataSource.deleteAccount(request);

          // THEN
          expect(result.message, contains('deleted'));
          verify(() => mockDioClient.clearStorage()).called(1);
        },
      );
    });

    group('deleteExampleSchedule', () {
      const message =
          'The example schedule was cleared, except for anything that changed.';

      test('returns null and clears the cache on 204', () async {
        // GIVEN
        when(() => mockDio.delete(any())).thenAnswer(
          (_) async => givenSuccessResponse(null, statusCode: 204),
        );

        // WHEN
        final result = await dataSource.deleteExampleSchedule();

        // THEN
        expect(result, isNull);
        verify(() => mockCacheService.clearAll()).called(1);
      });

      test(
        'returns the message and clears the cache when anything was kept (200)',
        () async {
          // GIVEN
          when(() => mockDio.delete(any())).thenAnswer(
            (_) async => givenSuccessResponse({'message': message}),
          );

          // WHEN
          final result = await dataSource.deleteExampleSchedule();

          // THEN
          expect(result, message);
          verify(() => mockCacheService.clearAll()).called(1);
        },
      );

      test('throws and keeps the cache on a 400', () async {
        // GIVEN
        when(() => mockDio.delete(any())).thenThrow(
          givenDioException(
            statusCode: 400,
            responseData: [message],
            message: 'Validation error',
          ),
        );

        // WHEN/THEN
        await expectLater(
          dataSource.deleteExampleSchedule(),
          throwsA(isA<HeliumException>()),
        );
        verifyNever(() => mockCacheService.clearAll());
      });

      test('throws and keeps the cache on a server error', () async {
        // GIVEN
        when(() => mockDio.delete(any())).thenThrow(givenServerException());

        // WHEN/THEN
        await expectLater(
          dataSource.deleteExampleSchedule(),
          throwsA(isA<ServerException>()),
        );
        verifyNever(() => mockCacheService.clearAll());
      });
    });

    group('changePassword', () {
      test('returns UserModel on 200 response', () async {
        // GIVEN
        final json = givenUserJson();
        when(
          () => mockDio.put(any(), data: any(named: 'data')),
        ).thenAnswer((_) async => givenSuccessResponse(json));

        final request = ChangePasswordRequestModel(
          oldPassword: 'old_password',
          password: 'new_password',
        );

        // WHEN
        final result = await dataSource.changePassword(request);

        // THEN
        verifyUserMatchesJson(result, json);
      });

      test('throws ValidationException on wrong current password', () async {
        // GIVEN
        when(() => mockDio.put(any(), data: any(named: 'data'))).thenThrow(
          givenValidationException({
            'current_password': ['Current password is incorrect'],
          }),
        );

        final request = ChangePasswordRequestModel(
          oldPassword: 'wrong_password',
          password: 'new_password',
        );

        // WHEN/THEN
        expect(
          () => dataSource.changePassword(request),
          throwsA(isA<ValidationException>()),
        );
      });
    });

    group('forgotPassword', () {
      test('returns NoContentResponseModel on 202 response', () async {
        // GIVEN
        when(
          () => mockDio.put(any(), data: any(named: 'data')),
        ).thenAnswer((_) async => givenSuccessResponse({}, statusCode: 202));

        final request = ForgotPasswordRequestModel(email: 'user@test.com');

        // WHEN
        final result = await dataSource.forgotPassword(request);

        // THEN
        expect(result.message, contains('email sent'));
      });
    });

    group('confirmPasswordReset', () {
      test('returns TokenResponseModel and saves tokens on 200 response',
          () async {
        // GIVEN
        final json = givenTokenResponseJson(
          access: 'reset_access_token',
          refresh: 'reset_refresh_token',
        );
        when(
          () => mockDio.put(any(), data: any(named: 'data')),
        ).thenAnswer((_) async => givenSuccessResponse(json, statusCode: 200));

        final request = ResetPasswordRequestModel(
          uid: 'abc123',
          token: 'valid-token',
          password: 'newpassword123',
        );

        // WHEN
        final result = await dataSource.confirmPasswordReset(request);

        // THEN
        verifyTokenResponseMatchesJson(result, json);
        verify(
          () => mockDioClient.saveTokens(
            'reset_access_token',
            'reset_refresh_token',
          ),
        ).called(1);
      });

      test('throws ValidationException on 400 response', () async {
        // GIVEN
        when(() => mockDio.put(any(), data: any(named: 'data'))).thenThrow(
          givenValidationException({
            'token': ['Invalid or expired token'],
          }),
        );

        final request = ResetPasswordRequestModel(
          uid: 'abc123',
          token: 'expired-token',
          password: 'newpassword123',
        );

        // WHEN/THEN
        expect(
          () => dataSource.confirmPasswordReset(request),
          throwsA(isA<ValidationException>()),
        );
      });
    });

    group('describeAuthorization', () {
      const query = 'client_id=abc&scope=planner%3Aread&state=xyz';

      test('passes the query unchanged and bypasses the cache', () async {
        // GIVEN
        final refreshOptions = Options();
        when(() => mockCacheService.forceRefreshOptions()).thenReturn(refreshOptions);
        when(
          () => mockDio.get(any(), options: any(named: 'options')),
        ).thenAnswer((_) async => givenSuccessResponse({
              'client_name': 'Claude',
              'redirect_uri': 'https://claude.ai/api/mcp/auth_callback',
              'scopes': [
                {'scope': 'planner:read', 'description': 'Read your classes'},
              ],
            }));

        // WHEN
        final result = await dataSource.describeAuthorization(query);

        // THEN
        verify(() => mockDio.get('/auth/oauth/authorize/?$query', options: refreshOptions)).called(1);
        expect(result.clientName, 'Claude');
        expect(result.redirectUri, 'https://claude.ai/api/mcp/auth_callback');
        expect(result.scopes.single.description, 'Read your classes');
      });

      test('throws ValidationException carrying the error redirect on 400 response', () async {
        // GIVEN
        when(() => mockCacheService.forceRefreshOptions()).thenReturn(Options());
        when(
          () => mockDio.get(any(), options: any(named: 'options')),
        ).thenThrow(givenValidationException({
          'error': 'invalid_scope',
          'error_description': 'Invalid scope.',
          'redirect_uri': 'https://claude.ai/api/mcp/auth_callback?error=invalid_scope',
        }));

        // WHEN/THEN
        expect(
          () => dataSource.describeAuthorization(query),
          throwsA(isA<ValidationException>().having(
            (e) => (e.details as Map)['redirect_uri'],
            'redirect_uri',
            'https://claude.ai/api/mcp/auth_callback?error=invalid_scope',
          )),
        );
      });
    });

    group('decideAuthorization', () {
      test('posts the decision and returns the redirect', () async {
        // GIVEN
        when(
          () => mockDio.post(any(), data: any(named: 'data')),
        ).thenAnswer((_) async => givenSuccessResponse({
              'redirect_uri': 'https://claude.ai/api/mcp/auth_callback?code=c&state=xyz',
            }));

        // WHEN
        final result = await dataSource.decideAuthorization('state=xyz', allow: true);

        // THEN
        verify(() => mockDio.post('/auth/oauth/authorize/?state=xyz', data: {'allow': true})).called(1);
        expect(result, 'https://claude.ai/api/mcp/auth_callback?code=c&state=xyz');
      });

      test('posts the approved scopes', () async {
        // GIVEN
        when(
          () => mockDio.post(any(), data: any(named: 'data')),
        ).thenAnswer((_) async => givenSuccessResponse({
              'redirect_uri': 'https://claude.ai/api/mcp/auth_callback?code=c&state=xyz',
            }));

        // WHEN
        await dataSource.decideAuthorization(
          'state=xyz',
          allow: true,
          scopes: ['planner:read', 'planner:notes:read'],
        );

        // THEN
        verify(() => mockDio.post('/auth/oauth/authorize/?state=xyz', data: {
              'allow': true,
              'scopes': ['planner:read', 'planner:notes:read'],
            })).called(1);
      });
    });

    group('error handling', () {
      test('throws ServerException on 500 response', () async {
        // GIVEN
        when(() => mockDio.get(any())).thenThrow(givenServerException());

        // WHEN/THEN
        expect(() => dataSource.getUser(), throwsA(isA<ServerException>()));
      });

      test('throws NetworkException on timeout', () async {
        // GIVEN
        when(() => mockDio.get(any())).thenThrow(givenNetworkException());

        // WHEN/THEN
        expect(() => dataSource.getUser(), throwsA(isA<NetworkException>()));
      });
    });
  });
}
