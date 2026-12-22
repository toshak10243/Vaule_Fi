import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/features/auth/data/session_manager.dart';

void main() {
  test(
    'SessionManager coalesces concurrent refresh calls into one request',
    () async {
      var refreshCalls = 0;
      final mgr = SessionManager(
        onRefresh: () async {
          refreshCalls++;
          await Future<void>.delayed(const Duration(milliseconds: 20));
          return 'fresh-access-token';
        },
      );

      final results = await Future.wait(
        List.generate(6, (_) => mgr.refreshAccessToken()),
      );

      expect(refreshCalls, 1);
      expect(results, everyElement('fresh-access-token'));
      expect(mgr.accessToken, 'fresh-access-token');

      mgr.clear();
      expect(mgr.accessToken, isNull);
    },
  );
}
