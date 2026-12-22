import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

import '../domain/receipt_models.dart';

/// Concrete native file picker for PDF, PNG, and JPEG receipts.
/// Enforces the 10 MiB limit and returns `null` safely on user cancellation.
class NativeReceiptPicker {
  static Future<({String fileName, Uint8List bytes})?> pickReceipt() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'png', 'jpg', 'jpeg'],
    );
    if (files.isEmpty) {
      return null;
    }
    final picked = files.single;
    final size = picked.lengthSync() ?? await picked.length();
    if (size != null && size > ReceiptValidation.maxFileSizeBytes) {
      throw const ReceiptValidationException(
        'FILE_TOO_LARGE',
        'Receipt file exceeds the 10 MiB limit.',
      );
    }
    final bytes = await picked.readAsBytes();
    if (bytes.isEmpty) {
      throw const ReceiptValidationException(
        'EMPTY_FILE',
        'Unable to read selected receipt file bytes.',
      );
    }
    if (bytes.length > ReceiptValidation.maxFileSizeBytes) {
      throw const ReceiptValidationException(
        'FILE_TOO_LARGE',
        'Receipt file exceeds the 10 MiB limit.',
      );
    }
    return (fileName: picked.name, bytes: bytes);
  }
}
