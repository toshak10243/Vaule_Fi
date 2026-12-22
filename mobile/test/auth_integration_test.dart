import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/app/router/app_router.dart';
import 'package:valufi_app/features/auth/data/auth_api_client.dart';
import 'package:valufi_app/features/auth/data/auth_config.dart';
import 'package:valufi_app/features/auth/data/auth_token_store.dart';
import 'package:valufi_app/features/auth/data/passkey_adapter.dart';
import 'package:valufi_app/features/auth/domain/auth_state.dart';
import 'package:valufi_app/features/auth/presentation/auth_controller.dart';

class _InMemoryTokenStore implements AuthTokenStore {
  _InMemoryTokenStore([this._refreshToken]);

  String? _refreshToken;
  int clearCalls = 0;

  @override
  Future<void> clearRefreshToken() async {
    clearCalls += 1;
    _refreshToken = null;
  }

  @override
  Future<String?> readRefreshToken() async => _refreshToken;

  @override
  Future<void> writeRefreshToken(String token) async {
    _refreshToken = token;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    final prev = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = prev);
  });

  test(
    'SessionManager single-flight refresh rotates and persists refresh token',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      var refreshCalls = 0;
      server.listen((req) async {
        await utf8.decoder.bind(req).join();
        req.response.headers.contentType = ContentType.json;
        if (req.method == 'POST' &&
            req.uri.path == ConsumerAuthRoutes.sessionRefresh) {
          refreshCalls += 1;
          await Future<void>.delayed(const Duration(milliseconds: 25));
          req.response.statusCode = 200;
          req.response.write(
            jsonEncode({
              'data': {
                'access_token': 'access-v2',
                'refresh_token': 'refresh-v2',
                'expires_in': 900,
              },
            }),
          );
        } else {
          req.response.statusCode = 404;
          req.response.write('{}');
        }
        await req.response.close();
      });

      final tokenStore = _InMemoryTokenStore('refresh-v1');
      final container = ProviderContainer(
        overrides: [
          authApiClientProvider.overrideWithValue(
            AuthApiClient(baseUrl: 'http://127.0.0.1:${server.port}'),
          ),
          authTokenStoreProvider.overrideWithValue(tokenStore),
        ],
      );
      addTearDown(container.dispose);

      final manager = container.read(sessionManagerProvider);
      final results = await Future.wait([
        manager.refreshAccessToken(),
        manager.refreshAccessToken(),
        manager.refreshAccessToken(),
      ]);

      expect(refreshCalls, 1);
      expect(results, ['access-v2', 'access-v2', 'access-v2']);
      expect(manager.accessToken, 'access-v2');
      expect(await tokenStore.readRefreshToken(), 'refresh-v2');
    },
  );

  test('restoreSession restores authenticated state on valid token', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));

    server.listen((req) async {
      await utf8.decoder.bind(req).join();
      req.response.headers.contentType = ContentType.json;
      req.response.statusCode = 200;
      req.response.write(
        jsonEncode({
          'data': {
            'access_token': 'restored-access',
            'refresh_token': 'restored-refresh',
            'expires_in': 900,
          },
        }),
      );
      await req.response.close();
    });

    final tokenStore = _InMemoryTokenStore('old-refresh');
    final container = ProviderContainer(
      overrides: [
        authApiClientProvider.overrideWithValue(
          AuthApiClient(baseUrl: 'http://127.0.0.1:${server.port}'),
        ),
        authTokenStoreProvider.overrideWithValue(tokenStore),
      ],
    );
    addTearDown(container.dispose);

    final ok = await container
        .read(authControllerProvider.notifier)
        .restoreSession();

    expect(ok, isTrue);
    expect(
      container.read(authControllerProvider).status,
      AuthStatus.authenticated,
    );
    expect(await tokenStore.readRefreshToken(), 'restored-refresh');
  });

  test(
    'logoutAndClearTokens revokes server session and clears tokens',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      var logoutCalled = false;
      server.listen((req) async {
        await utf8.decoder.bind(req).join();
        req.response.headers.contentType = ContentType.json;
        if (req.uri.path == '/api/v1/auth/logout') {
          logoutCalled = true;
          req.response.statusCode = 200;
          req.response.write('{}');
        } else {
          req.response.statusCode = 404;
          req.response.write('{}');
        }
        await req.response.close();
      });

      final tokenStore = _InMemoryTokenStore('active-refresh');
      final container = ProviderContainer(
        overrides: [
          authApiClientProvider.overrideWithValue(
            AuthApiClient(baseUrl: 'http://127.0.0.1:${server.port}'),
          ),
          authTokenStoreProvider.overrideWithValue(tokenStore),
        ],
      );
      addTearDown(container.dispose);

      container.read(sessionManagerProvider).setAccessToken('active-access');
      await container
          .read(authControllerProvider.notifier)
          .logoutAndClearTokens();

      expect(logoutCalled, isTrue);
      expect(tokenStore.clearCalls, 1);
      expect(await tokenStore.readRefreshToken(), isNull);
      expect(container.read(sessionManagerProvider).accessToken, isNull);
      expect(
        container.read(authControllerProvider).status,
        AuthStatus.unauthenticated,
      );
    },
  );

  test('computeAuthRedirect enforces authentication route guards', () {
    expect(
      computeAuthRedirect(
        status: AuthStatus.unauthenticated,
        location: AppRoutes.foundation,
      ),
      AppRoutes.login,
    );
    expect(
      computeAuthRedirect(
        status: AuthStatus.unauthenticated,
        location: AppRoutes.boot,
      ),
      isNull,
    );
    expect(
      computeAuthRedirect(
        status: AuthStatus.awaitingEmailOtp,
        location: AppRoutes.otp,
      ),
      isNull,
    );
    expect(
      computeAuthRedirect(
        status: AuthStatus.awaitingPasskeyEnrollment,
        location: AppRoutes.passkeyEnroll,
      ),
      isNull,
    );
    expect(
      computeAuthRedirect(
        status: AuthStatus.authenticated,
        location: AppRoutes.login,
      ),
      AppRoutes.foundation,
    );
    expect(
      computeAuthRedirect(
        status: AuthStatus.authenticated,
        location: AppRoutes.foundation,
      ),
      isNull,
    );
  });

  test(
    'PlatformPasskeyAdapter fails cleanly when native channel is unavailable',
    () async {
      final adapter = PlatformPasskeyAdapter();
      await expectLater(
        () =>
            adapter.authenticateWithPasskey(requestOptions: {'rpId': 'valufi'}),
        throwsA(
          isA<PasskeyAdapterException>().having(
            (e) => e.code,
            'code',
            'UNAVAILABLE',
          ),
        ),
      );
    },
  );
}
