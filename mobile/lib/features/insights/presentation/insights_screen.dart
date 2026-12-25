import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../transactions/presentation/finance_providers.dart';
import '../domain/insights_models.dart';

/// Displays local deterministic financial insights by default, with an explicit
/// opt-in consent gate for any optional external AI provider.
class InsightsScreen extends ConsumerStatefulWidget {
  const InsightsScreen({
    super.key,
    required this.userId,
    this.externalProvider,
    this.engine = const DeterministicInsightsEngine(),
  });

  final String userId;
  final ExternalInsightsProvider? externalProvider;
  final DeterministicInsightsEngine engine;

  @override
  ConsumerState<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends ConsumerState<InsightsScreen> {
  InsightsConsentState _consent = const InsightsConsentState();
  bool _isLoading = false;
  List<FinancialInsight> _localInsights = const [];
  List<FinancialInsight> _externalInsights = const [];
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadLocalInsights());
  }

  Future<void> _loadLocalInsights() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final repo = ref.read(financeRepositoryProvider);
    final transactions = repo.listTransactions(widget.userId);
    final categories = repo.listCategories(widget.userId);
    final categoryNames = {for (final c in categories) c.id: c.name};
    final insights = widget.engine.generateInsights(
      transactions: transactions,
      categoryNames: categoryNames,
    );

    if (!mounted) return;
    setState(() {
      _localInsights = insights;
      _isLoading = false;
    });
  }

  Future<void> _toggleConsent(bool enabled) async {
    setState(() {
      _consent = _consent.copyWith(externalProcessingConsented: enabled);
      _errorMessage = null;
      if (!enabled) {
        _externalInsights = const [];
      }
    });

    if (!enabled || widget.externalProvider == null) return;

    setState(() => _isLoading = true);
    try {
      final repo = ref.read(financeRepositoryProvider);
      final transactions = repo.listTransactions(widget.userId);
      final categories = repo.listCategories(widget.userId);
      final categoryNames = {for (final c in categories) c.id: c.name};
      final gated = ConsentGatedExternalInsightsProvider(
        delegate: widget.externalProvider!,
      );
      final external = await gated.generateInsights(
        transactions: transactions,
        consent: _consent,
        categoryNames: categoryNames,
      );
      if (!mounted) return;
      setState(() {
        _externalInsights = external;
        _isLoading = false;
      });
    } on ExternalInsightsConsentException catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.message;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'External insights provider unavailable.';
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final allInsights = [..._localInsights, ..._externalInsights];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Financial Insights'),
        actions: [
          IconButton(
            onPressed: _isLoading ? null : _loadLocalInsights,
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh local insights',
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: SwitchListTile(
                title: const Text('Allow External AI Processing'),
                subtitle: const Text(
                  'Off by default. Financial data stays on-device unless you explicitly opt in.',
                ),
                value: _consent.externalProcessingConsented,
                onChanged: _isLoading ? null : _toggleConsent,
              ),
            ),
            const SizedBox(height: 12),
            if (_errorMessage != null)
              Card(
                color: theme.colorScheme.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    _errorMessage!,
                    style: TextStyle(color: theme.colorScheme.onErrorContainer),
                  ),
                ),
              ),
            if (_isLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (allInsights.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Center(child: Text('No insights available yet.')),
              )
            else
              for (final insight in allInsights) _InsightCard(insight: insight),
          ],
        ),
      ),
    );
  }
}

class _InsightCard extends StatelessWidget {
  const _InsightCard({required this.insight});

  final FinancialInsight insight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isLocal = insight.source == InsightSource.localRuleBased;
    final sourceLabel = isLocal
        ? 'Local rule-based'
        : 'External AI (with consent)';
    final icon = switch (insight.severity) {
      InsightSeverity.info => Icons.info_outline,
      InsightSeverity.warning => Icons.warning_amber_outlined,
      InsightSeverity.alert => Icons.error_outline,
    };

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    insight.title,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(insight.message, style: theme.textTheme.bodyMedium),
            if (insight.relatedAmount != null) ...[
              const SizedBox(height: 8),
              Text(
                'Amount: ${insight.relatedAmount}',
                style: theme.textTheme.labelLarge,
              ),
            ],
            const SizedBox(height: 8),
            Chip(
              label: Text(sourceLabel),
              visualDensity: VisualDensity.compact,
            ),
          ],
        ),
      ),
    );
  }
}
