/// Strict, non-sensitive bank account reference and card metadata models.
/// Never stores full PAN, CVV/CVC, ATM/UPI PINs, OTPs, or banking passwords.
enum CardKind { debit, credit }

class VaultValidationException implements Exception {
  const VaultValidationException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => 'VaultValidationException($code): $message';
}

class VaultValidation {
  static final RegExp _last4 = RegExp(r'^\d{4}$');
  static final RegExp _ifsc = RegExp(r'^[A-Z]{4}0[A-Z0-9]{6}$');

  static String validateLast4(String raw) {
    final trimmed = raw.trim();
    if (!_last4.hasMatch(trimmed)) {
      throw const VaultValidationException(
        'INVALID_LAST4',
        'Only the last 4 digits are allowed. Never enter a full card or account number.',
      );
    }
    return trimmed;
  }

  static String? validateOptionalIfsc(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final normalized = raw.trim().toUpperCase();
    if (!_ifsc.hasMatch(normalized)) {
      throw const VaultValidationException(
        'INVALID_IFSC',
        'IFSC must match the 11-character format (e.g. HDFC0001234).',
      );
    }
    return normalized;
  }

  static String maskLast4(String last4) => '•••• $last4';
}

class BankAccountReference {
  const BankAccountReference({
    required this.id,
    required this.userId,
    required this.financeAccountId,
    required this.bankName,
    required this.holderDisplayName,
    required this.accountType,
    required this.last4,
    this.ifsc,
    this.isArchived = false,
  });

  final String id;
  final String userId;
  final String financeAccountId;
  final String bankName;
  final String holderDisplayName;
  final String accountType;
  final String last4;
  final String? ifsc;
  final bool isArchived;

  String get maskedNumber => VaultValidation.maskLast4(last4);

  BankAccountReference copyWith({
    String? bankName,
    String? holderDisplayName,
    String? accountType,
    String? last4,
    String? ifsc,
    bool? isArchived,
  }) => BankAccountReference(
    id: id,
    userId: userId,
    financeAccountId: financeAccountId,
    bankName: bankName ?? this.bankName,
    holderDisplayName: holderDisplayName ?? this.holderDisplayName,
    accountType: accountType ?? this.accountType,
    last4: last4 ?? this.last4,
    ifsc: ifsc ?? this.ifsc,
    isArchived: isArchived ?? this.isArchived,
  );
}

class CardRecord {
  const CardRecord({
    required this.id,
    required this.userId,
    this.linkedAccountId,
    required this.kind,
    required this.nickname,
    required this.issuer,
    required this.network,
    required this.last4,
    this.isArchived = false,
  });

  final String id;
  final String userId;
  final String? linkedAccountId;
  final CardKind kind;
  final String nickname;
  final String issuer;
  final String network;
  final String last4;
  final bool isArchived;

  String get maskedNumber => VaultValidation.maskLast4(last4);

  CardRecord copyWith({
    String? linkedAccountId,
    CardKind? kind,
    String? nickname,
    String? issuer,
    String? network,
    String? last4,
    bool? isArchived,
  }) => CardRecord(
    id: id,
    userId: userId,
    linkedAccountId: linkedAccountId ?? this.linkedAccountId,
    kind: kind ?? this.kind,
    nickname: nickname ?? this.nickname,
    issuer: issuer ?? this.issuer,
    network: network ?? this.network,
    last4: last4 ?? this.last4,
    isArchived: isArchived ?? this.isArchived,
  );
}
