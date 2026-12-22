import 'package:flutter/material.dart';

import '../domain/receipt_models.dart';

/// Functional transaction-scoped receipt attachments screen.
/// Supports listing, previewing, adding, and deleting attachments with confirmation.
class ReceiptAttachmentsScreen extends StatelessWidget {
  const ReceiptAttachmentsScreen({
    required this.transactionId,
    required this.attachments,
    required this.onAddReceipt,
    required this.onPreviewReceipt,
    required this.onDeleteReceipt,
    super.key,
  });

  final String transactionId;
  final List<ReceiptAttachment> attachments;
  final VoidCallback onAddReceipt;
  final ValueChanged<ReceiptAttachment> onPreviewReceipt;
  final ValueChanged<ReceiptAttachment> onDeleteReceipt;

  Future<void> _confirmDelete(
    BuildContext context,
    ReceiptAttachment attachment,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Receipt'),
        content: Text('Remove "${attachment.displayName}" permanently?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      onDeleteReceipt(attachment);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Receipt Attachments')),
      floatingActionButton: FloatingActionButton.extended(
        tooltip: 'Add receipt',
        onPressed: onAddReceipt,
        icon: const Icon(Icons.attach_file),
        label: const Text('Add Receipt'),
      ),
      body: attachments.isEmpty
          ? const Center(child: Text('No receipts attached yet.'))
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: attachments.length,
              itemBuilder: (context, index) {
                final att = attachments[index];
                return ListTile(
                  leading: Icon(
                    att.mimeType == 'application/pdf'
                        ? Icons.picture_as_pdf_outlined
                        : Icons.image_outlined,
                  ),
                  title: Text(att.displayName),
                  subtitle: Text('${att.mimeType} · ${att.sizeBytes} bytes'),
                  onTap: () => onPreviewReceipt(att),
                  trailing: IconButton(
                    tooltip: 'Delete receipt',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => _confirmDelete(context, att),
                  ),
                );
              },
            ),
    );
  }
}
