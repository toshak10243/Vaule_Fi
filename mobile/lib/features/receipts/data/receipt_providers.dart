import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../security/presentation/app_lock_controller.dart';
import '../../transactions/presentation/finance_providers.dart';
import '../domain/receipt_models.dart';
import 'encrypted_receipt_blob_store.dart';
import 'receipt_repository.dart';
import 'receipt_service.dart';

/// Canonical provider for receipt attachment metadata persistence.
/// Overridden in `main.dart` with `EncryptedReceiptStore`.
final receiptRepositoryProvider = Provider<ReceiptRepository>(
  (ref) => InMemoryReceiptRepository(),
);

/// Canonical provider for the AES-256-GCM encrypted receipt blob store.
/// Overridden in `main.dart` with the app-documents blob directory.
final receiptBlobStoreProvider = Provider<EncryptedReceiptBlobStore>(
  (ref) => EncryptedReceiptBlobStore(directory: Directory.systemTemp),
);

/// Active encryption key hex for receipt blob encryption/decryption.
/// Overridden in `main.dart` with the key managed by `DatabaseKeyManager`.
final receiptKeyHexProvider = Provider<String?>((ref) => null);

/// Unified receipt application service bound to the canonical finance repo.
/// Fails closed while the app is locked.
final receiptServiceProvider = Provider<ReceiptService>((ref) {
  final guard = ref.read(lockedAccessGuardProvider);
  guard.requireUnlocked();
  return ReceiptService(
    financeRepo: ref.watch(financeRepositoryProvider),
    receiptRepo: ref.watch(receiptRepositoryProvider),
    blobStore: ref.watch(receiptBlobStoreProvider),
    guard: guard,
  );
});

/// Returns attachments for a transaction scoped strictly to [userId].
List<ReceiptAttachment> listTransactionReceipts({
  required WidgetRef ref,
  required String userId,
  required String transactionId,
}) {
  ref.read(lockedAccessGuardProvider).requireUnlocked();
  return ref
      .watch(receiptRepositoryProvider)
      .listForTransaction(userId, transactionId);
}
