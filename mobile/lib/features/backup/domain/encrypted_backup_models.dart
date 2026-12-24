import 'dart:typed_data';

class BackupManifest {
  const BackupManifest({
    required this.formatVersion,
    required this.schemaVersion,
    required this.createdAtUtcIso,
    required this.userId,
    required this.sha256Hex,
    required this.includedFiles,
  });

  final int formatVersion;
  final int schemaVersion;
  final String createdAtUtcIso;
  final String userId;
  final String sha256Hex;
  final List<String> includedFiles;

  bool isCompatibleWith({required int currentSchemaVersion}) =>
      formatVersion == 1 && schemaVersion <= currentSchemaVersion;
}

/// Abstract cloud transport so live Google Drive OAuth can be swapped in
/// without coupling encryption or restore verification to any SDK.
abstract class BackupCloudTransport {
  Future<String> uploadEncryptedArchive({
    required String archiveName,
    required Uint8List ciphertext,
    required BackupManifest manifest,
  });

  Future<Uint8List> downloadEncryptedArchive(String remoteId);
}

class InMemoryBackupTransport implements BackupCloudTransport {
  final Map<String, Uint8List> _store = {};
  final Map<String, BackupManifest> manifests = {};

  @override
  Future<String> uploadEncryptedArchive({
    required String archiveName,
    required Uint8List ciphertext,
    required BackupManifest manifest,
  }) async {
    final id = 'bk-${_store.length + 1}';
    _store[id] = Uint8List.fromList(ciphertext);
    manifests[id] = manifest;
    return id;
  }

  @override
  Future<Uint8List> downloadEncryptedArchive(String remoteId) async {
    final data = _store[remoteId];
    if (data == null) throw StateError('Backup not found: $remoteId');
    return Uint8List.fromList(data);
  }
}
