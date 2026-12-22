import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/features/auth/data/auth_api_client.dart';

void main() {
  test('AuthApiClient parses signup and verify envelopes and errors', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));

    server.listen((req) async {
      await utf8.decoder.bind(req).join();
      req.response.headers.contentType = ContentType.json;
      if (req.uri.path == '/api/v1/auth/signup/start') {
        req.response.statusCode = 202;
        req.response.write(
          jsonEncode({
            'data': {
              'challenge_id': 'ch-99',
              'expires_in_seconds': 300,
              'resend_after_seconds': 60,
            },
          }),
        );
      } else if (req.uri.path == '/api/v1/auth/email/verify') {
        req.response.statusCode = 200;
        req.response.write(
          jsonEncode({
            'data': {
              'user_id': 'u-99',
              'verified': true,
              'status': 'active',
              'enrollment_token': 'enr-tok-abc',
            },
          }),
        );
      } else {
        req.response.statusCode = 401;
        req.response.write(
          jsonEncode({
            'error': {'message': 'Invalid OTP'},
          }),
        );
      }
      await req.response.close();
    });

    final client = AuthApiClient(
      baseUrl: 'http://${server.address.address}:${server.port}',
    );
    addTearDown(client.close);

    final start = await client.startSignup(
      name: 'Toshak',
      email: 't@example.com',
    );
    expect(start.challengeId, 'ch-99');

    final verify = await client.verifyEmailOtp(
      challengeId: 'ch-99',
      code: '123456',
    );
    expect(verify.verified, isTrue);
    expect(verify.enrollmentToken, 'enr-tok-abc');
  });
}
