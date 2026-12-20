import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/core/storage/database_key_manager.dart';
import 'package:valufi_app/core/storage/encrypted_probe_database.dart';
import 'package:valufi_app/core/storage/encrypted_storage_errors.dart';
import 'package:valufi_app/core/storage/secure_key_store.dart';

class _InMemoryKeyStore implements SecureKeyStore {
  final Map<String, String> values = {};
  int writeCalls = 0;
  bool throwOnRead = false;
  bool throwOnWrite = false;

  @override
  Future<String?> read(String key) async {
    if (throwOnRead) {
      throw const EncryptedStorageException(
        EncryptedStorageErrorCode.keyStorageFailure,
        'Unable to read protected key from platform secure storage.',
      );
    }
    return values[key];
  }

  @override
  Future<void> write(String key, String value) async {
    if (throwOnWrite) {
      throw const EncryptedStorageException(
        EncryptedStorageErrorCode.keyStorageFailure,
        'Unable to write protected key to platform secure storage.',
      );
    }
    writeCalls++;
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }
}

void main() {
  group('DatabaseKeyManager', () {
    test('generates unique 256-bit (64 hex char) keys', () {
      final store = _InMemoryKeyStore();
      final manager = DatabaseKeyManager(keyStore: store);

      final k1 = manager.generateKeyHex();
      final k2 = manager.generateKeyHex();

      expect(k1.length, 64);
      expect(k2.length, 64);
      expect(k1, isNot(equals(k2)));
      expect(RegExp(r'^[0-9a-f]{64}$').hasMatch(k1), isTrue);
    });

    test('validates keys strictly without leaking invalid values', () {
      const secretLike = 'not-a-valid-secret-key-value-12345';

      expect(
        () => DatabaseKeyManager.validateKeyHex(null),
        throwsA(
          isA<EncryptedStorageException>().having(
            (e) => e.code,
            'code',
            EncryptedStorageErrorCode.missingKey,
          ),
        ),
      );

      expect(
        () => DatabaseKeyManager.validateKeyHex(secretLike),
        throwsA(
          isA<EncryptedStorageException>()
              .having(
                (e) => e.code,
                'code',
                EncryptedStorageErrorCode.invalidKey,
              )
              .having(
                (e) => e.toString(),
                'toString',
                isNot(contains(secretLike)),
              ),
        ),
      );
    });

    test('creates and persists key when database does not exist', () async {
      final store = _InMemoryKeyStore();
      final manager = DatabaseKeyManager(keyStore: store);

      final first = await manager.getOrCreateKey(databaseExists: false);
      final second = await manager.getOrCreateKey(databaseExists: true);

      expect(first, equals(second));
      expect(store.writeCalls, 1);
      expect(store.values[DatabaseKeyManager.defaultStorageKey], first);
    });

    test(
      'fails closed when existing database has missing key (never overwrites)',
      () async {
        final store = _InMemoryKeyStore();
        final manager = DatabaseKeyManager(keyStore: store);

        await expectLater(
          () => manager.getOrCreateKey(databaseExists: true),
          throwsA(
            isA<EncryptedStorageException>().having(
              (e) => e.code,
              'code',
              EncryptedStorageErrorCode.missingKey,
            ),
          ),
        );
        expect(store.writeCalls, 0);
        expect(store.values, isEmpty);
      },
    );

    test('propagates key storage failures cleanly', () async {
      final store = _InMemoryKeyStore()..throwOnRead = true;
      final manager = DatabaseKeyManager(keyStore: store);

      await expectLater(
        () => manager.readExistingKey(),
        throwsA(
          isA<EncryptedStorageException>().having(
            (e) => e.code,
            'code',
            EncryptedStorageErrorCode.keyStorageFailure,
          ),
        ),
      );
    });
  });

  group('EncryptedProbeDatabase input validation', () {
    test(
      'rejects empty path, missing key, and invalid key before I/O',
      () async {
        final validKey = 'a' * 64;
        await expectLater(
          () => EncryptedProbeDatabase.open(file: File(''), keyHex: validKey),
          throwsA(
            isA<EncryptedStorageException>().having(
              (e) => e.code,
              'code',
              EncryptedStorageErrorCode.invalidDatabasePath,
            ),
          ),
        );

        final dummyFile = File('${Directory.systemTemp.path}/valufi_unused.db');
        await expectLater(
          () => EncryptedProbeDatabase.open(file: dummyFile, keyHex: null),
          throwsA(
            isA<EncryptedStorageException>().having(
              (e) => e.code,
              'code',
              EncryptedStorageErrorCode.missingKey,
            ),
          ),
        );
        await expectLater(
          () => EncryptedProbeDatabase.open(file: dummyFile, keyHex: 'badkey'),
          throwsA(
            isA<EncryptedStorageException>().having(
              (e) => e.code,
              'code',
              EncryptedStorageErrorCode.invalidKey,
            ),
          ),
        );
      },
    );
  });
}
