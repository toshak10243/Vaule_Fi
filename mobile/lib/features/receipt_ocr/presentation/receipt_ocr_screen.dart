import 'package:flutter/material.dart';

import '../../../core/finance/currency.dart';
import '../../../core/finance/money.dart';
import '../domain/receipt_ocr_models.dart';

/// Local-first Receipt OCR & Smart Capture screen.
///
/// Extracts fields on-device from pasted or captured OCR text, lets the user
/// review/edit every field with confidence indicators, and requires explicit
/// confirmation before creating a transaction draft.
class ReceiptOcrScreen extends StatefulWidget {
  const ReceiptOcrScreen({
    super.key,
    required this.userId,
    this.service,
    this.onConfirmTransaction,
  });

  final String userId;
  final LocalReceiptOcrService? service;
  final Future<void> Function(ConfirmedReceiptDraft draft)?
  onConfirmTransaction;

  @override
  State<ReceiptOcrScreen> createState() => _ReceiptOcrScreenState();
}

class _ReceiptOcrScreenState extends State<ReceiptOcrScreen> {
  static const List<String> _categories = [
    'Food & Dining',
    'Groceries',
    'Transport',
    'Health & Pharmacy',
    'Utilities',
    'Shopping',
    'Other',
  ];

  late final LocalReceiptOcrService _service;
  final TextEditingController _rawTextController = TextEditingController();
  final TextEditingController _merchantController = TextEditingController();
  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _dateController = TextEditingController();

  String _selectedCategory = 'Other';
  ReceiptOcrResult? _result;
  String? _errorMessage;
  String? _statusMessage;
  bool _isScanning = false;
  bool _isSubmitting = false;
  bool _submitted = false;
  late String _submissionKey;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? LocalReceiptOcrService();
    _submissionKey = _nextSubmissionKey();
  }

  @override
  void dispose() {
    _rawTextController.dispose();
    _merchantController.dispose();
    _amountController.dispose();
    _dateController.dispose();
    super.dispose();
  }

  String _nextSubmissionKey() =>
      '${widget.userId}-${DateTime.now().toUtc().microsecondsSinceEpoch}';

  Future<void> _runExtraction() async {
    setState(() {
      _isScanning = true;
      _errorMessage = null;
      _statusMessage = null;
      _submitted = false;
    });

    try {
      final result = await _service.scanText(_rawTextController.text);
      if (!mounted) return;
      setState(() {
        _result = result;
        _submissionKey = _nextSubmissionKey();
        _merchantController.text = result.merchant.value ?? '';
        _amountController.text = result.totalAmount.value != null
            ? result.totalAmount.value!.toDecimalString()
            : '';
        _dateController.text = result.date.value != null
            ? _formatIsoDate(result.date.value!)
            : '';
        _selectedCategory = _categories.contains(result.suggestedCategory.value)
            ? result.suggestedCategory.value
            : 'Other';
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _errorMessage = err.toString();
      });
    } finally {
      if (mounted) {
        setState(() {
          _isScanning = false;
        });
      }
    }
  }

  Future<void> _confirmAndCreate() async {
    if (_isSubmitting) return;

    setState(() {
      _errorMessage = null;
      _statusMessage = null;
    });

    final merchant = _merchantController.text.trim();
    if (merchant.isEmpty) {
      setState(
        () => _errorMessage = 'Enter a merchant name before confirming.',
      );
      return;
    }

    final parsedDate = _parseIsoDate(_dateController.text.trim());
    if (parsedDate == null) {
      setState(() => _errorMessage = 'Enter a valid date (YYYY-MM-DD).');
      return;
    }

    Money amount;
    try {
      amount = Money.parse(
        _amountController.text.replaceAll(',', '').trim(),
        currency: Currency.inr,
      );
      if (!amount.isPositive) {
        setState(() => _errorMessage = 'Amount must be greater than zero.');
        return;
      }
    } catch (_) {
      setState(() => _errorMessage = 'Enter a valid INR amount (e.g. 425.50).');
      return;
    }

    final draft = ConfirmedReceiptDraft(
      submissionKey: _submissionKey,
      merchant: merchant,
      date: parsedDate,
      totalAmount: amount,
      category: _selectedCategory,
      rawText: _result?.rawText ?? _rawTextController.text.trim(),
    );

    setState(() => _isSubmitting = true);
    try {
      await _service.confirmDraft(
        draft: draft,
        onCommit: widget.onConfirmTransaction ?? (_) async {},
      );
      if (!mounted) return;
      setState(() {
        _submitted = true;
        _statusMessage =
            'Receipt confirmed locally for $merchant (INR ${amount.toDecimalString()}).';
      });
    } on ReceiptOcrException catch (err) {
      if (!mounted) return;
      setState(() => _errorMessage = err.message);
    } catch (err) {
      if (!mounted) return;
      setState(() => _errorMessage = 'Failed to confirm receipt: $err');
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  void _cancel() {
    setState(() {
      _rawTextController.clear();
      _merchantController.clear();
      _amountController.clear();
      _dateController.clear();
      _selectedCategory = 'Other';
      _result = null;
      _errorMessage = null;
      _statusMessage = null;
      _submitted = false;
      _submissionKey = _nextSubmissionKey();
    });
  }

  String _formatIsoDate(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  DateTime? _parseIsoDate(String input) {
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(input);
    if (match == null) return null;
    final y = int.parse(match.group(1)!);
    final m = int.parse(match.group(2)!);
    final d = int.parse(match.group(3)!);
    final candidate = DateTime.utc(y, m, d);
    if (candidate.year != y || candidate.month != m || candidate.day != d) {
      return null;
    }
    return candidate;
  }

  Widget _confidenceChip(int confidence) {
    final Color color = confidence >= 80
        ? Colors.green
        : confidence >= 55
        ? Colors.orange
        : Colors.grey;
    return Chip(
      label: Text('$confidence% confidence'),
      visualDensity: VisualDensity.compact,
      side: BorderSide(color: color),
      labelStyle: TextStyle(color: color, fontSize: 12),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final result = _result;

    return Scaffold(
      appBar: AppBar(title: const Text('Receipt OCR & Smart Capture')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Local-first capture. Images and text stay on-device and no transaction is created until you confirm.',
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              TextField(
                key: const Key('receipt_ocr_raw_text'),
                controller: _rawTextController,
                maxLines: 5,
                decoration: const InputDecoration(
                  labelText: 'Receipt OCR Text',
                  hintText: 'Paste extracted receipt text to parse locally',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      key: const Key('receipt_ocr_extract_btn'),
                      onPressed: _isScanning ? null : _runExtraction,
                      icon: const Icon(Icons.document_scanner_outlined),
                      label: Text(
                        _isScanning ? 'Parsing...' : 'Extract Fields',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    key: const Key('receipt_ocr_cancel_btn'),
                    onPressed: _cancel,
                    child: const Text('Cancel'),
                  ),
                ],
              ),
              if (_errorMessage != null) ...[
                const SizedBox(height: 12),
                Text(
                  _errorMessage!,
                  key: const Key('receipt_ocr_error'),
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ],
              if (_statusMessage != null) ...[
                const SizedBox(height: 12),
                Text(
                  _statusMessage!,
                  key: const Key('receipt_ocr_status'),
                  style: TextStyle(color: theme.colorScheme.primary),
                ),
              ],
              if (result != null) ...[
                const SizedBox(height: 20),
                if (result.warnings.isNotEmpty) ...[
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: result.warnings
                            .map((w) => Text('• $w'))
                            .toList(growable: false),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                Row(
                  children: [
                    Text('Merchant', style: theme.textTheme.titleSmall),
                    const Spacer(),
                    _confidenceChip(result.merchant.confidence),
                  ],
                ),
                const SizedBox(height: 4),
                TextField(
                  key: const Key('receipt_ocr_merchant_field'),
                  controller: _merchantController,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    hintText: 'Merchant name',
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Text('Total (INR)', style: theme.textTheme.titleSmall),
                    const Spacer(),
                    _confidenceChip(result.totalAmount.confidence),
                  ],
                ),
                const SizedBox(height: 4),
                TextField(
                  key: const Key('receipt_ocr_amount_field'),
                  controller: _amountController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    hintText: '0.00',
                    prefixText: '₹ ',
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Text(
                      'Date (YYYY-MM-DD)',
                      style: theme.textTheme.titleSmall,
                    ),
                    const Spacer(),
                    _confidenceChip(result.date.confidence),
                  ],
                ),
                const SizedBox(height: 4),
                TextField(
                  key: const Key('receipt_ocr_date_field'),
                  controller: _dateController,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    hintText: '2026-12-25',
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Text('Category', style: theme.textTheme.titleSmall),
                    const Spacer(),
                    _confidenceChip(result.suggestedCategory.confidence),
                  ],
                ),
                const SizedBox(height: 4),
                DropdownButtonFormField<String>(
                  key: const Key('receipt_ocr_category_field'),
                  initialValue: _selectedCategory,
                  items: _categories
                      .map(
                        (cat) => DropdownMenuItem(value: cat, child: Text(cat)),
                      )
                      .toList(growable: false),
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => _selectedCategory = value);
                    }
                  },
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  key: const Key('receipt_ocr_confirm_btn'),
                  onPressed: (_isSubmitting || _submitted)
                      ? null
                      : _confirmAndCreate,
                  icon: const Icon(Icons.check_circle_outline),
                  label: Text(
                    _submitted
                        ? 'Confirmed'
                        : _isSubmitting
                        ? 'Confirming...'
                        : 'Confirm & Create Transaction',
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
