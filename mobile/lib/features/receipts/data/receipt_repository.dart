import '../domain/receipt_models.dart';

abstract class ReceiptRepository {
  void saveAttachment(ReceiptAttachment attachment);
  List<ReceiptAttachment> listForTransaction(
    String userId,
    String transactionId,
  );
  List<ReceiptAttachment> listForUser(String userId);
  void deleteAttachment(String userId, String attachmentId);
  void deleteForTransaction(String userId, String transactionId);

  /// Durable cleanup tombstone operations for crash-safe blob deletion.
  void queuePendingBlobDelete(String userId, String attachmentId);
  List<String> listPendingBlobDeletes(String userId);
  void removePendingBlobDelete(String userId, String attachmentId);
}

/// User-isolated receipt metadata repository.
class InMemoryReceiptRepository implements ReceiptRepository {
  final Map<String, ReceiptAttachment> _items = {};
  final Map<String, String> _pendingBlobDeletes = {};

  @override
  void saveAttachment(ReceiptAttachment attachment) {
    _items[attachment.id] = attachment;
  }

  @override
  List<ReceiptAttachment> listForTransaction(
    String userId,
    String transactionId,
  ) => _items.values
      .where((a) => a.userId == userId && a.transactionId == transactionId)
      .toList(growable: false);

  @override
  List<ReceiptAttachment> listForUser(String userId) =>
      _items.values.where((a) => a.userId == userId).toList(growable: false);

  @override
  void deleteAttachment(String userId, String attachmentId) {
    final existing = _items[attachmentId];
    if (existing != null && existing.userId == userId) {
      _items.remove(attachmentId);
    }
  }

  @override
  void deleteForTransaction(String userId, String transactionId) {
    _items.removeWhere(
      (_, a) => a.userId == userId && a.transactionId == transactionId,
    );
  }

  @override
  void queuePendingBlobDelete(String userId, String attachmentId) {
    _pendingBlobDeletes[attachmentId] = userId;
  }

  @override
  List<String> listPendingBlobDeletes(String userId) => _pendingBlobDeletes
      .entries
      .where((e) => e.value == userId)
      .map((e) => e.key)
      .toList(growable: false);

  @override
  void removePendingBlobDelete(String userId, String attachmentId) {
    if (_pendingBlobDeletes[attachmentId] == userId) {
      _pendingBlobDeletes.remove(attachmentId);
    }
  }
}
