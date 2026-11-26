import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:morro_do_peo/components/error_banner.dart';
import 'package:morro_do_peo/components/responsive_body.dart';
import 'package:morro_do_peo/models/purchase_models.dart';
import 'package:morro_do_peo/services/local_cache_service.dart';
import 'package:morro_do_peo/services/mobile_api_client.dart';
import 'package:morro_do_peo/services/mobile_api_services.dart';
import 'package:morro_do_peo/state/app_session.dart';
import 'package:morro_do_peo/theme.dart';

class PurchasesPage extends StatefulWidget {
  const PurchasesPage({super.key});

  @override
  State<PurchasesPage> createState() => _PurchasesPageState();
}

class _PurchasesPageState extends State<PurchasesPage> {
  static const int _pageSize = 25;

  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  List<PurchaseRequestSummary> _items = const [];
  String _statusFilter = 'all';
  bool _fromCache = false;
  int _currentPage = 1;
  bool _hasMore = true;
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _load();
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_loadingMore || !_hasMore) return;
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 200) {
      _loadMore();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _currentPage = 1;
      _hasMore = true;
      _items = const [];
    });

    final session = context.read<AppSession>();
    final employeeId = session.selectedOperator?.id ?? '';
    if (!session.hasApiConfig || employeeId.isEmpty) {
      setState(() {
        _loading = false;
        _items = const [];
        _error = 'Sem configuração da API ou funcionário não selecionado.';
      });
      return;
    }

    final useAllEndpoint = !session.purchaseCapabilities.isOwnScope;
    final apiStatus = _statusFilter == 'all' ? null : _statusFilter;

    final client = session.createApiClient();
    final api = MobileApiServices(client: client);
    try {
      final res = await api.listPurchases(
        status: apiStatus,
        page: 1,
        pageSize: _pageSize,
        viewAll: useAllEndpoint,
      );
      final items = res.items
          .where((item) => _matchesStatus(item.status, _statusFilter))
          .toList();
      unawaited(
        LocalCacheService.instance.savePurchases(employeeId, res.items),
      );
      if (mounted) {
        setState(() {
          _items = items;
          _hasMore = res.page < res.pages;
          _currentPage = res.page;
          _fromCache = false;
          _loading = false;
          _error = null;
        });
      }
    } catch (e) {
      if (e is MobileApiException && e.statusCode == 403) {
        unawaited(session.refreshPurchaseContext());
        if (mounted) {
          setState(() {
            _error = e.message.isNotEmpty ? e.message : 'Acesso negado.';
            _items = const [];
            _loading = false;
            _fromCache = false;
            _hasMore = false;
          });
        }
        return;
      }
      final cached = await LocalCacheService.instance.getPurchases(employeeId);
      if (mounted) {
        setState(() {
          if (cached != null) {
            _items = cached.items
                .where((item) => _matchesStatus(item.status, _statusFilter))
                .toList();
            _fromCache = true;
            _error = null;
          } else {
            _error = 'Falha ao carregar compras e sem dados offline.';
            _items = const [];
          }
          _hasMore = false; // Disable pagination when offline
          _loading = false;
        });
      }
    } finally {
      client.dispose();
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore || _fromCache) return;

    setState(() {
      _loadingMore = true;
    });

    final session = context.read<AppSession>();
    final useAllEndpoint = !session.purchaseCapabilities.isOwnScope;
    final apiStatus = _statusFilter == 'all' ? null : _statusFilter;
    final client = session.createApiClient();
    final api = MobileApiServices(client: client);

    try {
      final nextPage = _currentPage + 1;
      final res = await api.listPurchases(
        status: apiStatus,
        page: nextPage,
        pageSize: _pageSize,
        viewAll: useAllEndpoint,
      );
      if (mounted) {
        final newItems = res.items
            .where((item) => _matchesStatus(item.status, _statusFilter))
            .toList();
        setState(() {
          _items = [..._items, ...newItems];
          _hasMore = res.page < res.pages;
          _currentPage = res.page;
          _loadingMore = false;
        });
      }
    } catch (e) {
      if (e is MobileApiException && e.statusCode == 403) {
        unawaited(session.refreshPurchaseContext());
        if (mounted) {
          setState(() {
            _loadingMore = false;
            _error = e.message.isNotEmpty ? e.message : 'Acesso negado.';
          });
        }
        return;
      }
      if (mounted) {
        setState(() {
          _loadingMore = false;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Falha ao carregar mais itens')),
          );
        });
      }
    } finally {
      client.dispose();
    }
  }

  void _onStatusChanged(String status) {
    if (_statusFilter == status) return;
    setState(() {
      _statusFilter = status;
    });
    _load();
  }

  Widget _buildStatusFilter() {
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: 0,
      children: [
        _filterChip('Todas', 'all'),
        _filterChip('Rascunhos', 'draft'),
        _filterChip('Em Validação', 'awaiting_validation'),
        _filterChip('Em Andamento', 'in_progress'),
        _filterChip('Parcial', 'partially_completed'),
        _filterChip('Concluídas', 'completed'),
        _filterChip('Canceladas', 'cancelled'),
      ],
    );
  }

  Widget _filterChip(String label, String value) {
    final selected = _statusFilter == value;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => _onStatusChanged(value),
      selectedColor: AppColors.brandRed,
      labelStyle: TextStyle(
        color: selected ? AppColors.white : AppColors.brandInk,
        fontWeight: selected ? FontWeight.bold : FontWeight.normal,
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: AppSpacing.paddingXl,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.shopping_cart_outlined,
              size: 64,
              color: AppColors.textLight,
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              'Nenhuma solicitação encontrada.',
              textAlign: TextAlign.center,
              style: context.textStyles.titleMedium?.withColor(
                AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _getDisplayName(String? name) {
    if (name == null || name.trim().isEmpty) return 'Pedido';
    if (name.trim().startsWith('SOL-')) return 'Pedido';
    return name.trim();
  }

  Widget _buildItem(PurchaseRequestSummary item) {
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        side: const BorderSide(color: AppColors.brandBorder),
      ),
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          context.push('/compras/${item.id}');
        },
        child: Padding(
          padding: AppSpacing.paddingMd,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      _getDisplayName(item.name),
                      style: context.textStyles.titleMedium?.bold,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  _buildStatusBadge(item.status),
                ],
              ),
              // Name displayed as title now
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  const Icon(
                    Icons.inventory_2_outlined,
                    size: 16,
                    color: AppColors.textSecondary,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Text(
                    '${item.itemCount} ite${item.itemCount == 1 ? 'm' : 'ns'}',
                    style: context.textStyles.bodySmall?.withColor(
                      AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  const Icon(
                    Icons.landscape_outlined,
                    size: 16,
                    color: AppColors.textSecondary,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Text(
                      item.farmName.isNotEmpty
                          ? item.farmName
                          : 'Fazenda Indefinida',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.textStyles.bodySmall?.withColor(
                        AppColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatusBadge(String status) {
    Color bg;
    Color fg;
    String label;
    switch (status) {
      case 'draft':
        bg = AppColors.surfaceVariant;
        fg = AppColors.textPrimary;
        label = 'Rascunho';
        break;
      case 'awaiting_validation':
        bg = AppColors.warningLight;
        fg = AppColors.warning;
        label = 'Em Validação';
        break;
      case 'in_progress':
        bg = AppColors.infoLight;
        fg = AppColors.info;
        label = 'Em Andamento';
        break;
      case 'partially_completed':
        bg = AppColors.infoLight;
        fg = AppColors.info;
        label = 'Parcial';
        break;
      case 'completed':
        bg = AppColors.successLight;
        fg = AppColors.success;
        label = 'Concluída';
        break;
      case 'cancelled':
      case 'canceled':
        bg = AppColors.errorLight;
        fg = AppColors.error;
        label = 'Cancelada';
        break;
      default:
        bg = AppColors.surfaceVariant;
        fg = AppColors.textSecondary;
        label = status;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: fg),
      ),
    );
  }

  Widget _buildList() {
    if (_loading && _items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_items.isEmpty) {
      return _buildEmptyState();
    }

    return ListView.builder(
      controller: _scrollController,
      itemCount: _items.length + (_hasMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == _items.length) {
          return const Padding(
            padding: EdgeInsets.all(AppSpacing.md),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        return _buildItem(_items[index]);
      },
    );
  }

  String _getScopeLabel(BuildContext context) {
    final cap = context.watch<AppSession>().purchaseCapabilities;
    if (cap.isOwnScope) return 'Minhas solicitações';
    if (cap.isLinkedTerritoriesScope) return 'Dos meus territórios';
    if (cap.isAllScope) return 'Todas as solicitações';
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final caps = context.watch<AppSession>().purchaseCapabilities;
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: caps.createRequests
          ? FloatingActionButton(
              onPressed: () {
                context.push('/compras/nova');
              },
              backgroundColor: AppColors.brandRed,
              child: const Icon(Icons.add, color: AppColors.white),
            )
          : null,
      body: SafeArea(
        child: ResponsiveBody(
          child: RefreshIndicator(
            onRefresh: _load,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _getScopeLabel(context),
                      style: context.textStyles.titleMedium?.withColor(
                        AppColors.textSecondary,
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.dashboard_outlined),
                          onPressed: () => context.push('/compras/dashboard'),
                        ),
                        PopupMenuButton<String>(
                          icon: const Icon(Icons.more_vert),
                          onSelected: (route) => context.push(route),
                          itemBuilder: (context) => [
                            const PopupMenuItem(
                              value: '/compras/historico',
                              child: Text('Histórico de compras'),
                            ),
                            if (caps.manageCatalogs ||
                                caps.viewAll ||
                                caps.manage)
                              const PopupMenuItem(
                                value: '/compras/produtos',
                                child: Text('Produtos'),
                              ),
                            if (caps.viewSuppliers ||
                                caps.manageCatalogs ||
                                caps.manage)
                              const PopupMenuItem(
                                value: '/compras/fornecedores',
                                child: Text('Fornecedores'),
                              ),
                            if (caps.configureApprovals)
                              const PopupMenuItem(
                                value: '/compras/regras',
                                child: Text('Regras de aprovação'),
                              ),
                            if (caps.viewAll ||
                                caps.manage ||
                                caps.configureApprovals)
                              const PopupMenuItem(
                                value: '/compras/perfis',
                                child: Text('Perfis de acesso'),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                _buildStatusFilter(),
                const SizedBox(height: AppSpacing.md),
                if (_error != null) ErrorBanner(message: _error!),
                if (_fromCache && _error == null)
                  Container(
                    width: double.infinity,
                    color: AppColors.warningLight,
                    padding: AppSpacing.paddingSm,
                    child: const Text(
                      'Modo offline (mostrando itens em cache)',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.warning, fontSize: 12),
                    ),
                  ),
                Expanded(child: _buildList()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  bool _matchesStatus(String itemStatus, String filter) {
    if (filter == 'all') return true;
    if (filter == 'cancelled') {
      return itemStatus == 'cancelled' || itemStatus == 'canceled';
    }
    return itemStatus == filter;
  }
}
