import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/features/auth/data/auth_api_client.dart';
import 'package:valufi_app/features/auth/data/auth_token_store.dart';
import 'package:valufi_app/features/auth/data/passkey_adapter.dart';
import 'package:valufi_app/features/auth/domain/auth_state.dart';
import 'package:valufi_app/features/auth/presentation/auth_controller.dart';

class _InMemoryTokenStore implements AuthTokenStore {
  String? _refreshToken;

  @override
  Future<void> clearRefreshToken() async => _refreshToken = null;

  @override
  Future<String?> readRefreshToken() async => _refreshToken;

  @override
  Future<void> writeRefreshToken(String token) async => _refreshToken = token;
}

class _FakePasskeyAdapter implements PasskeyAdapter {
  @override
  Future<Map<String, dynamic>> registerPasskey({
    required Map<String, dynamic> creationOptions,
  }) async => {'responseJson': '{"id":"cred-test-1"}'};

  @override
  Future<Map<String, dynamic>> authenticateWithPasskey({
    required Map<String, dynamic> requestOptions,
  }) async => {'responseJson': '{"id":"cred-test-1","signature":"sig-test"}'};
}

void main() {
  setUp(() {
    final prev = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = prev);
  });

  test('enrollPasskey invokes begin -> adapter -> finish', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));

    final paths = <String>[];
    server.listen((req) async {
      await utf8.decoder.bind(req).join();
      paths.add(req.uri.path);
      req.response.headers.contentType = ContentType.json;
      req.response.statusCode = 200;
      if (req.uri.path == ConsumerAuthRoutes.passkeyRegisterBegin) {
        req.response.write(
          jsonEncode({
            'data': {
              'ceremony_id': 'cer-reg-1',
              'options': {'challenge': 'abc'},
            },
          }),
        );
      } else {
        req.response.write(
          jsonEncode({
            'data': {'registered': true},
          }),
        );
      }
      await req.response.close();
    });

    final container = ProviderContainer(
      overrides: [
        authApiClientProvider.overrideWithValue(
          AuthApiClient(baseUrl: 'http://127.0.0.1:${server.port}'),
        ),
        authTokenStoreProvider.overrideWithValue(_InMemoryTokenStore()),
        passkeyAdapterProvider.overrideWithValue(_FakePasskeyAdapter()),
      ],
    );
    addTearDown(container.dispose);

    final ok = await container
        .read(authControllerProvider.notifier)
        .enrollPasskey(enrollmentToken: 'enr-tok-1');

    expect(ok, isTrue);
    expect(paths, [
      ConsumerAuthRoutes.passkeyRegisterBegin,
      ConsumerAuthRoutes.passkeyRegisterFinish,
    ]);
  });

  test(
    'loginWithPasskey persists refresh token and authenticates state',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      server.listen((req) async {
        await utf8.decoder.bind(req).join();
        req.response.headers.contentType = ContentType.json;
        req.response.statusCode = 200;
        if (req.uri.path == ConsumerAuthRoutes.passkeyLoginBegin) {
          req.response.write(
            jsonEncode({
              'data': {
                'ceremony_id': 'cer-login-1',
                'options': {'challenge': 'xyz'},
              },
            }),
          );
        } else {
          req.response.write(
            jsonEncode({
              'data': {
                'access_token': 'acc-pk-1',
                'refresh_token': 'ref-pk-1',
                'session_id': 'sess-1',
                'device_id': 'dev-1',
              },
            }),
          );
        }
        await req.response.close();
      });

      final tokenStore = _InMemoryTokenStore();
      final container = ProviderContainer(
        overrides: [
          authApiClientProvider.overrideWithValue(
            AuthApiClient(baseUrl: 'http://127.0.0.1:${server.port}'),
          ),
          authTokenStoreProvider.overrideWithValue(tokenStore),
          passkeyAdapterProvider.overrideWithValue(_FakePasskeyAdapter()),
        ],
      );
      addTearDown(container.dispose);

      final ok = await container
          .read(authControllerProvider.notifier)
          .loginWithPasskey();

      expect(ok, isTrue);
      expect(
        container.read(authControllerProvider).status,
        AuthStatus.authenticated,
      );
      expect(container.read(sessionManagerProvider).accessToken, 'acc-pk-1');
      expect(await tokenStore.readRefreshToken(), 'ref-pk-1');
    },
  );
}
