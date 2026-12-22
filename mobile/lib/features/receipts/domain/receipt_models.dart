import 'dart:typed_data';

class ReceiptValidationException implements Exception {
  const ReceiptValidationException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => 'ReceiptValidationException($code): $message';
}

class ReceiptAttachment {
  const ReceiptAttachment({
    required this.id,
    required this.userId,
    required this.transactionId,
    required this.displayName,
    required this.mimeType,
    required this.sizeBytes,
    required this.createdAtUtc,
    required this.storageRef,
  });

  final String id;
  final String userId;
  final String transactionId;
  final String displayName;
  final String mimeType;
  final int sizeBytes;
  final DateTime createdAtUtc;
  final String storageRef;
}

/// Validates receipt file content using magic bytes (never extension alone),
/// enforces size bounds, and strips path traversal sequences from display names.
abstract final class ReceiptValidation {
  static const int maxFileSizeBytes = 10 * 1024 * 1024; // 10 MiB

  static String sanitizeDisplayName(String raw) {
    if (raw.contains('..')) {
      throw const ReceiptValidationException(
        'INVALID_FILENAME',
        'Invalid or unsafe receipt filename.',
      );
    }
    final cleaned = raw.replaceAll('\\', '/').split('/').last.trim();
    if (cleaned.isEmpty || cleaned == '.') {
      throw const ReceiptValidationException(
        'INVALID_FILENAME',
        'Invalid or unsafe receipt filename.',
      );
    }
    return cleaned;
  }

  /// Detects supported MIME type strictly from file header magic bytes.
  static String detectAndValidateMimeType(Uint8List bytes) {
    if (bytes.isEmpty) {
      throw const ReceiptValidationException(
        'EMPTY_FILE',
        'Receipt file must not be empty.',
      );
    }
    if (bytes.length > maxFileSizeBytes) {
      throw const ReceiptValidationException(
        'FILE_TOO_LARGE',
        'Receipt file exceeds the 10 MiB limit.',
      );
    }
    // PDF: %PDF (0x25 0x50 0x44 0x46)
    if (bytes.length >= 4 &&
        bytes[0] == 0x25 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x44 &&
        bytes[3] == 0x46) {
      return 'application/pdf';
    }
    // PNG: 89 50 4E 47
    if (bytes.length >= 4 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return 'image/png';
    }
    // JPEG: FF D8 FF
    if (bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF) {
      return 'image/jpeg';
    }
    throw const ReceiptValidationException(
      'UNSUPPORTED_TYPE',
      'Only PDF, PNG, and JPEG receipt files are supported.',
    );
  }
}
