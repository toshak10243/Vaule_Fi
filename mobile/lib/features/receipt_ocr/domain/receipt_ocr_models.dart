import 'package:flutter/foundation.dart';

import '../../../core/finance/currency.dart';
import '../../../core/finance/money.dart';
import '../../security/data/locked_access_guard.dart';

/// Represents a single field extracted from receipt OCR text with an integer
/// confidence basis in `0..100`.
@immutable
class OcrExtractedField<T> {
  const OcrExtractedField({
    required this.value,
    required this.confidence,
    required this.sourceText,
  }) : assert(
         confidence >= 0 && confidence <= 100,
         'confidence must be within 0..100 integer basis',
       );

  final T value;
  final int confidence;
  final String sourceText;

  bool get hasValue => value != null;
}

/// Structured, local-only OCR parse result for a receipt.
///
/// ValuFi never silently uploads receipt images and never auto-creates
/// transactions from this result without explicit user confirmation.
@immutable
class ReceiptOcrResult {
  const ReceiptOcrResult({
    required this.merchant,
    required this.date,
    required this.totalAmount,
    required this.suggestedCategory,
    required this.rawText,
    required this.warnings,
  });

  final OcrExtractedField<String?> merchant;
  final OcrExtractedField<DateTime?> date;
  final OcrExtractedField<Money?> totalAmount;
  final OcrExtractedField<String> suggestedCategory;
  final String rawText;
  final List<String> warnings;

  bool get isEmpty =>
      merchant.value == null && date.value == null && totalAmount.value == null;
}

/// User-confirmed receipt payload emitted only after explicit confirmation.
@immutable
class ConfirmedReceiptDraft {
  const ConfirmedReceiptDraft({
    required this.submissionKey,
    required this.merchant,
    required this.date,
    required this.totalAmount,
    required this.category,
    required this.rawText,
  });

  final String submissionKey;
  final String merchant;
  final DateTime date;
  final Money totalAmount;
  final String category;
  final String rawText;
}

/// Exception thrown by local OCR processing and submission guards.
class ReceiptOcrException implements Exception {
  const ReceiptOcrException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => 'ReceiptOcrException($code): $message';
}

/// Deterministic parser that converts raw OCR text into structured receipt
/// fields using exact integer `Money` paise (no floating-point arithmetic).
class DeterministicReceiptOcrParser {
  const DeterministicReceiptOcrParser();

  static final RegExp _totalLinePattern = RegExp(
    r'(?:grand\s+total|total\s+amount|net\s+total|total|amount\s+paid|paid|payable)\s*[:\-]?\s*(?:rs\.?|inr|₹)?\s*(\d{1,3}(?:,\d{2,3})*(?:\.\d{1,2})?|\d+(?:\.\d{1,2})?)',
    caseSensitive: false,
  );

  static final RegExp _currencyAmountPattern = RegExp(
    r'(?:₹|rs\.?|inr)\s*(\d{1,3}(?:,\d{2,3})*(?:\.\d{1,2})?|\d+(?:\.\d{1,2})?)',
    caseSensitive: false,
  );

  static final RegExp _isoDatePattern = RegExp(
    r'\b(\d{4})[-/](\d{1,2})[-/](\d{1,2})\b',
  );

  static final RegExp _dmyDatePattern = RegExp(
    r'\b(\d{1,2})[-/](\d{1,2})[-/](\d{2,4})\b',
  );

  static final RegExp _noiseLinePattern = RegExp(
    r'^(?:tax\s+invoice|invoice|receipt|gstin|phone|tel|mob|date|time|bill|order|thank\s+you)\b',
    caseSensitive: false,
  );

  static const Map<String, List<String>> _categoryKeywords = {
    'Food & Dining': [
      'cafe',
      'coffee',
      'restaurant',
      'swiggy',
      'zomato',
      'bakery',
      'pizza',
      'burger',
      'dining',
      'kitchen',
      'biryani',
    ],
    'Groceries': [
      'mart',
      'supermarket',
      'grocery',
      'groceries',
      'blinkit',
      'zepto',
      'bigbasket',
      'dmart',
      'fresh',
      'kirana',
    ],
    'Transport': [
      'uber',
      'ola',
      'rapido',
      'metro',
      'fuel',
      'petrol',
      'diesel',
      'shell',
      'parking',
      'toll',
      'rail',
    ],
    'Health & Pharmacy': [
      'pharmacy',
      'medical',
      'apollo',
      'clinic',
      'hospital',
      'medplus',
      '1mg',
      'health',
    ],
    'Utilities': [
      'electricity',
      'water',
      'broadband',
      'airtel',
      'jio',
      'vi ',
      'recharge',
      'gas',
      'billdesk',
    ],
    'Shopping': [
      'amazon',
      'flipkart',
      'myntra',
      'ajio',
      'store',
      'retail',
      'fashion',
      'electronics',
    ],
  };

  ReceiptOcrResult parse(String rawText) {
    final normalized = rawText.replaceAll('\r\n', '\n').trim();
    if (normalized.isEmpty) {
      return const ReceiptOcrResult(
        merchant: OcrExtractedField(value: null, confidence: 0, sourceText: ''),
        date: OcrExtractedField(value: null, confidence: 0, sourceText: ''),
        totalAmount: OcrExtractedField(
          value: null,
          confidence: 0,
          sourceText: '',
        ),
        suggestedCategory: OcrExtractedField(
          value: 'Other',
          confidence: 20,
          sourceText: '',
        ),
        rawText: '',
        warnings: ['Receipt text is empty. Enter details manually.'],
      );
    }

    final lines = normalized
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList(growable: false);

    final warnings = <String>[];
    final merchant = _extractMerchant(lines);
    if (merchant.value == null) {
      warnings.add('Could not reliably detect merchant name.');
    }

    final date = _extractDate(lines);
    if (date.value == null) {
      warnings.add('Could not detect a valid receipt date.');
    }

    final totalAmount = _extractTotalAmount(lines);
    if (totalAmount.value == null) {
      warnings.add('Could not detect a valid INR total amount.');
    }

    final suggestedCategory = _suggestCategory(normalized, merchant.value);

    return ReceiptOcrResult(
      merchant: merchant,
      date: date,
      totalAmount: totalAmount,
      suggestedCategory: suggestedCategory,
      rawText: normalized,
      warnings: List.unmodifiable(warnings),
    );
  }

  OcrExtractedField<String?> _extractMerchant(List<String> lines) {
    for (var i = 0; i < lines.length && i < 6; i++) {
      final line = lines[i];
      if (_noiseLinePattern.hasMatch(line)) continue;
      if (_isoDatePattern.hasMatch(line) || _dmyDatePattern.hasMatch(line)) {
        continue;
      }
      if (!RegExp(r'[A-Za-z]').hasMatch(line)) continue;
      if (line.length < 2) continue;

      final confidence = i == 0 ? 85 : 70;
      return OcrExtractedField(
        value: line,
        confidence: confidence,
        sourceText: line,
      );
    }
    return const OcrExtractedField(value: null, confidence: 0, sourceText: '');
  }

  OcrExtractedField<DateTime?> _extractDate(List<String> lines) {
    for (final line in lines) {
      final isoMatch = _isoDatePattern.firstMatch(line);
      if (isoMatch != null) {
        final year = int.tryParse(isoMatch.group(1)!);
        final month = int.tryParse(isoMatch.group(2)!);
        final day = int.tryParse(isoMatch.group(3)!);
        final parsed = _safeDate(year, month, day);
        if (parsed != null) {
          return OcrExtractedField(
            value: parsed,
            confidence: 92,
            sourceText: isoMatch.group(0)!,
          );
        }
      }

      final dmyMatch = _dmyDatePattern.firstMatch(line);
      if (dmyMatch != null) {
        final day = int.tryParse(dmyMatch.group(1)!);
        final month = int.tryParse(dmyMatch.group(2)!);
        var year = int.tryParse(dmyMatch.group(3)!);
        if (year != null && year < 100) {
          year += 2000;
        }
        final parsed = _safeDate(year, month, day);
        if (parsed != null) {
          return OcrExtractedField(
            value: parsed,
            confidence: 84,
            sourceText: dmyMatch.group(0)!,
          );
        }
      }
    }
    return const OcrExtractedField(value: null, confidence: 0, sourceText: '');
  }

  OcrExtractedField<Money?> _extractTotalAmount(List<String> lines) {
    OcrExtractedField<Money?>? bestTotal;
    for (final line in lines) {
      final match = _totalLinePattern.firstMatch(line);
      if (match == null) continue;
      final money = _parseInrToMoney(match.group(1)!);
      if (money == null || !money.isPositive) continue;

      final isGrand = line.toLowerCase().contains('grand total');
      final confidence = isGrand ? 95 : 88;
      if (bestTotal == null || confidence >= bestTotal.confidence) {
        bestTotal = OcrExtractedField(
          value: money,
          confidence: confidence,
          sourceText: line,
        );
      }
    }
    if (bestTotal != null) return bestTotal;

    // Fallback: largest currency-prefixed INR amount on the receipt.
    Money? largest;
    String source = '';
    for (final line in lines) {
      for (final match in _currencyAmountPattern.allMatches(line)) {
        final money = _parseInrToMoney(match.group(1)!);
        if (money == null || !money.isPositive) continue;
        if (largest == null || money > largest) {
          largest = money;
          source = line;
        }
      }
    }

    if (largest != null) {
      return OcrExtractedField(
        value: largest,
        confidence: 65,
        sourceText: source,
      );
    }

    return const OcrExtractedField(value: null, confidence: 0, sourceText: '');
  }

  OcrExtractedField<String> _suggestCategory(
    String rawText,
    String? merchantName,
  ) {
    final lowerMerchant = (merchantName ?? '').toLowerCase();
    final lowerText = rawText.toLowerCase();

    for (final entry in _categoryKeywords.entries) {
      for (final keyword in entry.value) {
        if (lowerMerchant.contains(keyword)) {
          return OcrExtractedField(
            value: entry.key,
            confidence: 82,
            sourceText: merchantName ?? keyword,
          );
        }
      }
    }

    for (final entry in _categoryKeywords.entries) {
      for (final keyword in entry.value) {
        if (lowerText.contains(keyword)) {
          return OcrExtractedField(
            value: entry.key,
            confidence: 60,
            sourceText: keyword,
          );
        }
      }
    }

    return const OcrExtractedField(
      value: 'Other',
      confidence: 35,
      sourceText: '',
    );
  }

  DateTime? _safeDate(int? year, int? month, int? day) {
    if (year == null || month == null || day == null) return null;
    if (year < 2000 || year > 2100) return null;
    if (month < 1 || month > 12) return null;
    if (day < 1 || day > 31) return null;
    final candidate = DateTime.utc(year, month, day);
    if (candidate.year != year ||
        candidate.month != month ||
        candidate.day != day) {
      return null;
    }
    return candidate;
  }

  Money? _parseInrToMoney(String rawAmount) {
    final cleaned = rawAmount.replaceAll(',', '').trim();
    if (cleaned.isEmpty) return null;
    try {
      return Money.parse(cleaned, currency: Currency.inr);
    } catch (_) {
      return null;
    }
  }
}

/// Abstract local OCR engine contract. Implementations must operate on-device.
abstract interface class OcrEngine {
  Future<ReceiptOcrResult> extractFromText(String rawText);
}

/// Default deterministic on-device OCR engine.
class DeterministicLocalOcrEngine implements OcrEngine {
  const DeterministicLocalOcrEngine({
    DeterministicReceiptOcrParser parser =
        const DeterministicReceiptOcrParser(),
  }) : _parser = parser;

  final DeterministicReceiptOcrParser _parser;

  @override
  Future<ReceiptOcrResult> extractFromText(String rawText) async {
    return _parser.parse(rawText);
  }
}

/// Local-first receipt OCR service with fail-closed [LockedAccessGuard]
/// enforcement and duplicate submission protection.
class LocalReceiptOcrService {
  LocalReceiptOcrService({
    OcrEngine engine = const DeterministicLocalOcrEngine(),
    LockedAccessGuard? accessGuard,
  }) : _engine = engine,
       _accessGuard = accessGuard;

  final OcrEngine _engine;
  final LockedAccessGuard? _accessGuard;
  final Set<String> _submittedKeys = <String>{};

  Future<ReceiptOcrResult> scanText(String rawText) async {
    _accessGuard?.requireUnlocked();
    return _engine.extractFromText(rawText);
  }

  /// Validates and records a user-confirmed draft while preventing duplicate
  /// submissions for the same [submissionKey].
  Future<ConfirmedReceiptDraft> confirmDraft({
    required ConfirmedReceiptDraft draft,
    required Future<void> Function(ConfirmedReceiptDraft draft) onCommit,
  }) async {
    _accessGuard?.requireUnlocked();

    final key = draft.submissionKey.trim();
    if (key.isEmpty) {
      throw const ReceiptOcrException(
        'INVALID_SUBMISSION_KEY',
        'Submission key must not be empty.',
      );
    }
    if (_submittedKeys.contains(key)) {
      throw const ReceiptOcrException(
        'DUPLICATE_SUBMISSION',
        'This receipt draft has already been submitted.',
      );
    }
    if (draft.merchant.trim().isEmpty) {
      throw const ReceiptOcrException(
        'INVALID_MERCHANT',
        'Merchant name is required before creating a transaction.',
      );
    }
    if (!draft.totalAmount.isPositive) {
      throw const ReceiptOcrException(
        'INVALID_AMOUNT',
        'Total amount must be greater than zero.',
      );
    }

    _submittedKeys.add(key);
    try {
      await onCommit(draft);
      return draft;
    } catch (_) {
      _submittedKeys.remove(key);
      rethrow;
    }
  }
}
