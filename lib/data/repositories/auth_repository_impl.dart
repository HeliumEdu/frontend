import 'package:heliumapp/data/models/auth/api_token_model.dart';
import 'package:heliumapp/data/models/auth/request/change_email_request_model.dart';
import 'package:heliumapp/data/models/auth/request/change_password_request_model.dart';
import 'package:heliumapp/data/models/auth/request/delete_account_request_model.dart';
import 'package:heliumapp/data/models/auth/request/forgot_password_request_model.dart';
import 'package:heliumapp/data/models/auth/request/reset_password_request_model.dart';
import 'package:heliumapp/data/models/auth/login_request_model.dart';
import 'package:heliumapp/data/models/auth/oauth_authorization_model.dart';
import 'package:heliumapp/data/models/auth/private_feed_model.dart';
import 'package:heliumapp/data/models/auth/request/refresh_token_request_model.dart';
import 'package:heliumapp/data/models/auth/register_request_model.dart';
import 'package:heliumapp/data/models/auth/token_response_model.dart';
import 'package:heliumapp/data/models/auth/request/update_settings_request_model.dart';
import 'package:heliumapp/data/models/auth/user_model.dart';
import 'package:heliumapp/data/models/auth/user_settings_model.dart';
import 'package:heliumapp/data/models/no_content_response_model.dart';
import 'package:heliumapp/data/sources/auth_remote_data_source.dart';
import 'package:heliumapp/domain/repositories/auth_repository.dart';

class AuthRepositoryImpl implements AuthRepository {
  final AuthRemoteDataSource remoteDataSource;

  AuthRepositoryImpl({required this.remoteDataSource});

  @override
  Future<NoContentResponseModel> register(RegisterRequestModel request) async {
    return remoteDataSource.register(request);
  }

  @override
  Future<TokenResponseModel> verifyEmail(
    String email,
    String code,
  ) async {
    return remoteDataSource.verifyEmail(email, code);
  }

  @override
  Future<NoContentResponseModel> resendVerificationEmail(String email) async {
    return remoteDataSource.resendVerificationEmail(email);
  }

  @override
  Future<TokenResponseModel> login(LoginRequestModel request) async {
    return remoteDataSource.login(request);
  }

  @override
  Future<TokenResponseModel> loginWithGoogle(String firebaseIdToken) async {
    return remoteDataSource.loginWithGoogle(firebaseIdToken);
  }

  @override
  Future<TokenResponseModel> loginWithApple(
    String firebaseIdToken, {
    String? authorizationCode,
  }) async {
    return remoteDataSource.loginWithApple(
      firebaseIdToken,
      authorizationCode: authorizationCode,
    );
  }

  @override
  Future<TokenResponseModel> loginWithMicrosoft(String firebaseIdToken) async {
    return remoteDataSource.loginWithMicrosoft(firebaseIdToken);
  }

  @override
  Future<TokenResponseModel> refreshToken(
    RefreshTokenRequestModel request,
  ) async {
    return remoteDataSource.refreshToken(request);
  }

  @override
  Future<void> logout() async {
    return remoteDataSource.logout();
  }

  @override
  Future<UserModel> getUser() async {
    return remoteDataSource.getUser();
  }

  @override
  Future<NoContentResponseModel> deleteAccount(
    DeleteAccountRequestModel request,
  ) async {
    return remoteDataSource.deleteAccount(request);
  }

  @override
  Future<UserModel> changePassword(ChangePasswordRequestModel request) async {
    return remoteDataSource.changePassword(request);
  }

  @override
  Future<UserModel> changeEmail(ChangeEmailRequestModel request) async {
    return remoteDataSource.changeEmail(request);
  }

  @override
  Future<UserSettingsModel> updateUserSettings(
    UpdateSettingsRequestModel request,
  ) async {
    return remoteDataSource.updateUserSettings(request);
  }

  @override
  Future<PrivateFeedModel> enablePrivateFeeds() async {
    return remoteDataSource.enablePrivateFeeds();
  }

  @override
  Future<void> disablePrivateFeeds() async {
    return remoteDataSource.disablePrivateFeeds();
  }

  @override
  Future<ApiTokenModel> createApiToken() async {
    return remoteDataSource.createApiToken();
  }

  @override
  Future<void> revokeApiToken() async {
    return remoteDataSource.revokeApiToken();
  }

  @override
  Future<void> syncOAuthProviders(
    String firebaseIdToken, {
    String? authorizationCode,
  }) async {
    return remoteDataSource.syncOAuthProviders(
      firebaseIdToken,
      authorizationCode: authorizationCode,
    );
  }

  @override
  Future<void> removeOAuthProvider(String provider) async {
    return remoteDataSource.removeOAuthProvider(provider);
  }

  @override
  Future<NoContentResponseModel> forgotPassword(
    ForgotPasswordRequestModel request,
  ) async {
    return remoteDataSource.forgotPassword(request);
  }

  @override
  Future<TokenResponseModel> confirmPasswordReset(
    ResetPasswordRequestModel request,
  ) async {
    return remoteDataSource.confirmPasswordReset(request);
  }

  @override
  Future<String?> deleteExampleSchedule() async {
    return remoteDataSource.deleteExampleSchedule();
  }

  @override
  Future<OAuthAuthorizationModel> describeAuthorization(String query) async {
    return remoteDataSource.describeAuthorization(query);
  }

  @override
  Future<String> decideAuthorization(
    String query, {
    required bool allow,
    List<String>? scopes,
  }) async {
    return remoteDataSource.decideAuthorization(
      query,
      allow: allow,
      scopes: scopes,
    );
  }
}
