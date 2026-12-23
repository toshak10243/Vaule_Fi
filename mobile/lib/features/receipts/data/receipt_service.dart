import 'dart:typed_data';

import '../../security/data/locked_access_guard.dart';
import '../../transactions/data/finance_repository.dart';
import '../domain/receipt_models.dart';
import 'encrypted_receipt_blob_store.dart';
import 'receipt_repository.dart';

/// Unified receipt application service coordinating canonical transaction
/// ownership validation, AES-256-GCM blob encryption, and SQLCipher metadata.
class ReceiptService {
  ReceiptService({
    required FinanceRepository financeRepo,
    required ReceiptRepository receiptRepo,
    required EncryptedReceiptBlobStore blobStore,
    LockedAccessGuard? guard,
  }) : _financeRepo = financeRepo,
       _receiptRepo = receiptRepo,
       _blobStore = blobStore,
       _guard = guard;

  final FinanceRepository _financeRepo;
  final ReceiptRepository _receiptRepo;
  final EncryptedReceiptBlobStore _blobStore;
  final LockedAccessGuard? _guard;

  Future<ReceiptAttachment> attachReceipt({
    required String keyHex,
    required String userId,
    required String transactionId,
    required String rawFileName,
    required Uint8List bytes,
  }) async {
    _guard?.requireUnlocked();
    // 1. Verify transaction exists and belongs to the authenticated user.
    final ownsTx = _financeRepo
        .listTransactions(userId)
        .any((tx) => tx.id == transactionId);
    if (!ownsTx) {
      throw const ReceiptValidationException(
        'TRANSACTION_NOT_FOUND',
        'Transaction does not exist for the authenticated user.',
      );
    }

    // 2. Validate display filename and magic-byte MIME type + size limit.
    final displayName = ReceiptValidation.sanitizeDisplayName(rawFileName);
    final mimeType = ReceiptValidation.detectAndValidateMimeType(bytes);
    final id = 'rcpt-${DateTime.now().microsecondsSinceEpoch}';

    // 3. Encrypt and persist blob first; compensate on metadata failure.
    final storageRef = await _blobStore.writeEncrypted(
      keyHex: keyHex,
      userId: userId,
      transactionId: transactionId,
      attachmentId: id,
      plaintext: bytes,
    );
    final attachment = ReceiptAttachment(
      id: id,
      userId: userId,
      transactionId: transactionId,
      displayName: displayName,
      mimeType: mimeType,
      sizeBytes: bytes.length,
      createdAtUtc: DateTime.now().toUtc(),
      storageRef: storageRef,
    );
    try {
      _receiptRepo.saveAttachment(attachment);
      return attachment;
    } catch (_) {
      await _blobStore.deleteBlob(id);
      rethrow;
    }
  }

  Future<Uint8List> readAuthorizedReceipt({
    required String keyHex,
    required String userId,
    required String transactionId,
    required String attachmentId,
  }) {
    _guard?.requireUnlocked();
    final owned = _receiptRepo
        .listForTransaction(userId, transactionId)
        .any((a) => a.id == attachmentId);
    if (!owned) {
      throw const ReceiptValidationException(
        'NOT_FOUND',
        'Attachment not found for the authenticated user.',
      );
    }
    return _blobStore.readDecrypted(
      keyHex: keyHex,
      userId: userId,
      transactionId: transactionId,
      attachmentId: attachmentId,
    );
  }

  /// Durable, idempotent attachment deletion:
  /// 1. Persist cleanup tombstone in SQLCipher before destructive filesystem IO.
  /// 2. Remove attachment metadata row (scoped to [userId]).
  /// 3. Delete encrypted blob file (already-missing blob is treated as success).
  /// 4. Clear cleanup tombstone once blob deletion completes.
  Future<void> deleteAttachment({
    required String userId,
    required String attachmentId,
  }) async {
    _guard?.requireUnlocked();
    _receiptRepo.queuePendingBlobDelete(userId, attachmentId);
    _receiptRepo.deleteAttachment(userId, attachmentId);
    await _blobStore.deleteBlob(attachmentId);
    _receiptRepo.removePendingBlobDelete(userId, attachmentId);
  }

  /// Durable, idempotent cleanup for all attachments belonging to a transaction.
  Future<void> deleteForTransaction({
    required String userId,
    required String transactionId,
  }) async {
    _guard?.requireUnlocked();
    final existing = _receiptRepo.listForTransaction(userId, transactionId);
    for (final a in existing) {
      _receiptRepo.queuePendingBlobDelete(userId, a.id);
    }
    _receiptRepo.deleteForTransaction(userId, transactionId);
    for (final a in existing) {
      await _blobStore.deleteBlob(a.id);
      _receiptRepo.removePendingBlobDelete(userId, a.id);
    }
  }

  /// Resumes any pending blob-delete tombstones left behind by an interrupted
  /// deletion. Safe to call repeatedly and strictly scoped to [userId].
  Future<int> recoverPendingCleanup({required String userId}) async {
    _guard?.requireUnlocked();
    final pending = _receiptRepo.listPendingBlobDeletes(userId);
    for (final attachmentId in pending) {
      await _blobStore.deleteBlob(attachmentId);
      _receiptRepo.removePendingBlobDelete(userId, attachmentId);
    }
    return pending.length;
  }
}
