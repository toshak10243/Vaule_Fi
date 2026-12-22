import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

/// Platform adapter for user-initiated saving or sharing of generated PDFs.
/// Keeps PDF generation decoupled from platform channels for unit testing.
abstract interface class PdfExportAdapter {
  Future<bool> exportPdf({
    required String suggestedFileName,
    required Uint8List bytes,
  });
}

/// Concrete production adapter backed by `share_plus` using in-memory `XFile`.
/// Never writes persistent plaintext PDF copies into ValuFi app storage.
/// Note: returning `true` indicates the share sheet was completed/dismissed
/// successfully; it does not guarantee the recipient persisted the file.
class SharePlusPdfExportAdapter implements PdfExportAdapter {
  const SharePlusPdfExportAdapter();

  @override
  Future<bool> exportPdf({
    required String suggestedFileName,
    required Uint8List bytes,
  }) async {
    final result = await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(
            bytes,
            mimeType: 'application/pdf',
            name: suggestedFileName,
          ),
        ],
        subject: suggestedFileName,
      ),
    );
    return result.status == ShareResultStatus.success;
  }
}

final pdfExportAdapterProvider = Provider<PdfExportAdapter>(
  (ref) => const SharePlusPdfExportAdapter(),
);
