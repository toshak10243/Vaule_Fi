import '../../../core/finance/money.dart';
import '../../security/data/locked_access_guard.dart';
import '../../transactions/data/finance_repository.dart';
import '../../transactions/domain/finance_models.dart';
import '../domain/client_project_models.dart';

class ClientProjectService {
  ClientProjectService({
    required FinanceRepository financeRepo,
    LockedAccessGuard? guard,
  }) : _financeRepo = financeRepo,
       _guard = guard;

  final FinanceRepository _financeRepo;
  final LockedAccessGuard? _guard;
  final Map<String, ClientRecord> _clients = {};
  final Map<String, ProjectRecord> _projects = {};
  final Map<String, String> _txToProject = {};

  void saveClient(ClientRecord client) {
    _guard?.requireUnlocked();
    _clients[client.id] = client;
  }

  void saveProject(ProjectRecord project) {
    _guard?.requireUnlocked();
    final client = _clients[project.clientId];
    if (client == null || client.userId != project.userId) {
      throw StateError('Client not found for user.');
    }
    _projects[project.id] = project;
  }

  void linkTransaction({
    required String userId,
    required String transactionId,
    required String projectId,
  }) {
    _guard?.requireUnlocked();
    final project = _projects[projectId];
    if (project == null || project.userId != userId) {
      throw StateError('Project not found for user.');
    }
    final ownsTx = _financeRepo
        .listTransactions(userId)
        .any((tx) => tx.id == transactionId);
    if (!ownsTx) {
      throw StateError('Transaction not found for user.');
    }
    _txToProject[transactionId] = projectId;
  }

  ProjectFinancialSummary computeSummary(String userId, String projectId) {
    _guard?.requireUnlocked();
    final project = _projects[projectId];
    if (project == null || project.userId != userId) {
      throw StateError('Project not found for user.');
    }
    var incomeMinor = 0;
    var expenseMinor = 0;
    for (final tx in _financeRepo.listTransactions(userId)) {
      if (_txToProject[tx.id] != projectId) continue;
      if (tx.kind == TransactionKind.income) {
        incomeMinor += tx.amount.minorUnits;
      } else if (tx.kind == TransactionKind.expense) {
        expenseMinor += tx.amount.minorUnits;
      }
    }
    final contractMinor = project.contractValue.minorUnits;
    final outstandingMinor = contractMinor > incomeMinor
        ? contractMinor - incomeMinor
        : 0;
    return ProjectFinancialSummary(
      contractValue: project.contractValue,
      receivedIncome: Money.fromMinor(incomeMinor),
      expenses: Money.fromMinor(expenseMinor),
      outstandingAmount: Money.fromMinor(outstandingMinor),
      realizedProfit: Money.fromMinor(incomeMinor - expenseMinor),
    );
  }
}
