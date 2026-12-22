/// Environment-driven API configuration for ValuFi Mobile.
/// Override via `--dart-define=VALUFI_API_BASE_URL=https://...` in staging/production.
abstract final class AuthConfig {
  static const apiBaseUrl = String.fromEnvironment(
    'VALUFI_API_BASE_URL',
    defaultValue: 'http://10.0.2.2:8081',
  );
}
