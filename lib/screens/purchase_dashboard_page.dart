import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:morro_do_peo/components/error_banner.dart';
import 'package:morro_do_peo/components/responsive_body.dart';
import 'package:morro_do_peo/models/purchase_models.dart';
import 'package:morro_do_peo/services/mobile_api_client.dart';
import 'package:morro_do_peo/services/mobile_api_services.dart';
import 'package:morro_do_peo/state/app_session.dart';
import 'package:morro_do_peo/theme.dart';

class PurchaseDashboardPage extends StatefulWidget {
  const PurchaseDashboardPage({super.key});

  @override
  State<PurchaseDashboardPage> createState() => _PurchaseDashboardPageState();
}

class _PurchaseDashboardPageState extends State<PurchaseDashboardPage> {
  bool _loading = true;
  String? _error;
  PurchaseDashboard? _dashboard;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });

    final session = context.read<AppSession>();
    if (!session.hasApiConfig || session.selectedOperator == null) {
      if (mounted) {
        setState(() {
          _error = 'Configuração da API ausente.';
          _loading = false;
        });
      }
      return;
    }

    final client = MobileApiClient(
      apiBaseUrl: session.apiBaseUrl.trim(),
      apiKey: session.apiKey.trim(),
      employeeCode: session.employeeCode,
      requestTimeout: Duration(seconds: session.requestTimeoutSeconds),
    );
    try {
      final api = MobileApiServices(client: client);
      final dash = await api.getPurchaseDashboard();

      if (mounted) {
        setState(() {
          _dashboard = dash;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          final msg = e is MobileApiException ? e.message : e.toString();
          _error = msg.isNotEmpty ? msg : 'Erro ao carregar dashboard.';
        });
      }
    } finally {
      client.dispose();
    }
  }

  Widget _buildMetricCard(String title, String value, IconData icon, Color color) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.sm),
        side: const BorderSide(color: AppColors.brandBorder),
      ),
      child: Padding(
        padding: AppSpacing.paddingMd,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 32, color: color),
            const SizedBox(height: AppSpacing.sm),
            Text(
              value,
              textAlign: TextAlign.center,
              style: context.textStyles.headlineSmall?.bold,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              title,
              textAlign: TextAlign.center,
              style: context.textStyles.bodyMedium?.withColor(AppColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }

  String _formatCurrency(double value) =>
      'R\$ ${value.toStringAsFixed(2).replaceAll('.', ',')}';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Dashboard de Compras'),
      ),
      body: ResponsiveBody(
        child: RefreshIndicator(
          onRefresh: _load,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              if (_error != null)
                SliverToBoxAdapter(child: ErrorBanner(message: _error!)),
              if (_loading)
                const SliverFillRemaining(
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_dashboard != null)
                SliverPadding(
                  padding: AppSpacing.paddingMd,
                  sliver: SliverGrid(
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      mainAxisSpacing: AppSpacing.md,
                      crossAxisSpacing: AppSpacing.md,
                      childAspectRatio: 1.05,
                    ),
                    delegate: SliverChildListDelegate([
                      _buildMetricCard(
                        'Solicitações',
                        _dashboard!.requests.toString(),
                        Icons.list_alt,
                        AppColors.brandRed,
                      ),
                      _buildMetricCard(
                        'Itens',
                        _dashboard!.items.toString(),
                        Icons.inventory_2_outlined,
                        AppColors.info,
                      ),
                      _buildMetricCard(
                        'Em Validação',
                        _dashboard!.awaitingValidation.toString(),
                        Icons.fact_check_outlined,
                        AppColors.warning,
                      ),
                      _buildMetricCard(
                        'Em Aprovação',
                        _dashboard!.awaitingApproval.toString(),
                        Icons.pending_actions,
                        AppColors.warning,
                      ),
                      _buildMetricCard(
                        'Comprados',
                        _dashboard!.purchased.toString(),
                        Icons.shopping_bag_outlined,
                        AppColors.success,
                      ),
                      _buildMetricCard(
                        'Receb. Parcial',
                        _dashboard!.partiallyReceived.toString(),
                        Icons.local_shipping_outlined,
                        AppColors.info,
                      ),
                      _buildMetricCard(
                        'Aprov. Atrasadas',
                        _dashboard!.overdueApprovals.toString(),
                        Icons.schedule_outlined,
                        _dashboard!.overdueApprovals > 0
                            ? AppColors.error
                            : AppColors.textSecondary,
                      ),
                      _buildMetricCard(
                        'Total Gasto',
                        _formatCurrency(_dashboard!.totalSpent),
                        Icons.payments_outlined,
                        AppColors.success,
                      ),
                      _buildMetricCard(
                        'Economia Potencial',
                        _formatCurrency(_dashboard!.potentialSavings),
                        Icons.savings_outlined,
                        AppColors.success,
                      ),
                      if (_dashboard!.averageCycleHours != null)
                        _buildMetricCard(
                          'Ciclo Médio',
                          '${_dashboard!.averageCycleHours!.toStringAsFixed(1)}h',
                          Icons.timelapse_outlined,
                          AppColors.info,
                        ),
                    ]),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
