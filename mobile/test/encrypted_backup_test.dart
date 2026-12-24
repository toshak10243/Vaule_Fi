import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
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
}
