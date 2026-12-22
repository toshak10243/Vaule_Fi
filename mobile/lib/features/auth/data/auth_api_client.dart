import 'dart:convert';
import 'dart:io';

import '../domain/auth_state.dart';
import 'auth_config.dart';

class AuthApiException implements Exception {
  const AuthApiException(this.statusCode, this.message);

  final int statusCode;
  final String message;

  @override
  String toString() => 'AuthApiException($statusCode): $message';
}

class OtpStartResponse {
  const OtpStartResponse({
    required this.challengeId,
    required this.expiresInSeconds,
    required this.resendAfterSeconds,
  });

  final String challengeId;
  final int expiresInSeconds;
  final int resendAfterSeconds;
}

class EmailVerifyResponse {
  const EmailVerifyResponse({
    required this.userId,
    required this.verified,
    required this.status,
    this.enrollmentToken,
  });

  final String userId;
  final bool verified;
  final String status;
  final String? enrollmentToken;
}

class SessionTokenPair {
  const SessionTokenPair({
    required this.accessToken,
    required this.refreshToken,
    required this.sessionId,
    required this.deviceId,
  });

  final String accessToken;
  final String refreshToken;
  final String sessionId;
  final String deviceId;
}

/// Typed HTTP client for ValuFi API v1 consumer authentication endpoints.
/// Uses dart:io HttpClient (zero external dependencies) and never logs secrets or tokens.
class AuthApiClient {
  AuthApiClient({this.baseUrl = AuthConfig.apiBaseUrl, HttpClient? httpClient})
    : _client = httpClient ?? HttpClient();

  final String baseUrl;
  final HttpClient _client;

  Future<OtpStartResponse> startSignup({
    required String name,
    required String email,
  }) async {
    final data = await _post(ConsumerAuthRoutes.signupStart, {
      'name': name.trim(),
      'email': email.trim(),
    });
    return OtpStartResponse(
      challengeId: data['challenge_id'] as String? ?? '',
      expiresInSeconds: (data['expires_in_seconds'] as num?)?.toInt() ?? 300,
      resendAfterSeconds: (data['resend_after_seconds'] as num?)?.toInt() ?? 60,
    );
  }

  Future<OtpStartResponse> resendEmailOtp({required String email}) async {
    final data = await _post(ConsumerAuthRoutes.emailResend, {
      'email': email.trim(),
    });
    return OtpStartResponse(
      challengeId: data['challenge_id'] as String? ?? '',
      expiresInSeconds: (data['expires_in_seconds'] as num?)?.toInt() ?? 300,
      resendAfterSeconds: (data['resend_after_seconds'] as num?)?.toInt() ?? 60,
    );
  }

  Future<EmailVerifyResponse> verifyEmailOtp({
    required String challengeId,
    required String code,
  }) async {
    final data = await _post(ConsumerAuthRoutes.emailVerify, {
      'challenge_id': challengeId,
      'code': code.trim(),
    });
    return EmailVerifyResponse(
      userId: data['user_id'] as String? ?? '',
      verified: data['verified'] as bool? ?? false,
      status: data['status'] as String? ?? '',
      enrollmentToken: data['enrollment_token'] as String?,
    );
  }

  Future<SessionTokenPair> refreshSession({
    required String refreshToken,
  }) async {
    final data = await _post(ConsumerAuthRoutes.sessionRefresh, {
      'refresh_token': refreshToken,
    });
    return SessionTokenPair(
      accessToken: data['access_token'] as String? ?? '',
      refreshToken: data['refresh_token'] as String? ?? '',
      sessionId: data['session_id'] as String? ?? '',
      deviceId: data['device_id'] as String? ?? '',
    );
  }

  Future<void> logout({required String accessToken}) async {
    await _post(ConsumerAuthRoutes.logout, const {}, bearerToken: accessToken);
  }

  Future<Map<String, dynamic>> getProfile({required String accessToken}) {
    return _get(ConsumerAuthRoutes.meProfile, bearerToken: accessToken);
  }

  Future<Map<String, dynamic>> getReferral({required String accessToken}) {
    return _get(ConsumerAuthRoutes.meReferral, bearerToken: accessToken);
  }

  Future<Map<String, dynamic>> beginPasskeyRegistration({
    required String enrollmentToken,
  }) {
    return _post(ConsumerAuthRoutes.passkeyRegisterBegin, {
      'enrollment_token': enrollmentToken,
    });
  }

  Future<Map<String, dynamic>> finishPasskeyRegistration({
    required String ceremonyId,
    required Map<String, dynamic> credentialResponse,
  }) {
    return _post(ConsumerAuthRoutes.passkeyRegisterFinish, {
      'ceremony_id': ceremonyId,
      'credential': credentialResponse,
    });
  }

  Future<Map<String, dynamic>> beginPasskeyLogin() {
    return _post(ConsumerAuthRoutes.passkeyLoginBegin, const {});
  }

  Future<SessionTokenPair> finishPasskeyLogin({
    required String ceremonyId,
    required Map<String, dynamic> assertionResponse,
  }) async {
    final data = await _post(ConsumerAuthRoutes.passkeyLoginFinish, {
      'ceremony_id': ceremonyId,
      'credential': assertionResponse,
    });
    return SessionTokenPair(
      accessToken: data['access_token'] as String? ?? '',
      refreshToken: data['refresh_token'] as String? ?? '',
      sessionId: data['session_id'] as String? ?? '',
      deviceId: data['device_id'] as String? ?? '',
    );
  }

  Future<Map<String, dynamic>> _get(
    String path, {
    required String bearerToken,
  }) async {
    final uri = Uri.parse('$baseUrl$path');
    final req = await _client.getUrl(uri);
    req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $bearerToken');
    final res = await req.close();
    final raw = await utf8.decoder.bind(res).join();
    Map<String, dynamic> decoded = const {};
    if (raw.isNotEmpty) {
      decoded = jsonDecode(raw) as Map<String, dynamic>;
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      final errObj = decoded['error'];
      final msg = errObj is Map<String, dynamic>
          ? (errObj['message'] as String? ?? 'Request failed')
          : 'Request failed';
      throw AuthApiException(res.statusCode, msg);
    }
    final data = decoded['data'];
    return data is Map<String, dynamic> ? data : const {};
  }

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body, {
    String? bearerToken,
  }) async {
    final uri = Uri.parse('$baseUrl$path');
    final req = await _client.postUrl(uri);
    req.headers.contentType = ContentType.json;
    if (bearerToken != null && bearerToken.isNotEmpty) {
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $bearerToken');
    }
    req.add(utf8.encode(jsonEncode(body)));
    final res = await req.close();
    final raw = await utf8.decoder.bind(res).join();
    Map<String, dynamic> decoded = const {};
    if (raw.isNotEmpty) {
      decoded = jsonDecode(raw) as Map<String, dynamic>;
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      final errObj = decoded['error'];
      final msg = errObj is Map<String, dynamic>
          ? (errObj['message'] as String? ?? 'Request failed')
          : 'Request failed';
      throw AuthApiException(res.statusCode, msg);
    }
    final data = decoded['data'];
    return data is Map<String, dynamic> ? data : const {};
  }

  void close() => _client.close();
}
