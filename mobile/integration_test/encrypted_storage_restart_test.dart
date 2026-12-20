import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:valufi_app/core/storage/database_key_manager.dart';
import 'package:valufi_app/core/storage/encrypted_probe_database.dart';
import 'package:valufi_app/core/storage/secure_key_store.dart';

/// Genuine two-process Android restart verification test for P0.04.
///
/// Run in two separate OS processes (with `adb shell am force-stop` between):
///   1. flutter test integration_test/encrypted_storage_restart_test.dart -d `<id>` --dart-define=RESTART_PHASE=write
///   2. adb -s `<id>` shell am force-stop com.valufi.valufi_app
///   3. flutter test integration_test/encrypted_storage_restart_test.dart -d `<id>` --dart-define=RESTART_PHASE=verify
///
/// Uses only an isolated synthetic database and test-specific Keystore key.
/// Never clears app data, uninstalls the app, or deletes unrelated keys.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const phase = String.fromEnvironment('RESTART_PHASE', defaultValue: 'write');
  const testKeyName = 'valufi.test.p0_04.restart.dek';
  const syntheticMarker = 'VALUFI_TWO_PROCESS_RESTART_P004_c3d4e5f6';

  testWidgets('Two-process restart phase: $phase', (tester) async {
    final supportDir = await getApplicationSupportDirectory();
    final dbFile = File(
      p.join(supportDir.path, 'valufi_p0_04_restart_probe.sqlite'),
    );
    final walFile = File('${dbFile.path}-wal');
    final journalFile = File('${dbFile.path}-journal');

    final keyStore = PlatformSecureKeyStore();
    final keyManager = DatabaseKeyManager(
      keyStore: keyStore,
      storageKey: testKeyName,
    );

    if (phase == 'write') {
      // Remove only prior synthetic artifacts from this test, if any.
      for (final f in [dbFile, walFile, journalFile]) {
        if (await f.exists()) await f.delete();
      }
      await keyStore.delete(testKeyName);

      final keyHex = await keyManager.getOrCreateKey(databaseExists: false);
      final db = await EncryptedProbeDatabase.open(
        file: dbFile,
        keyHex: keyHex,
      );
      expect(db.cipherVersion, isNotEmpty);
      expect(db.cipherVersion.toLowerCase(), isNot(contains('sqlite3mc')));
      await db.writeProbe(id: 'restart-1', marker: syntheticMarker);
      await db.close();

      expect(await dbFile.exists(), isTrue);
      // ignore: avoid_print
      print('RESTART_PHASE_WRITE=OK cipher=${db.cipherVersion}');
    } else if (phase == 'verify') {
      try {
        // Must find existing DB and existing Keystore key; never generates a replacement.
        expect(await dbFile.exists(), isTrue);
        final keyHex = await keyManager.getOrCreateKey(databaseExists: true);
        final db = await EncryptedProbeDatabase.open(
          file: dbFile,
          keyHex: keyHex,
        );
        expect(db.cipherVersion, isNotEmpty);
        expect(db.cipherVersion.toLowerCase(), isNot(contains('sqlite3mc')));
        final marker = await db.readProbe('restart-1');
        expect(marker, equals(syntheticMarker));
        await db.close();

        // ignore: avoid_print
        print('RESTART_PHASE_VERIFY=OK cipher=${db.cipherVersion}');
      } finally {
        // Clean up only the synthetic probe DB and test-specific Keystore key.
        for (final f in [dbFile, walFile, journalFile]) {
          if (await f.exists()) await f.delete();
        }
        await keyStore.delete(testKeyName);
        // ignore: avoid_print
        print('RESTART_CLEANUP=OK');
      }
    } else {
      fail('Unknown RESTART_PHASE: $phase (expected "write" or "verify").');
    }
  });
}
