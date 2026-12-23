import '../domain/bank_card_models.dart';

abstract class BankCardRepository {
  void saveBankReference(BankAccountReference ref);
  List<BankAccountReference> listBankReferences(
    String userId, {
    bool includeArchived = false,
  });
  void archiveBankReference(String userId, String id);

  void saveCard(CardRecord card);
  List<CardRecord> listCards(String userId, {bool includeArchived = false});
  void archiveCard(String userId, String id);
}

/// User-isolated in-memory repository for bank references and card metadata.
/// Enforces last-4 and IFSC validation on every write.
class InMemoryBankCardRepository implements BankCardRepository {
  final Map<String, BankAccountReference> _banks = {};
  final Map<String, CardRecord> _cards = {};

  @override
  void saveBankReference(BankAccountReference ref) {
    final validLast4 = VaultValidation.validateLast4(ref.last4);
    final validIfsc = VaultValidation.validateOptionalIfsc(ref.ifsc);
    final existing = _banks[ref.id];
    if (existing != null && existing.userId != ref.userId) {
      throw const VaultValidationException(
        'FORBIDDEN',
        'Cannot modify another user bank reference.',
      );
    }
    _banks[ref.id] = ref.copyWith(last4: validLast4, ifsc: validIfsc);
  }

  @override
  List<BankAccountReference> listBankReferences(
    String userId, {
    bool includeArchived = false,
  }) => _banks.values
      .where((b) => b.userId == userId && (includeArchived || !b.isArchived))
      .toList(growable: false);

  @override
  void archiveBankReference(String userId, String id) {
    final existing = _banks[id];
    if (existing != null && existing.userId == userId) {
      _banks[id] = existing.copyWith(isArchived: true);
    }
  }

  @override
  void saveCard(CardRecord card) {
    final validLast4 = VaultValidation.validateLast4(card.last4);
    final existing = _cards[card.id];
    if (existing != null && existing.userId != card.userId) {
      throw const VaultValidationException(
        'FORBIDDEN',
        'Cannot modify another user card record.',
      );
    }
    _cards[card.id] = card.copyWith(last4: validLast4);
  }

  @override
  List<CardRecord> listCards(String userId, {bool includeArchived = false}) =>
      _cards.values
          .where(
            (c) => c.userId == userId && (includeArchived || !c.isArchived),
          )
          .toList(growable: false);

  @override
  void archiveCard(String userId, String id) {
    final existing = _cards[id];
    if (existing != null && existing.userId == userId) {
      _cards[id] = existing.copyWith(isArchived: true);
    }
  }
}
