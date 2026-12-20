import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as raw_sqlite;
import 'package:valufi_app/core/storage/database_key_manager.dart';
import 'package:valufi_app/core/storage/encrypted_probe_database.dart';
import 'package:valufi_app/core/storage/encrypted_storage_errors.dart';
import 'package:valufi_app/core/storage/secure_key_store.dart';

class _MemKeyStore implements SecureKeyStore {
  final Map<String, String> _data = {};

  @override
  Future<String?> read(String key) async => _data[key];

  @override
  Future<void> write(String key, String value) async => _data[key] = value;

  @override
  Future<void> delete(String key) async => _data.remove(key);
}

void main() {
  test(
    'EncryptedProbeDatabase encrypts at rest with native SQLCipher and fails closed on wrong/missing key',
    () async {
      final tempDir = await Directory.systemTemp.createTemp('valufi_p0_04_');
      final dbFile = File(p.join(tempDir.path, 'probe.sqlite'));
      final walFile = File('${dbFile.path}-wal');
      final journalFile = File('${dbFile.path}-journal');

      const syntheticMarker = 'VALUFI_SYNTHETIC_MARKER_HOST_7a6b5c4d';
      const wrongKeyHex =
          '0000000000000000000000000000000000000000000000000000000000000000';

      final keyManager = DatabaseKeyManager(keyStore: _MemKeyStore());
      final keyHex = await keyManager.getOrCreateKey(databaseExists: false);

      try {
        // 1. Create encrypted DB, confirm native cipher active, write synthetic data.
        final db = await EncryptedProbeDatabase.open(
          file: dbFile,
          keyHex: keyHex,
        );
        expect(db.cipherVersion, isNotEmpty);
        expect(db.cipherVersion.toLowerCase(), isNot(contains('sqlite3mc')));
        // Safe non-secret diagnostic confirming exact active SQLCipher runtime version.
        // ignore: avoid_print
        print('RUNTIME_CIPHER_VERSION=${db.cipherVersion}');
        await db.writeProbe(id: 'row-1', marker: syntheticMarker);
        await db.close();

        // 2. Verify ciphertext at rest: no plaintext SQLite header or marker bytes.
        final headerBytes = utf8.encode('SQLite format 3\u0000');
        final markerBytes = utf8.encode(syntheticMarker);
        final dbBytes = await dbFile.readAsBytes();
        expect(dbBytes.length, greaterThan(0));
        expect(_startsWith(dbBytes, headerBytes), isFalse);
        expect(_containsSequence(dbBytes, markerBytes), isFalse);

        for (final sidecar in [walFile, journalFile]) {
          if (await sidecar.exists()) {
            expect(
              _containsSequence(await sidecar.readAsBytes(), markerBytes),
              isFalse,
            );
          }
        }

        // 3. Reopen with correct key and read marker back.
        final reopened = await EncryptedProbeDatabase.open(
          file: dbFile,
          keyHex: keyHex,
        );
        expect(await reopened.readProbe('row-1'), equals(syntheticMarker));
        await reopened.close();

        final bytesBeforeFailedOpen = await dbFile.readAsBytes();

        // 4. Standard unencrypted sqlite3 read MUST fail on encrypted DB.
        expect(() {
          final plain = raw_sqlite.sqlite3.open(dbFile.path);
          try {
            plain.select('SELECT marker FROM probe_entries;');
          } finally {
            plain.close();
          }
        }, throwsA(isA<raw_sqlite.SqliteException>()));

        // 5. Wrong key MUST fail closed and MUST NOT modify or delete existing file.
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
        expect(await dbFile.readAsBytes(), equals(bytesBeforeFailedOpen));

        // 6. Correct key STILL reads original data intact after failed unlock.
        final recovered = await EncryptedProbeDatabase.open(
          file: dbFile,
          keyHex: keyHex,
        );
        expect(await recovered.readProbe('row-1'), equals(syntheticMarker));
        await recovered.close();
      } finally {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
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
