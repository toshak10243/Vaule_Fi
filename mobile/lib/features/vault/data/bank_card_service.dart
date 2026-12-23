import '../../transactions/data/finance_repository.dart';
import '../../transactions/domain/finance_models.dart';
import '../domain/bank_card_models.dart';
import 'bank_card_repository.dart';

/// Application service enforcing canonical [FinanceRepository] account ownership
/// and credit-card liability account compatibility before persistence.
class BankCardService {
  BankCardService({
    required FinanceRepository financeRepo,
    required BankCardRepository vaultRepo,
  }) : _financeRepo = financeRepo,
       _vaultRepo = vaultRepo;

  final FinanceRepository _financeRepo;
  final BankCardRepository _vaultRepo;

  FinanceAccount _requireOwnedAccount(String userId, String accountId) {
    final matches = _financeRepo
        .listAccounts(userId)
        .where((a) => a.id == accountId && !a.isArchived);
    if (matches.isEmpty) {
      throw const VaultValidationException(
        'INVALID_ACCOUNT_LINK',
        'Linked account does not exist, is archived, or belongs to another user.',
      );
    }
    return matches.first;
  }

  void saveBankReference(BankAccountReference ref) {
    _requireOwnedAccount(ref.userId, ref.financeAccountId);
    _vaultRepo.saveBankReference(ref);
  }

  void saveCard(CardRecord card) {
    final linked = card.linkedAccountId;
    if (linked != null && linked.isNotEmpty) {
      final account = _requireOwnedAccount(card.userId, linked);
      if (card.kind == CardKind.credit &&
          account.type != FinanceAccountType.creditCardLiability) {
        throw const VaultValidationException(
          'INCOMPATIBLE_ACCOUNT_TYPE',
          'Credit card metadata must link to a creditCardLiability account.',
        );
      }
    }
    _vaultRepo.saveCard(card);
  }

  void archiveBankReference(String userId, String id) =>
      _vaultRepo.archiveBankReference(userId, id);

  void archiveCard(String userId, String id) =>
      _vaultRepo.archiveCard(userId, id);
}
