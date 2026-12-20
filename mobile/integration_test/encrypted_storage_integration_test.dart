import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:valufi_app/core/storage/database_key_manager.dart';
import 'package:valufi_app/core/storage/encrypted_probe_database.dart';
import 'package:valufi_app/core/storage/encrypted_storage_errors.dart';
import 'package:valufi_app/core/storage/secure_key_store.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Encrypted SQLite probe verifies cipher, key persistence, wrong-key failure, and ciphertext at rest',
    (tester) async {
      final supportDir = await getApplicationSupportDirectory();
      final dbFile = File(p.join(supportDir.path, 'valufi_p0_04_probe.sqlite'));
      final walFile = File('${dbFile.path}-wal');
      final journalFile = File('${dbFile.path}-journal');

      const testKeyName = 'valufi.test.p0_04.dek';
      const syntheticMarker = 'VALUFI_SYNTHETIC_MARKER_P004_9f8e7d6c';
      const wrongKeyHex =
          '0000000000000000000000000000000000000000000000000000000000000000';

      final keyStore = PlatformSecureKeyStore();
      final keyManager = DatabaseKeyManager(
        keyStore: keyStore,
        storageKey: testKeyName,
      );

      // Start from a clean isolated probe path.
      for (final f in [dbFile, walFile, journalFile]) {
        if (await f.exists()) await f.delete();
      }
      await keyStore.delete(testKeyName);

      try {
        // 1. Generate and persist key in platform Keystore/Keychain.
        final keyHex = await keyManager.getOrCreateKey(databaseExists: false);
        expect(keyHex.length, 64);

        // 2. Confirm key survives fresh manager/storage read (simulates restart).
        final restartedManager = DatabaseKeyManager(
          keyStore: PlatformSecureKeyStore(),
          storageKey: testKeyName,
        );
        final reloadedKey = await restartedManager.getOrCreateKey(
          databaseExists: true,
        );
        expect(reloadedKey, equals(keyHex));

        // 3. Create encrypted DB, verify active cipher, write synthetic marker, close.
        final db = await EncryptedProbeDatabase.open(
          file: dbFile,
          keyHex: keyHex,
        );
        expect(db.cipherVersion, isNotEmpty);
        expect(db.cipherVersion.toLowerCase(), isNot(contains('sqlite3mc')));
        // Safe non-secret diagnostic confirming exact active SQLCipher runtime version.
        // ignore: avoid_print
        print('DEVICE_CIPHER_VERSION=${db.cipherVersion}');
        await db.writeProbe(id: 'probe-1', marker: syntheticMarker);
        await db.close();

        // 4. Inspect raw bytes: header must NOT be plaintext SQLite, and
        //    synthetic marker must NOT appear in DB or WAL/journal files.
        final headerBytes = utf8.encode('SQLite format 3\u0000');
        final markerBytes = utf8.encode(syntheticMarker);
        final dbBytes = await dbFile.readAsBytes();
        expect(dbBytes.length, greaterThan(0));
        expect(_startsWith(dbBytes, headerBytes), isFalse);
        expect(_containsSequence(dbBytes, markerBytes), isFalse);

        for (final sidecar in [walFile, journalFile]) {
          if (await sidecar.exists()) {
            final bytes = await sidecar.readAsBytes();
            expect(_containsSequence(bytes, markerBytes), isFalse);
          }
        }

        // 5. Reopen with correct key and read marker back.
        final reopened = await EncryptedProbeDatabase.open(
          file: dbFile,
          keyHex: reloadedKey,
        );
        final readBack = await reopened.readProbe('probe-1');
        expect(readBack, equals(syntheticMarker));
        await reopened.close();

        final bytesBeforeBadUnlock = await dbFile.readAsBytes();

        // 6. Wrong key MUST fail closed and MUST NOT modify or delete existing DB.
        await expectLater(
          () => EncryptedProbeDatabase.open(file: dbFile, keyHex: wrongKeyHex),
          throwsA(
            isA<EncryptedStorageException>()
                .having(
                  (e) => e.code,
                  'code',
                  EncryptedStorageErrorCode.decryptionFailed,
                )
                .having(
                  (e) => e.toString(),
                  'toString',
                  isNot(contains(wrongKeyHex)),
                )
                .having(
                  (e) => e.toString(),
                  'toString',
                  isNot(contains(keyHex)),
                ),
          ),
        );
        expect(await dbFile.exists(), isTrue);
        expect(await dbFile.readAsBytes(), equals(bytesBeforeBadUnlock));

        // 7. Missing key MUST fail closed.
        await expectLater(
          () => EncryptedProbeDatabase.open(file: dbFile, keyHex: null),
          throwsA(
            isA<EncryptedStorageException>().having(
              (e) => e.code,
              'code',
              EncryptedStorageErrorCode.missingKey,
            ),
          ),
        );

        // 8. Existing encrypted data MUST remain readable after failed unlock attempts.
        final verifiedAfterFail = await EncryptedProbeDatabase.open(
          file: dbFile,
          keyHex: reloadedKey,
        );
        expect(await verifiedAfterFail.readProbe('probe-1'), syntheticMarker);
        await verifiedAfterFail.close();
      } finally {
        for (final f in [dbFile, walFile, journalFile]) {
          if (await f.exists()) await f.delete();
        }
        await keyStore.delete(testKeyName);
      }
    },
  );
}

bool _startsWith(Uint8List data, List<int> prefix) {
  if (data.length < prefix.length) return false;
  for (var i = 0; i < prefix.length; i++) {
    if (data[i] != prefix[i]) return false;
  }
  return true;
}

bool _containsSequence(Uint8List haystack, List<int> needle) {
  if (needle.isEmpty || haystack.length < needle.length) return false;
  for (var i = 0; i <= haystack.length - needle.length; i++) {
    var matched = true;
    for (var j = 0; j < needle.length; j++) {
      if (haystack[i + j] != needle[j]) {
        matched = false;
        break;
      }
    }
    if (matched) return true;
  }
  return false;
}
