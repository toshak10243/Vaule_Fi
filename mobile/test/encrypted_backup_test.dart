import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/features/backup/data/encrypted_backup_engine.dart';
import 'package:valufi_app/features/backup/domain/encrypted_backup_models.dart';

void main() {
  test(
    'BackupManifest checks schema compatibility and InMemoryBackupTransport round-trips ciphertext',
    () async {
      final manifest = BackupManifest(
        formatVersion: 1,
        schemaVersion: 2,
        createdAtUtcIso: '2026-12-24T10:00:00Z',
        userId: 'u1',
        sha256Hex: 'abc123',
        includedFiles: const ['finance.db', 'targets.db'],
      );
      expect(manifest.isCompatibleWith(currentSchemaVersion: 2), isTrue);
      expect(manifest.isCompatibleWith(currentSchemaVersion: 1), isFalse);

      final transport = InMemoryBackupTransport();
      final bytes = Uint8List.fromList([1, 2, 3, 4, 5]);
      final id = await transport.uploadEncryptedArchive(
        archiveName: 'valufi_backup.enc',
        ciphertext: bytes,
        manifest: manifest,
      );
      final downloaded = await transport.downloadEncryptedArchive(id);
      expect(downloaded, bytes);
    },
  );

  test(
    'EncryptedBackupEngine encrypts with AES-256-GCM and rejects wrong key, tampering, and foreign user AAD',
    () async {
      final engine = EncryptedBackupEngine();
      const key1 =
          '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';
      const key2 =
          'fedcba9876543210fedcba9876543210fedcba9876543210fedcba9876543210';
      final plaintext = Uint8List.fromList(utf8.encode('valufi-snapshot-v1'));

      final envelope = await engine.encrypt(
        keyHex: key1,
        userId: 'u1',
        schemaVersion: 1,
        plaintext: plaintext,
      );
      expect(envelope, isNot(plaintext));

      final decrypted = await engine.decrypt(
        keyHex: key1,
        userId: 'u1',
        schemaVersion: 1,
        envelope: envelope,
      );
      expect(decrypted, plaintext);

      // Wrong key must fail authentication.
      await expectLater(
        engine.decrypt(
          keyHex: key2,
          userId: 'u1',
          schemaVersion: 1,
          envelope: envelope,
        ),
        throwsA(isA<BackupCryptoException>()),
      );

      // Foreign user AAD must fail authentication.
      await expectLater(
        engine.decrypt(
          keyHex: key1,
          userId: 'u2',
          schemaVersion: 1,
          envelope: envelope,
        ),
        throwsA(isA<BackupCryptoException>()),
      );

      // Tampered ciphertext byte must fail authentication.
      final tampered = Uint8List.fromList(envelope);
      tampered[tampered.length - 1] ^= 0xFF;
      await expectLater(
        engine.decrypt(
          keyHex: key1,
          userId: 'u1',
          schemaVersion: 1,
          envelope: tampered,
        ),
        throwsA(isA<BackupCryptoException>()),
      );
    },
  );
}
