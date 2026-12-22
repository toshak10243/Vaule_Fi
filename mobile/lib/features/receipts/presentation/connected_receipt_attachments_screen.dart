import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdfrx/pdfrx.dart';

import '../data/native_receipt_picker.dart';
import '../data/receipt_providers.dart';
import '../domain/receipt_models.dart';
import 'receipt_attachments_screen.dart';

/// Production-wired receipt attachments screen backed by [ReceiptService],
/// [NativeReceiptPicker], and encrypted SQLCipher/AEAD storage.
/// Never writes decrypted bytes to disk.
class ConnectedReceiptAttachmentsScreen extends ConsumerStatefulWidget {
  const ConnectedReceiptAttachmentsScreen({
    required this.userId,
    required this.transactionId,
    super.key,
  });

  final String userId;
  final String transactionId;

  @override
  ConsumerState<ConnectedReceiptAttachmentsScreen> createState() =>
      _ConnectedReceiptAttachmentsScreenState();
}

class _ConnectedReceiptAttachmentsScreenState
    extends ConsumerState<ConnectedReceiptAttachmentsScreen> {
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref
          .read(receiptServiceProvider)
          .recoverPendingCleanup(userId: widget.userId)
          .catchError((_) => 0);
    });
  }

  Future<void> _handleAddReceipt() async {
    final keyHex = ref.read(receiptKeyHexProvider);
    if (keyHex == null || keyHex.isEmpty) {
      _showMessage('Encrypted receipt storage key is unavailable.');
      return;
    }
    setState(() => _busy = true);
    try {
      final picked = await NativeReceiptPicker.pickReceipt();
      if (picked == null) return;
      await ref
          .read(receiptServiceProvider)
          .attachReceipt(
            keyHex: keyHex,
            userId: widget.userId,
            transactionId: widget.transactionId,
            rawFileName: picked.fileName,
            bytes: picked.bytes,
          );
      if (mounted) {
        setState(() {});
        _showMessage('Receipt encrypted and saved.');
      }
    } on ReceiptValidationException catch (e) {
      if (mounted) _showMessage(e.message);
    } catch (_) {
      if (mounted) _showMessage('Unable to attach receipt.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _handlePreviewReceipt(ReceiptAttachment attachment) async {
    final keyHex = ref.read(receiptKeyHexProvider);
    if (keyHex == null || keyHex.isEmpty) {
      _showMessage('Encrypted receipt storage key is unavailable.');
      return;
    }
    setState(() => _busy = true);
    try {
      final bytes = await ref
          .read(receiptServiceProvider)
          .readAuthorizedReceipt(
            keyHex: keyHex,
            userId: widget.userId,
            transactionId: widget.transactionId,
            attachmentId: attachment.id,
          );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(attachment.displayName),
          content: attachment.mimeType == 'application/pdf'
              ? SizedBox(
                  width: 360,
                  height: 480,
                  child: PdfViewer.data(
                    bytes,
                    sourceName: attachment.displayName,
                  ),
                )
              : SingleChildScrollView(
                  child: Image.memory(bytes, fit: BoxFit.contain),
                ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    } on ReceiptValidationException catch (e) {
      if (mounted) _showMessage(e.message);
    } catch (_) {
      if (mounted) _showMessage('Unable to decrypt receipt preview.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _handleDeleteReceipt(ReceiptAttachment attachment) async {
    setState(() => _busy = true);
    try {
      await ref
          .read(receiptServiceProvider)
          .deleteAttachment(userId: widget.userId, attachmentId: attachment.id);
      if (mounted) {
        setState(() {});
        _showMessage('Receipt deleted.');
      }
    } catch (_) {
      if (mounted) _showMessage('Unable to delete receipt.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final attachments = ref
        .watch(receiptRepositoryProvider)
        .listForTransaction(widget.userId, widget.transactionId);

    return Stack(
      children: [
        ReceiptAttachmentsScreen(
          transactionId: widget.transactionId,
          attachments: attachments,
          onAddReceipt: _handleAddReceipt,
          onPreviewReceipt: _handlePreviewReceipt,
          onDeleteReceipt: _handleDeleteReceipt,
        ),
        if (_busy)
          const ColoredBox(
            color: Color(0x55000000),
            child: Center(child: CircularProgressIndicator()),
          ),
      ],
    );
  }
}
