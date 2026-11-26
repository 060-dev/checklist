import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import 'package:morro_do_peo/components/error_banner.dart';
import 'package:morro_do_peo/components/responsive_body.dart';
import 'package:morro_do_peo/models/purchase_models.dart';
import 'package:morro_do_peo/services/local_cache_service.dart';
import 'package:morro_do_peo/services/mobile_api_client.dart';
import 'package:morro_do_peo/services/mobile_api_services.dart';
import 'package:morro_do_peo/services/offline_queue_service.dart';
import 'package:morro_do_peo/state/app_session.dart';
import 'package:morro_do_peo/theme.dart';
import 'package:morro_do_peo/utils/connectivity.dart';

class PurchaseDetailPage extends StatefulWidget {
  final String requestId;

  const PurchaseDetailPage({super.key, required this.requestId});

  @override
  State<PurchaseDetailPage> createState() => _PurchaseDetailPageState();
}

class _PurchaseDetailPageState extends State<PurchaseDetailPage> {
  bool _loading = true;
  String? _error;
  PurchaseRequestDetail? _detail;
  bool _fromCache = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    final session = context.read<AppSession>();
    final employeeId = session.selectedOperator?.id ?? '';
    if (!session.hasApiConfig || employeeId.isEmpty) {
      setState(() {
        _loading = false;
        _error = 'Sem configuração da API ou funcionário não selecionado.';
      });
      return;
    }

    final useAllEndpoint = !session.purchaseCapabilities.isOwnScope;
    final client = session.createApiClient();
    final api = MobileApiServices(client: client);

    try {
      final detail = await api.getPurchaseDetail(
        requestId: widget.requestId,
        viewAll: useAllEndpoint,
      );
      unawaited(
        LocalCacheService.instance.savePurchaseDetail(
          employeeId,
          widget.requestId,
          detail.toJson(),
        ),
      );
      if (mounted) {
        setState(() {
          _detail = detail;
          _fromCache = false;
          _loading = false;
          _error = null;
        });
      }
    } catch (e) {
      debugPrint('[PurchaseDetailPage] fetch error: $e');
      if (e is MobileApiException && e.statusCode == 403) {
        unawaited(session.refreshPurchaseContext());
        if (mounted) {
          setState(() {
            _error = e.message.isNotEmpty ? e.message : 'Acesso negado.';
            _loading = false;
            _fromCache = false;
          });
        }
        return;
      }
      final cached = await LocalCacheService.instance.getPurchaseDetail(
        employeeId,
        widget.requestId,
      );
      if (mounted) {
        setState(() {
          if (cached != null) {
            _detail = PurchaseRequestDetail(cached.$2);
            _fromCache = true;
            _error = null;
          } else {
            _error = 'Falha ao carregar detalhes e sem dados offline.';
          }
          _loading = false;
        });
      }
    } finally {
      client.dispose();
    }
  }

  String _getDisplayName(String? name) {
    if (name == null || name.trim().isEmpty) return 'Pedido';
    if (name.trim().startsWith('SOL-')) return 'Pedido';
    return name.trim();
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

  String _getItemStatusLabel(String status) {
    switch (status) {
      case 'draft':
        return 'Rascunho';
      case 'awaiting_validation':
        return 'Em Validação';
      case 'in_analysis':
        return 'Em Análise';
      case 'returned':
        return 'Devolvido';
      case 'cancelled':
      case 'canceled':
        return 'Cancelado';
      case 'quoting':
        return 'Em Cotação';
      case 'awaiting_approval':
        return 'Em Aprovação';
      case 'information_requested':
        return 'Info. Solicitada';
      case 'approved':
        return 'Aprovado';
      case 'rejected':
        return 'Rejeitado';
      case 'purchased':
        return 'Comprado';
      case 'partially_received':
        return 'Receb. Parcial';
      case 'received':
        return 'Recebido';
      default:
        return status;
    }
  }

  bool _canEditOrSubmit(AppSession session) {
    if (_detail == null || _detail!.status != 'draft') return false;
    final cap = session.purchaseCapabilities;
    if (!cap.editOwnRequests) return false;
    final isOwn =
        _detail!.requesterId == (session.purchaseCurrentUser?.id ?? 0);
    return isOwn || cap.createForOthers;
  }

  bool _canManage(AppSession session) {
    if (_detail == null) return false;
    return session.purchaseCapabilities.manage;
  }

  PurchaseItemApproval? _findActionableApproval(
    AppSession session,
    PurchaseItem item,
  ) {
    final cap = session.purchaseCapabilities;
    final currentUserId = session.purchaseCurrentUser?.id;
    final pending = item.approvals.where((a) => a.status == 'pending').toList();
    if (pending.isEmpty) return null;

    if (currentUserId != null) {
      for (final a in pending) {
        if (a.approverUserId == currentUserId) {
          if (cap.decideAssignedApprovals || cap.decideAllApprovals) return a;
        }
      }
    }
    if (cap.decideAllApprovals) {
      return pending.first;
    }
    return null;
  }

  bool _canDecideApproval(AppSession session, PurchaseItem item) {
    if (item.status != 'awaiting_approval') return false;
    return _findActionableApproval(session, item) != null;
  }

  List<PopupMenuEntry<String>> _buildItemMenuEntries(
    PurchaseItem item, {
    required bool canManage,
    required bool canDecideApproval,
  }) {
    return [
      if (canManage &&
          (item.status == 'awaiting_validation' ||
              item.status == 'in_analysis'))
        const PopupMenuItem(
          value: 'triage',
          child: Text('Fazer Triagem'),
        ),
      if (canManage &&
          (item.status == 'quoting' || item.status == 'information_requested'))
        const PopupMenuItem(
          value: 'quote',
          child: Text('Adicionar Cotação'),
        ),
      if (canManage &&
          (item.status == 'quoting' ||
              item.status == 'information_requested') &&
          (item.selectedQuoteId != null || item.quotes.isNotEmpty))
        const PopupMenuItem(
          value: 'request_approval',
          child: Text('Enviar p/ Aprovação'),
        ),
      if (canDecideApproval && item.status == 'awaiting_approval')
        const PopupMenuItem(
          value: 'decision',
          child: Text('Decidir Aprovação'),
        ),
      if (canManage && item.status == 'approved')
        const PopupMenuItem(
          value: 'purchase',
          child: Text('Registrar Compra'),
        ),
      if (canManage &&
          (item.status == 'purchased' || item.status == 'partially_received'))
        const PopupMenuItem(
          value: 'receipt',
          child: Text('Registrar Recebimento'),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<AppSession>();
    final canEditSubmit = _canEditOrSubmit(session);
    final canManage = _canManage(session);
    final showMenu = canEditSubmit || canManage;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Detalhes do Pedido'),
        actions: [
          if (showMenu)
            PopupMenuButton<String>(
              onSelected: (val) async {
                if (val == 'edit') {
                  context.push('/compras/nova', extra: _detail).then((res) {
                    if (res == true) _load();
                  });
                } else if (val == 'submit') {
                  final isOnline = Connectivity.instance.isOnline;
                  if (isOnline) {
                    final client = session.createApiClient();
                    final api = MobileApiServices(client: client);
                    try {
                      showDialog(
                        context: context,
                        barrierDismissible: false,
                        builder: (_) =>
                            const Center(child: CircularProgressIndicator()),
                      );
                      await api.submitPurchase(
                        requestId: _detail!.id.toString(),
                        idempotencyKey: const Uuid().v4(),
                      );
                      if (!mounted) return;
                      Navigator.pop(context); // close dialog
                      _load();
                    } catch (e) {
                      if (!mounted) return;
                      Navigator.pop(context); // close dialog
                      final msg = e is MobileApiException
                          ? e.message
                          : e.toString();
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Erro ao enviar: $msg')),
                      );
                    } finally {
                      client.dispose();
                    }
                  } else {
                    try {
                      await OfflineQueueService.instance.enqueueApiMutation(
                        method: 'POST',
                        path: '/purchases/requests/${_detail!.id}/submit',
                        jsonBody: const {},
                        employeeId:
                            session.selectedOperator?.id.toString() ?? '',
                        employeeCode: session.employeeCode,
                      );
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Envio salvo offline. Será sincronizado depois.',
                          ),
                        ),
                      );
                      _load();
                    } catch (e) {
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Falha ao salvar offline.'),
                        ),
                      );
                    }
                  }
                }
              },
              itemBuilder: (context) => [
                if (canEditSubmit) ...[
                  const PopupMenuItem(
                    value: 'edit',
                    child: Text('Editar Solicitação'),
                  ),
                  const PopupMenuItem(
                    value: 'submit',
                    child: Text('Enviar Solicitação'),
                  ),
                ],
                if (canManage) ...[
                  if (canEditSubmit) const PopupMenuDivider(),
                  const PopupMenuItem(
                    value: 'manage',
                    child: Text('Ações Operacionais'),
                  ),
                ],
              ],
            ),
        ],
      ),
      body: ResponsiveBody(
        child: RefreshIndicator(
          onRefresh: _load,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              if (_error != null)
                SliverToBoxAdapter(child: ErrorBanner(message: _error!)),
              if (_fromCache && _error == null)
                SliverToBoxAdapter(
                  child: Container(
                    width: double.infinity,
                    color: AppColors.warningLight,
                    padding: AppSpacing.paddingSm,
                    child: const Text(
                      'Modo offline (mostrando dados em cache)',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.warning, fontSize: 12),
                    ),
                  ),
                ),
              if (_loading)
                SliverFillRemaining(
                  child: Center(
                    child: CircularProgressIndicator(strokeWidth: 3.0),
                  ),
                )
              else if (_detail != null)
                SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              _getDisplayName(_detail!.name),
                              style: context.textStyles.headlineSmall?.bold,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          _buildStatusBadge(_detail!.status),
                        ],
                      ),
                      // Removed name from below title
                      const SizedBox(height: AppSpacing.md),
                      const Divider(color: AppColors.brandBorder),
                      const SizedBox(height: AppSpacing.md),
                      Row(
                        children: [
                          const Icon(
                            Icons.landscape_outlined,
                            size: 20,
                            color: AppColors.textSecondary,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Text(
                              _detail!.farmName,
                              style: context.textStyles.bodyLarge,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Row(
                        children: [
                          const Icon(
                            Icons.business_outlined,
                            size: 20,
                            color: AppColors.textSecondary,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Text(
                              _detail!.sectorName,
                              style: context.textStyles.bodyLarge,
                            ),
                          ),
                        ],
                      ),
                      if (_detail!.requesterName.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.sm),
                        Row(
                          children: [
                            const Icon(
                              Icons.person_outline,
                              size: 20,
                              color: AppColors.textSecondary,
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Text(
                                'Solicitante: ${_detail!.requesterName}',
                                style: context.textStyles.bodyMedium,
                              ),
                            ),
                          ],
                        ),
                      ],
                      if ((_detail!.paymentMethod ?? '').isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.sm),
                        Row(
                          children: [
                            const Icon(
                              Icons.payments_outlined,
                              size: 20,
                              color: AppColors.textSecondary,
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Text(
                                'Pagamento: ${_formatPaymentMethod(_detail!.paymentMethod!, _detail!.paymentMethodOther)}',
                                style: context.textStyles.bodyMedium,
                              ),
                            ),
                          ],
                        ),
                      ],
                      if (_detail!.notes != null &&
                          _detail!.notes!.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.lg),
                        Text(
                          'Observações',
                          style: context.textStyles.titleMedium?.bold,
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          _detail!.notes!,
                          style: context.textStyles.bodyMedium,
                        ),
                      ],
                      const SizedBox(height: AppSpacing.lg),
                      Text(
                        'Itens (${_detail!.items.length})',
                        style: context.textStyles.titleLarge?.bold,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      ..._detail!.items.map((item) {
                        return Card(
                          margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(AppRadius.sm),
                            side: const BorderSide(
                              color: AppColors.brandBorder,
                            ),
                          ),
                          elevation: 0,
                          child: Padding(
                            padding: AppSpacing.paddingMd,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            item.productName.isNotEmpty
                                                ? item.productName
                                                : (item.description ??
                                                      'Sem descrição'),
                                            style: context
                                                .textStyles
                                                .titleMedium
                                                ?.bold,
                                          ),
                                          if (item.description != null &&
                                              item.productName.isNotEmpty) ...[
                                            const SizedBox(
                                              height: AppSpacing.xs,
                                            ),
                                            Text(
                                              item.description!,
                                              style: context
                                                  .textStyles
                                                  .bodyMedium
                                                  ?.withColor(
                                                    AppColors.textSecondary,
                                                  ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: AppSpacing.md),
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          '${item.quantity} ${item.unit}',
                                          style: context
                                              .textStyles
                                              .titleMedium
                                              ?.bold,
                                        ),
                                        if (item.status.isNotEmpty) ...[
                                          const SizedBox(height: AppSpacing.xs),
                                          Text(
                                            _getItemStatusLabel(item.status),
                                            style: context.textStyles.bodySmall
                                                ?.withColor(AppColors.brandRed),
                                          ),
                                        ],
                                      ],
                                    ),
                                    if (canManage ||
                                        _canDecideApproval(session, item)) ...[
                                      Builder(
                                        builder: (context) {
                                          final menuItems =
                                              _buildItemMenuEntries(
                                            item,
                                            canManage: canManage,
                                            canDecideApproval:
                                                _canDecideApproval(
                                              session,
                                              item,
                                            ),
                                          );
                                          if (menuItems.isEmpty) {
                                            return const SizedBox.shrink();
                                          }
                                          return Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const SizedBox(
                                                width: AppSpacing.sm,
                                              ),
                                              PopupMenuButton<String>(
                                                icon: const Icon(
                                                  Icons.more_vert,
                                                  color:
                                                      AppColors.textSecondary,
                                                ),
                                                onSelected: (val) {
                                                  if (val == 'triage') {
                                                    _showTriageDialog(item);
                                                  } else if (val == 'quote') {
                                                    _showQuoteDialog(item);
                                                  } else if (val ==
                                                      'request_approval') {
                                                    _requestApproval(item);
                                                  } else if (val ==
                                                      'decision') {
                                                    _showApprovalDecisionDialog(
                                                      item,
                                                    );
                                                  } else if (val ==
                                                      'purchase') {
                                                    _showPurchaseDialog(item);
                                                  } else if (val == 'receipt') {
                                                    _showReceiptDialog(item);
                                                  }
                                                },
                                                itemBuilder: (context) =>
                                                    menuItems,
                                              ),
                                            ],
                                          );
                                        },
                                      ),
                                    ],
                                  ],
                                ),
                                if (item.purchaseRecord != null) ...[
                                  const Divider(height: 24),
                                  _buildPurchaseRecordCard(
                                    context,
                                    item.purchaseRecord!,
                                  ),
                                ],
                                if (item.history != null &&
                                    item.history!.purchaseCount > 0) ...[
                                  const SizedBox(height: AppSpacing.sm),
                                  _buildItemHistoryStrip(
                                    context,
                                    item.history!,
                                  ),
                                ],
                                if (item.suggestedSuppliers.isNotEmpty) ...[
                                  const SizedBox(height: AppSpacing.sm),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: [
                                      Text(
                                        'Fornecedores sugeridos:',
                                        style: context.textStyles.labelSmall
                                            ?.withColor(
                                              AppColors.textSecondary,
                                            ),
                                      ),
                                      ...item.suggestedSuppliers.map(
                                        (s) => Chip(
                                          label: Text(s),
                                          visualDensity: VisualDensity.compact,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                                if (item.quotes.isNotEmpty) ...[
                                  const Divider(height: 32),
                                  Text(
                                    'Cotações',
                                    style: context.textStyles.titleSmall?.bold,
                                  ),
                                  const SizedBox(height: AppSpacing.sm),
                                  ...item.quotes.map(
                                    (q) => Container(
                                      margin: const EdgeInsets.only(bottom: 8),
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: q.id == item.selectedQuoteId
                                            ? AppColors.successLight.withValues(
                                                alpha: 0.3,
                                              )
                                            : AppColors.background,
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: q.id == item.selectedQuoteId
                                              ? AppColors.success
                                              : AppColors.brandBorder,
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  q.supplierName,
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                                const SizedBox(height: 4),
                                                Text(
                                                  'Valor un: R\$ ${q.unitPrice.toStringAsFixed(2)}',
                                                ),
                                                if (q.conditions != null &&
                                                    q.conditions!.isNotEmpty)
                                                  Text(
                                                    'Condições: ${q.conditions}',
                                                  ),
                                              ],
                                            ),
                                          ),
                                          if (canManage &&
                                              item.selectedQuoteId == null)
                                            TextButton(
                                              onPressed: () =>
                                                  _selectQuote(item, q),
                                              child: const Text('Selecionar'),
                                            )
                                          else if (q.id == item.selectedQuoteId)
                                            const Icon(
                                              Icons.check_circle,
                                              color: AppColors.success,
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        );
                      }),
                      const SizedBox(height: AppSpacing.lg),
                      Text(
                        'Anexos (${_detail!.attachments.length})',
                        style: context.textStyles.titleLarge?.bold,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      ..._detail!.attachments.map((att) {
                        return ListTile(
                          leading: const Icon(
                            Icons.attachment,
                            color: AppColors.brandRed,
                          ),
                          title: Text(att.originalName),
                          subtitle: Text(
                            '${(att.sizeBytes / 1024).toStringAsFixed(1)} KB',
                          ),
                          trailing: const Icon(Icons.visibility_outlined),
                          onTap: () => _viewAttachment(session, att),
                        );
                      }),
                      if (canEditSubmit) ...[
                        const SizedBox(height: AppSpacing.md),
                        OutlinedButton.icon(
                          onPressed: () => _uploadAttachment(session),
                          icon: const Icon(Icons.upload_file),
                          label: const Text('Adicionar Anexo'),
                        ),
                      ],
                      if (_detail!.audit.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.lg),
                        Text(
                          'Auditoria (${_detail!.audit.length})',
                          style: context.textStyles.titleLarge?.bold,
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        ..._detail!.audit.map((entry) {
                          return Card(
                            margin: const EdgeInsets.only(
                              bottom: AppSpacing.xs,
                            ),
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(AppRadius.sm),
                              side: const BorderSide(
                                color: AppColors.brandBorder,
                              ),
                            ),
                            child: ListTile(
                              dense: true,
                              title: Text(
                                entry.message?.isNotEmpty == true
                                    ? entry.message!
                                    : entry.eventType,
                              ),
                              subtitle: Text(
                                [
                                  if (entry.actorName.isNotEmpty)
                                    entry.actorName,
                                  if (entry.fromStatus != null &&
                                      entry.toStatus != null)
                                    '${entry.fromStatus} -> ${entry.toStatus}',
                                ].join(' · '),
                              ),
                            ),
                          );
                        }),
                      ],
                      const SizedBox(height: AppSpacing.xxl),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatPaymentMethod(String method, String? other) {
    final base = switch (method) {
      'debit' => 'Débito',
      'credit' => 'Crédito',
      'boleto' => 'Boleto',
      'pix' => 'Pix',
      'other' => 'Outro',
      _ => method,
    };
    if (other != null && other.trim().isNotEmpty) {
      return '$base (${other.trim()})';
    }
    return base;
  }

  Widget _buildPurchaseRecordCard(
    BuildContext context,
    PurchaseRecord record,
  ) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.brandBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Compra registrada: ${record.supplierName}',
                  style: context.textStyles.titleSmall?.bold,
                ),
              ),
              if (record.isEmergency)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.warningLight,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: const Text(
                    'Emergencial',
                    style: TextStyle(
                      color: AppColors.warning,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Qtd: ${record.quantity} · Unid: R\$ ${record.unitPrice.toStringAsFixed(2)} · Total: R\$ ${record.totalPrice.toStringAsFixed(2)}',
            style: context.textStyles.bodySmall,
          ),
          if ((record.orderNumber ?? '').isNotEmpty ||
              (record.invoiceNumber ?? '').isNotEmpty)
            Text(
              [
                if ((record.orderNumber ?? '').isNotEmpty)
                  'Pedido: ${record.orderNumber}',
                if ((record.invoiceNumber ?? '').isNotEmpty)
                  'NF: ${record.invoiceNumber}',
              ].join(' · '),
              style: context.textStyles.bodySmall,
            ),
          if (record.isEmergency &&
              (record.emergencyReason ?? '').isNotEmpty)
            Text(
              'Motivo: ${record.emergencyReason}',
              style: context.textStyles.bodySmall,
            ),
          Text(
            'Recebido: ${record.receivedQuantity} / ${record.quantity}',
            style: context.textStyles.bodySmall?.withColor(
              AppColors.textSecondary,
            ),
          ),
          if (record.receipts.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Recebimentos (${record.receipts.length}):',
              style: context.textStyles.labelSmall?.bold,
            ),
            ...record.receipts.map(
              (r) => Text(
                '• ${r.quantityReceived} un. (${r.receivedByName})${(r.notes ?? '').isNotEmpty ? ' - ${r.notes}' : ''}',
                style: context.textStyles.bodySmall,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildItemHistoryStrip(
    BuildContext context,
    PurchaseHistorySummary history,
  ) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.infoLight,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        'Histórico: ${history.purchaseCount} compra(s)'
        '${history.averageUnitPrice != null ? ' · Média R\$ ${history.averageUnitPrice}' : ''}'
        '${history.lastUnitPrice != null ? ' · Último R\$ ${history.lastUnitPrice}' : ''}',
        style: context.textStyles.bodySmall?.withColor(AppColors.info),
      ),
    );
  }

  Future<void> _viewAttachment(
    AppSession session,
    PurchaseAttachmentRef att,
  ) async {
    final viewAll = !session.purchaseCapabilities.isOwnScope;
    final client = session.createApiClient();
    final api = MobileApiServices(client: client);
    try {
      final Uint8List bytes = await api.downloadPurchaseAttachment(
        attachmentId: att.id.toString(),
        viewAll: viewAll,
      );
      if (!mounted) return;
      final isImage = att.contentType.toLowerCase().startsWith('image/');
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(att.originalName),
          content: isImage
              ? InteractiveViewer(
                  child: Image.memory(
                    bytes,
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => Text(
                      'Não foi possível renderizar a imagem (${bytes.length} bytes).',
                    ),
                  ),
                )
              : Text(
                  'Tipo: ${att.contentType.isEmpty ? 'arquivo' : att.contentType}\nTamanho: ${(bytes.length / 1024).toStringAsFixed(1)} KB',
                ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Fechar'),
            ),
          ],
        ),
      );
    } on MobileApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Falha ao baixar anexo.')),
      );
    } finally {
      client.dispose();
    }
  }

  Future<void> _uploadAttachment(AppSession session) async {
    if (_detail == null) return;
    try {
      final picker = ImagePicker();
      final XFile? image = await picker.pickImage(source: ImageSource.gallery);
      if (image == null) return;

      final isOnline = Connectivity.instance.isOnline;
      if (!isOnline) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'É necessário conexão com a internet para enviar anexos.',
            ),
          ),
        );
        return;
      }

      if (!mounted) return;
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => const Center(child: CircularProgressIndicator()),
      );

      final bytes = await image.readAsBytes();
      final multipartFile = http.MultipartFile.fromBytes(
        'file',
        bytes,
        filename: image.name,
      );

      final client = session.createApiClient();
      final api = MobileApiServices(client: client);

      await api.uploadPurchaseAttachment(
        target: 'request',
        targetId: _detail!.id.toString(),
        idempotencyKey: const Uuid().v4(),
        file: multipartFile,
      );

      if (!mounted) return;
      Navigator.pop(context); // close dialog
      _load();
    } catch (e) {
      if (!mounted) return;
      Navigator.pop(context); // close dialog
      final msg = e is MobileApiException ? e.message : e.toString();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Erro ao anexar: $msg')));
    }
  }

  void _showTriageDialog(PurchaseItem item) {
    showDialog(
      context: context,
      builder: (context) {
        String action = 'accept';
        final reasonCtrl = TextEditingController();
        final qtyCtrl = TextEditingController(text: item.quantity);

        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text(
                'Triagem: ${item.productName.isNotEmpty ? item.productName : item.description}',
                style: const TextStyle(fontSize: 18),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: action,
                      decoration: const InputDecoration(labelText: 'Ação'),
                      items: const [
                        DropdownMenuItem(
                          value: 'accept',
                          child: Text('Aceitar'),
                        ),
                        DropdownMenuItem(
                          value: 'return',
                          child: Text('Devolver ao solicitante'),
                        ),
                        DropdownMenuItem(
                          value: 'cancel',
                          child: Text('Cancelar item'),
                        ),
                        DropdownMenuItem(
                          value: 'adjust_quantity',
                          child: Text('Ajustar quantidade'),
                        ),
                      ],
                      onChanged: (val) {
                        if (val != null) setDialogState(() => action = val);
                      },
                    ),
                    if (action == 'adjust_quantity') ...[
                      const SizedBox(height: AppSpacing.md),
                      TextFormField(
                        controller: qtyCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Nova Quantidade',
                        ),
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                      ),
                    ],
                    if (action == 'return' ||
                        action == 'cancel' ||
                        action == 'adjust_quantity') ...[
                      const SizedBox(height: AppSpacing.md),
                      TextFormField(
                        controller: reasonCtrl,
                        decoration: InputDecoration(
                          labelText:
                              'Motivo ${action == 'adjust_quantity' ? '(opcional)' : '(obrigatório)'}',
                        ),
                        maxLines: 2,
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Voltar'),
                ),
                FilledButton(
                  onPressed: () {
                    if ((action == 'return' || action == 'cancel') &&
                        reasonCtrl.text.trim().isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Motivo é obrigatório')),
                      );
                      return;
                    }
                    Navigator.pop(context);
                    _submitTriage(
                      item: item,
                      action: action,
                      reason: reasonCtrl.text.trim(),
                      quantity: action == 'adjust_quantity'
                          ? double.tryParse(qtyCtrl.text.replaceAll(',', '.'))
                          : null,
                    );
                  },
                  child: const Text('Confirmar'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _submitTriage({
    required PurchaseItem item,
    required String action,
    String? reason,
    num? quantity,
  }) async {
    final isOnline = Connectivity.instance.isOnline;
    if (!isOnline) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('É necessário internet para triagem.')),
      );
      return;
    }

    final session = context.read<AppSession>();
    final client = session.createApiClient();
    final api = MobileApiServices(client: client);

    try {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => const Center(child: CircularProgressIndicator()),
      );
      await api.triagePurchaseItem(
        itemId: item.id.toString(),
        idempotencyKey: const Uuid().v4(),
        action: action,
        reason: reason,
        quantity: quantity,
      );
      if (!mounted) return;
      Navigator.pop(context); // close loader
      _load();
    } catch (e) {
      if (!mounted) return;
      Navigator.pop(context); // close loader
      final msg = e is MobileApiException ? e.message : e.toString();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Erro na triagem: $msg')));
    } finally {
      client.dispose();
    }
  }

  Future<void> _showQuoteDialog(PurchaseItem item) async {
    final session = context.read<AppSession>();
    final client = session.createApiClient();
    final api = MobileApiServices(client: client);

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    List<Supplier> suppliers;
    try {
      suppliers = await api.listSuppliers();
    } catch (e) {
      client.dispose();
      if (!mounted) return;
      Navigator.pop(context); // close loading
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erro ao carregar fornecedores: $e')),
      );
      return;
    }
    if (!mounted) {
      client.dispose();
      return;
    }
    Navigator.pop(context); // close loading

    if (suppliers.isEmpty) {
      client.dispose();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nenhum fornecedor cadastrado.')),
      );
      return;
    }

    int? supplierId = suppliers.first.id;
    final priceCtrl = TextEditingController();
    final conditionsCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Adicionar Cotação'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<int>(
                      isExpanded: true,
                      initialValue: supplierId,
                      decoration: const InputDecoration(
                        labelText: 'Fornecedor',
                      ),
                      items: suppliers.map((s) {
                        return DropdownMenuItem(
                          value: s.id,
                          child: Text(s.name, overflow: TextOverflow.ellipsis),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) setDialogState(() => supplierId = val);
                      },
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(
                      controller: priceCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Valor Unitário',
                      ),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(
                      controller: conditionsCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Condições de Pagamento (opcional)',
                      ),
                      maxLines: 2,
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancelar'),
                ),
                FilledButton(
                  onPressed: () async {
                    final priceStr = priceCtrl.text.trim().replaceAll(',', '.');
                    final price = double.tryParse(priceStr);
                    if (price == null || price <= 0) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Valor inválido.')),
                      );
                      return;
                    }
                    Navigator.pop(context);

                    showDialog(
                      context: context,
                      barrierDismissible: false,
                      builder: (_) =>
                          const Center(child: CircularProgressIndicator()),
                    );

                    try {
                      final res = await api.createOrUpdateQuote(
                        itemId: item.id,
                        supplierId: supplierId!,
                        unitPrice: price,
                        conditions: conditionsCtrl.text.trim(),
                        idempotencyKey: const Uuid().v4(),
                      );
                      if (!mounted) return;
                      Navigator.pop(context); // close loading
                      if (res.success) {
                        _load();
                      } else {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              res.message ?? 'Erro ao salvar cotação',
                            ),
                          ),
                        );
                      }
                    } catch (e) {
                      if (!mounted) return;
                      Navigator.pop(context); // close loading
                      ScaffoldMessenger.of(
                        context,
                      ).showSnackBar(SnackBar(content: Text('Erro: $e')));
                    } finally {
                      client.dispose();
                    }
                  },
                  child: const Text('Salvar'),
                ),
              ],
            );
          },
        );
      },
    ).whenComplete(client.dispose);
  }

  Future<void> _selectQuote(PurchaseItem item, PurchaseItemQuote quote) async {
    final session = context.read<AppSession>();
    final client = session.createApiClient();
    final api = MobileApiServices(client: client);

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    try {
      final res = await api.selectQuote(
        itemId: item.id,
        quoteId: quote.id,
        idempotencyKey: const Uuid().v4(),
      );
      if (!mounted) return;
      Navigator.pop(context); // close loading
      if (res.success) {
        _load();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(res.message ?? 'Erro ao selecionar cotação')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      Navigator.pop(context); // close loading
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Erro: $e')));
    } finally {
      client.dispose();
    }
  }

  Future<void> _requestApproval(PurchaseItem item) async {
    final session = context.read<AppSession>();
    final client = session.createApiClient();
    final api = MobileApiServices(client: client);

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    try {
      final res = await api.requestApproval(
        itemId: item.id,
        idempotencyKey: const Uuid().v4(),
      );
      if (!mounted) return;
      Navigator.pop(context);
      if (res.success) {
        _load();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(res.message ?? 'Erro ao enviar para aprovação')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erro: $e')));
    } finally {
      client.dispose();
    }
  }

  Future<void> _showApprovalDecisionDialog(PurchaseItem item) async {
    final session = context.read<AppSession>();
    final activeApproval = _findActionableApproval(session, item);
    if (activeApproval == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Aprovação pendente não encontrada para seu usuário.')),
      );
      return;
    }

    String action = 'approve';
    String reason = '';
    String paymentMethod = 'boleto';
    String paymentMethodOther = '';

    await showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: const Text('Decisão de Aprovação'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: action,
                      decoration: const InputDecoration(labelText: 'Decisão'),
                      items: const [
                        DropdownMenuItem(value: 'approve', child: Text('Aprovar')),
                        DropdownMenuItem(value: 'reject', child: Text('Rejeitar')),
                        DropdownMenuItem(
                          value: 'request_information',
                          child: Text('Pedir Informação'),
                        ),
                      ],
                      onChanged: (val) {
                        if (val != null) {
                          setState(() => action = val);
                        }
                      },
                    ),
                    const SizedBox(height: AppSpacing.md),
                    if (action != 'approve')
                      TextFormField(
                        decoration: const InputDecoration(labelText: 'Motivo'),
                        onChanged: (val) => reason = val,
                      ),
                    if (action == 'approve') ...[
                      DropdownButtonFormField<String>(
                        initialValue: paymentMethod,
                        decoration: const InputDecoration(labelText: 'Forma de Pagamento'),
                        items: const [
                          DropdownMenuItem(value: 'boleto', child: Text('Boleto')),
                          DropdownMenuItem(value: 'pix', child: Text('Pix')),
                          DropdownMenuItem(value: 'debit', child: Text('Débito')),
                          DropdownMenuItem(value: 'credit', child: Text('Crédito')),
                          DropdownMenuItem(value: 'other', child: Text('Outro')),
                        ],
                        onChanged: (val) {
                          if (val != null) {
                            setState(() => paymentMethod = val);
                          }
                        },
                      ),
                      if (paymentMethod == 'other') ...[
                        const SizedBox(height: AppSpacing.md),
                        TextFormField(
                          decoration: const InputDecoration(labelText: 'Qual forma de pagamento?'),
                          onChanged: (val) => paymentMethodOther = val,
                        ),
                      ],
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancelar'),
                ),
                FilledButton(
                  onPressed: () async {
                    Navigator.pop(context);
                    final session = context.read<AppSession>();
                    final client = session.createApiClient();
                    final api = MobileApiServices(client: client);

                    showDialog(
                      context: context,
                      barrierDismissible: false,
                      builder: (_) => const Center(child: CircularProgressIndicator()),
                    );

                    try {
                      final res = await api.makeApprovalDecision(
                        approvalId: activeApproval.id,
                        action: action,
                        reason: reason,
                        paymentMethod: action == 'approve' ? paymentMethod : null,
                        paymentMethodOther:
                            action == 'approve' && paymentMethod == 'other'
                                ? paymentMethodOther
                                : null,
                        idempotencyKey: const Uuid().v4(),
                      );
                      if (!mounted) return;
                      Navigator.pop(context);
                      if (res.success) {
                        _load();
                      } else {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(res.message ?? 'Erro ao salvar decisão')),
                        );
                      }
                    } catch (e) {
                      if (!mounted) return;
                      Navigator.pop(context);
                      final msg = e is MobileApiException ? e.message : e.toString();
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erro: $msg')));
                    } finally {
                      client.dispose();
                    }
                  },
                  child: const Text('Salvar'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _showPurchaseDialog(PurchaseItem item) async {
    final session = context.read<AppSession>();
    final loadClient = session.createApiClient();
    final loadApi = MobileApiServices(client: loadClient);

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    List<Supplier> suppliers;
    try {
      suppliers = await loadApi.listSuppliers();
    } catch (e) {
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erro ao carregar fornecedores: $e')),
      );
      return;
    } finally {
      loadClient.dispose();
    }
    if (!mounted) return;
    Navigator.pop(context);

    if (suppliers.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nenhum fornecedor cadastrado.')),
      );
      return;
    }

    PurchaseItemQuote? selectedQuote;
    if (item.selectedQuoteId != null) {
      selectedQuote = item.quotes
          .where((q) => q.id == item.selectedQuoteId)
          .firstOrNull;
    }

    int? supplierId = selectedQuote?.supplierId ?? suppliers.first.id;
    if (!suppliers.any((s) => s.id == supplierId)) {
      supplierId = suppliers.first.id;
    }

    final today = DateTime.now();
    String formatYmd(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

    final qtyCtrl = TextEditingController(text: item.quantity);
    final priceCtrl = TextEditingController(
      text: selectedQuote != null ? selectedQuote.unitPrice.toStringAsFixed(2) : '',
    );
    final orderCtrl = TextEditingController();
    final invoiceCtrl = TextEditingController();
    final emergencyReasonCtrl = TextEditingController();
    DateTime purchasedDate = today;
    bool isEmergency = false;

    await showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Registrar Compra'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DropdownButtonFormField<int>(
                      isExpanded: true,
                      initialValue: supplierId,
                      decoration: const InputDecoration(labelText: 'Fornecedor *'),
                      items: suppliers
                          .map(
                            (s) => DropdownMenuItem(
                              value: s.id,
                              child: Text(s.name, overflow: TextOverflow.ellipsis),
                            ),
                          )
                          .toList(),
                      onChanged: (val) {
                        if (val != null) setDialogState(() => supplierId = val);
                      },
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(
                      controller: qtyCtrl,
                      decoration: InputDecoration(
                        labelText: 'Quantidade (${item.unit}) *',
                      ),
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(
                      controller: priceCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Preço Unitário (R\$) *',
                      ),
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: context,
                          firstDate: DateTime(today.year - 2),
                          lastDate: today.add(const Duration(days: 30)),
                          initialDate: purchasedDate,
                        );
                        if (picked != null) {
                          setDialogState(() => purchasedDate = picked);
                        }
                      },
                      icon: const Icon(Icons.calendar_today, size: 18),
                      label: Text('Data da compra: ${formatYmd(purchasedDate)}'),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(
                      controller: orderCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Número do Pedido (opcional)',
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(
                      controller: invoiceCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Número da Nota Fiscal (opcional)',
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Compra emergencial'),
                      value: isEmergency,
                      onChanged: (v) => setDialogState(() => isEmergency = v ?? false),
                    ),
                    if (isEmergency) ...[
                      TextFormField(
                        controller: emergencyReasonCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Motivo da emergência *',
                        ),
                        maxLines: 2,
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancelar'),
                ),
                FilledButton(
                  onPressed: () async {
                    final qty = double.tryParse(qtyCtrl.text.trim().replaceAll(',', '.'));
                    final unitPrice = double.tryParse(priceCtrl.text.trim().replaceAll(',', '.'));
                    if (supplierId == null || qty == null || qty <= 0 || unitPrice == null || unitPrice <= 0) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Preencha fornecedor, quantidade e preço unitário válidos.'),
                        ),
                      );
                      return;
                    }
                    if (isEmergency && emergencyReasonCtrl.text.trim().isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Informe o motivo da compra emergencial.'),
                        ),
                      );
                      return;
                    }

                    Navigator.pop(context);
                    final client = session.createApiClient();
                    final api = MobileApiServices(client: client);

                    showDialog(
                      context: context,
                      barrierDismissible: false,
                      builder: (_) => const Center(child: CircularProgressIndicator()),
                    );

                    try {
                      final res = await api.registerPurchase(
                        itemId: item.id,
                        supplierId: supplierId!,
                        quantity: qty,
                        unitPrice: unitPrice,
                        purchasedOn: formatYmd(purchasedDate),
                        quoteId: selectedQuote?.id,
                        orderNumber: orderCtrl.text.trim(),
                        invoiceNumber: invoiceCtrl.text.trim(),
                        isEmergency: isEmergency,
                        emergencyReason: isEmergency ? emergencyReasonCtrl.text.trim() : null,
                        idempotencyKey: const Uuid().v4(),
                      );
                      if (!mounted) return;
                      Navigator.pop(context);
                      if (res.success) {
                        _load();
                      } else {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(res.message ?? 'Erro ao registrar compra')),
                        );
                      }
                    } catch (e) {
                      if (!mounted) return;
                      Navigator.pop(context);
                      final msg = e is MobileApiException ? e.message : e.toString();
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erro: $msg')));
                    } finally {
                      client.dispose();
                    }
                  },
                  child: const Text('Salvar'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _showReceiptDialog(PurchaseItem item) async {
    String qtyStr = '';
    String notes = '';
    await showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Registrar Recebimento'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                decoration: const InputDecoration(labelText: 'Quantidade Recebida'),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                onChanged: (val) => qtyStr = val,
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                decoration: const InputDecoration(labelText: 'Observações'),
                onChanged: (val) => notes = val,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () async {
                final qty = double.tryParse(qtyStr.replaceAll(',', '.'));
                if (qty == null || qty <= 0) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Quantidade inválida')),
                  );
                  return;
                }
                Navigator.pop(context);
                final session = context.read<AppSession>();
                final client = session.createApiClient();
                final api = MobileApiServices(client: client);

                showDialog(
                  context: context,
                  barrierDismissible: false,
                  builder: (_) => const Center(child: CircularProgressIndicator()),
                );

                try {
                  final res = await api.registerReceipt(
                    itemId: item.id,
                    quantityReceived: qty,
                    notes: notes,
                    idempotencyKey: const Uuid().v4(),
                  );
                  if (!mounted) return;
                  Navigator.pop(context);
                  if (res.success) {
                    _load();
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(res.message ?? 'Erro ao registrar recebimento')),
                    );
                  }
                } catch (e) {
                  if (!mounted) return;
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erro: $e')));
                } finally {
                  client.dispose();
                }
              },
              child: const Text('Salvar'),
            ),
          ],
        );
      },
    );
  }
}
