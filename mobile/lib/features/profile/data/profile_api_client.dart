import 'dart:convert';
import 'dart:io';

import '../domain/profile_models.dart';

/// Typed HTTP client for ValuFi Go `/api/v1/me/*` profile, preferences, and
/// referral endpoints. Never transmits local finance data or encryption keys.
class ProfileApiClient {
  ProfileApiClient({
    required this.baseUrl,
    required this.accessTokenProvider,
    HttpClient? httpClient,
  }) : _httpClient = httpClient ?? HttpClient();

  final String baseUrl;
  final String? Function() accessTokenProvider;
  final HttpClient _httpClient;

  Uri _uri(String path) => Uri.parse('$baseUrl$path');

  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final token = accessTokenProvider();
    if (token == null || token.isEmpty) {
      throw const HttpException('Missing access token.');
    }
    final req = await _httpClient.openUrl(method, _uri(path));
    req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    req.headers.set(HttpHeaders.acceptHeader, 'application/json');
    if (body != null) {
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode(body));
    }
    final res = await req.close();
    final raw = await utf8.decodeStream(res);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw HttpException('Request failed with status ${res.statusCode}.');
    }
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    final data = decoded['data'];
    return data is Map<String, dynamic> ? data : decoded;
  }

  Future<UserProfile> getProfile() async =>
      UserProfile.fromJson(await _request('GET', '/api/v1/me/profile'));

  Future<UserProfile> updateDisplayName(String displayName) async =>
      UserProfile.fromJson(
        await _request(
          'PATCH',
          '/api/v1/me/profile',
          body: {'display_name': displayName},
        ),
      );

  Future<UserPreferences> getPreferences() async =>
      UserPreferences.fromJson(await _request('GET', '/api/v1/me/preferences'));

  Future<UserPreferences> updatePreferences(UserPreferences prefs) async =>
      UserPreferences.fromJson(
        await _request('PATCH', '/api/v1/me/preferences', body: prefs.toJson()),
      );

  Future<ReferralInfo> getReferral() async =>
      ReferralInfo.fromJson(await _request('GET', '/api/v1/me/referral'));
}
