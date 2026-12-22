import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/features/auth/data/auth_token_store.dart';

void main() {
  test('InMemoryAuthTokenStore persists and clears refresh token', () async {
    final store = InMemoryAuthTokenStore();
    expect(await store.readRefreshToken(), isNull);

    await store.writeRefreshToken('rt-secret-1');
    expect(await store.readRefreshToken(), 'rt-secret-1');

    await store.clearRefreshToken();
    expect(await store.readRefreshToken(), isNull);
  });
}
