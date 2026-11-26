import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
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

class _DraftItem {
  int? id;
  int? productId;
  String priority = 'normal';
  final TextEditingController description = TextEditingController();
  final TextEditingController quantity = TextEditingController();
  final TextEditingController unit = TextEditingController(text: 'un');
  final TextEditingController justification = TextEditingController();

  void dispose() {
    description.dispose();
    quantity.dispose();
    unit.dispose();
    justification.dispose();
  }

  Map<String, dynamic> toJson() => {
    if (id != null) 'id': id,
    if (productId != null) 'product_id': productId,
    'description': description.text.trim(),
    'quantity': quantity.text.trim(),
    'unit': unit.text.trim(),
    'priority': priority,
    if (justification.text.trim().isNotEmpty)
      'justification': justification.text.trim(),
  };
}

class CreatePurchasePage extends StatefulWidget {
  final PurchaseRequestDetail? initialDetail;

  const CreatePurchasePage({super.key, this.initialDetail});

  @override
  State<CreatePurchasePage> createState() => _CreatePurchasePageState();
}

class _CreatePurchasePageState extends State<CreatePurchasePage> {
  bool _submitting = false;
  String? _error;

  final _nameCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  String _priority = 'normal';
  int? _selectedFarmId;
  int? _selectedSectorId;
  int? _selectedRequesterId;
  List<PurchaseProduct> _products = const [];
  final List<_DraftItem> _items = [_DraftItem()]; // start with 1 empty item

  @override
  void initState() {
    super.initState();
    if (widget.initialDetail != null) {
      final d = widget.initialDetail!;
      _nameCtrl.text = d.name ?? '';
      _notesCtrl.text = d.notes ?? '';
      _priority = d.priority.isNotEmpty ? d.priority : 'normal';
      _selectedFarmId = d.farmId;
      _selectedSectorId = d.sectorId;
      _selectedRequesterId = d.requesterId != 0 ? d.requesterId : null;
      _items.clear();
      for (final it in d.items) {
        final draft = _DraftItem();
        draft.id = it.id;
        draft.productId = it.productId;
        draft.priority = it.priority.isNotEmpty ? it.priority : 'normal';
        draft.description.text = it.productName.isNotEmpty
            ? it.productName
            : (it.description ?? '');
        draft.quantity.text = it.quantity.toString();
        draft.unit.text = it.unit;
        draft.justification.text = it.justification ?? '';
        _items.add(draft);
      }
      if (_items.isEmpty) _items.add(_DraftItem());
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadProducts());
  }

  Future<void> _loadProducts() async {
    final cached = await LocalCacheService.instance.getProducts();
    if (cached != null && mounted && cached.items.isNotEmpty) {
      setState(() => _products = cached.items);
    }
    if (!mounted || !Connectivity.instance.isOnline) return;
    final session = context.read<AppSession>();
    if (!session.hasApiConfig) return;
    final client = session.createApiClient();
    final api = MobileApiServices(client: client);
    try {
      final remote = await api.listProducts();
      await LocalCacheService.instance.saveProducts(remote);
      if (mounted) {
        setState(() => _products = remote);
      }
    } catch (_) {
      // Non-fatal: catalog products are optional for free-text items.
    } finally {
      client.dispose();
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _notesCtrl.dispose();
    for (final it in _items) {
      it.dispose();
    }
    super.dispose();
  }

  void _addItem() {
    setState(() {
      _items.add(_DraftItem());
    });
  }

  void _removeItem(int index) {
    if (_items.length <= 1) return;
    setState(() {
      final it = _items.removeAt(index);
      it.dispose();
    });
  }

  Future<void> _submit(bool submitNow) async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _error = null;
    });

    final session = context.read<AppSession>();
    final employeeId = session.selectedOperator?.id ?? '';
    if (!session.hasApiConfig || employeeId.isEmpty) {
      setState(() {
        _submitting = false;
        _error = 'Sem configuração da API ou funcionário não selecionado.';
      });
      return;
    }

    final farmIdToSubmit =
        _selectedFarmId ??
        (context.read<AppSession>().purchaseContext?.farms.length == 1
            ? context.read<AppSession>().purchaseContext!.farms.first.id
            : null);

    if (farmIdToSubmit == null) {
      setState(() {
        _submitting = false;
        _error = 'Selecione a fazenda.';
      });
      return;
    }

    if (_selectedSectorId == null) {
      setState(() {
        _submitting = false;
        _error = 'Selecione o setor.';
      });
      return;
    }

    final validItems = _items.where((it) {
      return it.description.text.trim().isNotEmpty &&
          it.quantity.text.trim().isNotEmpty &&
          it.unit.text.trim().isNotEmpty;
    }).toList();

    if (validItems.isEmpty) {
      setState(() {
        _submitting = false;
        _error =
            'Preencha pelo menos um item (descrição, quantidade e unidade).';
      });
      return;
    }

    final payload = <String, dynamic>{
      if (_nameCtrl.text.trim().isNotEmpty) 'name': _nameCtrl.text.trim(),
      'priority': _priority,
      if (_notesCtrl.text.trim().isNotEmpty) 'notes': _notesCtrl.text.trim(),
      'farm_id': farmIdToSubmit,
      'territory_area_id': _selectedSectorId,
      if (widget.initialDetail == null) 'submit': submitNow,
      'items': validItems.map((e) => e.toJson()).toList(),
      if (_selectedRequesterId != null) 'requester_id': _selectedRequesterId,
    };

    final isOnline = Connectivity.instance.isOnline;

    if (isOnline) {
      final client = session.createApiClient();
      final api = MobileApiServices(client: client);
      try {
        final idempotencyKey = const Uuid().v4();
        if (widget.initialDetail != null) {
          await api.updatePurchase(
            requestId: widget.initialDetail!.id.toString(),
            idempotencyKey: idempotencyKey,
            payload: payload,
          );
          if (submitNow) {
            await api.submitPurchase(
              requestId: widget.initialDetail!.id.toString(),
              idempotencyKey: const Uuid().v4(),
            );
          }
          if (!mounted) return;
          context.pop(true);
        } else {
          final created = await api.createPurchase(
            idempotencyKey: idempotencyKey,
            payload: payload,
          );
          if (!mounted) return;
          final newId =
              (created['request_id'] as num?)?.toString() ??
              (created['id'] as num?)?.toString() ??
              '';
          context.pop(newId.isNotEmpty ? newId : true);
        }
      } on MobileApiException catch (e) {
        if (mounted) {
          setState(() {
            _error = e.message;
            _submitting = false;
          });
        }
      } catch (e) {
        if (mounted) {
          setState(() {
            _error = 'Erro interno ao criar solicitação.';
            _submitting = false;
          });
        }
      } finally {
        client.dispose();
      }
    } else {
      // Offline queue logic
      try {
        if (widget.initialDetail != null) {
          await OfflineQueueService.instance.enqueueApiMutation(
            method: 'PUT',
            path: '/purchases/requests/${widget.initialDetail!.id}',
            jsonBody: payload,
            employeeId: employeeId,
            employeeCode: session.employeeCode,
          );
          if (submitNow) {
            await OfflineQueueService.instance.enqueueApiMutation(
              method: 'POST',
              path: '/purchases/requests/${widget.initialDetail!.id}/submit',
              jsonBody: const {},
              employeeId: employeeId,
              employeeCode: session.employeeCode,
            );
          }
        } else {
          await OfflineQueueService.instance.enqueueApiMutation(
            method: 'POST',
            path: '/purchases/requests',
            jsonBody: payload,
            employeeId: employeeId,
            employeeCode: session.employeeCode,
          );
        }
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Solicitação salva offline. Será sincronizada quando houver conexão.',
            ),
          ),
        );
        context.pop(true);
      } catch (e) {
        setState(() {
          _error = 'Falha ao salvar offline.';
          _submitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctx = context.watch<AppSession>().purchaseContext;
    final farms = ctx?.farms ?? [];

    List<PurchaseSector> availableSectors = [];

    // Default to the first farm if there's only one available
    final actualFarmId =
        _selectedFarmId ?? (farms.length == 1 ? farms.first.id : null);

    if (actualFarmId != null) {
      final selectedFarm = farms.where((f) => f.id == actualFarmId).firstOrNull;
      if (selectedFarm != null) {
        availableSectors = selectedFarm.sectors;
      }
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          widget.initialDetail != null ? 'Editar Rascunho' : 'Nova Solicitação',
        ),
      ),
      body: ResponsiveBody(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error != null) ErrorBanner(message: _error!),
            Expanded(
              child: SingleChildScrollView(
                padding: AppSpacing.paddingMd,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Nome da solicitação (opcional)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    DropdownButtonFormField<String>(
                      initialValue: _priority,
                      decoration: const InputDecoration(
                        labelText: 'Prioridade da solicitação',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'low', child: Text('Baixa')),
                        DropdownMenuItem(
                          value: 'normal',
                          child: Text('Padrão'),
                        ),
                        DropdownMenuItem(value: 'high', child: Text('Alta')),
                        DropdownMenuItem(
                          value: 'urgent',
                          child: Text('Urgente'),
                        ),
                        DropdownMenuItem(
                          value: 'critical',
                          child: Text('Crítica'),
                        ),
                      ],
                      onChanged: (v) =>
                          setState(() => _priority = v ?? 'normal'),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextField(
                      controller: _notesCtrl,
                      minLines: 2,
                      maxLines: 4,
                      decoration: const InputDecoration(
                        labelText: 'Observações (opcional)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    if (ctx?.capabilities.createForOthers == true &&
                        (ctx?.users.isNotEmpty ?? false)) ...[
                      DropdownButtonFormField<int>(
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Solicitante (Opcional)',
                          border: OutlineInputBorder(),
                        ),
                        initialValue: _selectedRequesterId,
                        items: [
                          const DropdownMenuItem<int>(
                            value: null,
                            child: Text('Eu mesmo'),
                          ),
                          ...ctx!.users.map((u) {
                            return DropdownMenuItem<int>(
                              value: u.id,
                              child: Text(
                                u.name,
                                overflow: TextOverflow.ellipsis,
                              ),
                            );
                          }),
                        ],
                        onChanged: (val) {
                          setState(() {
                            _selectedRequesterId = val;
                          });
                        },
                      ),
                      const SizedBox(height: AppSpacing.md),
                    ],
                    if (farms.length > 1) ...[
                      DropdownButtonFormField<int>(
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Fazenda',
                          border: OutlineInputBorder(),
                        ),
                        // ignore: deprecated_member_use
                        value: _selectedFarmId,
                        items: farms.map((f) {
                          return DropdownMenuItem<int>(
                            value: f.id,
                            child: Text(
                              f.name,
                              overflow: TextOverflow.ellipsis,
                            ),
                          );
                        }).toList(),
                        onChanged: (val) {
                          setState(() {
                            _selectedFarmId = val;
                            _selectedSectorId = null; // reset sector
                          });
                        },
                      ),
                      const SizedBox(height: AppSpacing.md),
                    ],
                    DropdownButtonFormField<int>(
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Setor',
                        border: OutlineInputBorder(),
                      ),
                      hint: const Text('Selecione'),
                      // ignore: deprecated_member_use
                      value: _selectedSectorId,
                      items: availableSectors.map((s) {
                        return DropdownMenuItem<int>(
                          value: s.id,
                          child: Text(s.name, overflow: TextOverflow.ellipsis),
                        );
                      }).toList(),
                      onChanged: (val) {
                        setState(() {
                          _selectedSectorId = val;
                        });
                      },
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Text('Itens', style: context.textStyles.titleLarge?.bold),
                    const SizedBox(height: AppSpacing.sm),
                    ..._items.asMap().entries.map((e) {
                      final i = e.key;
                      final item = e.value;
                      return Card(
                        margin: const EdgeInsets.only(bottom: AppSpacing.md),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadius.md),
                          side: const BorderSide(color: AppColors.brandBorder),
                        ),
                        elevation: 0,
                        child: Padding(
                          padding: AppSpacing.paddingMd,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'Item ${i + 1}',
                                    style: context.textStyles.titleMedium?.bold,
                                  ),
                                  if (_items.length > 1)
                                    IconButton(
                                      icon: const Icon(
                                        Icons.delete_outline,
                                        color: AppColors.error,
                                      ),
                                      onPressed: () => _removeItem(i),
                                    ),
                                ],
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              if (_products.isNotEmpty) ...[
                                DropdownButtonFormField<int?>(
                                  key: ValueKey('prod-$i-${item.productId}'),
                                  initialValue: item.productId,
                                  isExpanded: true,
                                  decoration: const InputDecoration(
                                    labelText: 'Produto do catálogo (opcional)',
                                    border: OutlineInputBorder(),
                                  ),
                                  items: [
                                    const DropdownMenuItem<int?>(
                                      value: null,
                                      child: Text('Item livre'),
                                    ),
                                    ..._products.map(
                                      (p) => DropdownMenuItem<int?>(
                                        value: p.id,
                                        child: Text(
                                          p.name,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ),
                                  ],
                                  onChanged: (val) {
                                    setState(() {
                                      item.productId = val;
                                      if (val != null) {
                                        final prod = _products
                                            .where((p) => p.id == val)
                                            .firstOrNull;
                                        if (prod != null) {
                                          if (item.description.text
                                              .trim()
                                              .isEmpty) {
                                            item.description.text = prod.name;
                                          }
                                          item.unit.text = prod.defaultUnit;
                                        }
                                      }
                                    });
                                  },
                                ),
                                const SizedBox(height: AppSpacing.sm),
                              ],
                              TextField(
                                controller: item.description,
                                textCapitalization:
                                    TextCapitalization.sentences,
                                minLines: 2,
                                maxLines: 5,
                                decoration: const InputDecoration(
                                  labelText: 'Descrição (Ex: Cano PVC)',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: item.quantity,
                                      decoration: const InputDecoration(
                                        labelText: 'Qtd.',
                                        border: OutlineInputBorder(),
                                      ),
                                      keyboardType: TextInputType.number,
                                    ),
                                  ),
                                  const SizedBox(width: AppSpacing.sm),
                                  Expanded(
                                    child: TextField(
                                      controller: item.unit,
                                      decoration: const InputDecoration(
                                        labelText: 'Unid.',
                                        hintText: 'ex: cx, kg',
                                        border: OutlineInputBorder(),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              DropdownButtonFormField<String>(
                                initialValue: item.priority,
                                decoration: const InputDecoration(
                                  labelText: 'Prioridade do item',
                                  border: OutlineInputBorder(),
                                ),
                                items: const [
                                  DropdownMenuItem(
                                    value: 'low',
                                    child: Text('Baixa'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'normal',
                                    child: Text('Padrão'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'high',
                                    child: Text('Alta'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'urgent',
                                    child: Text('Urgente'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'critical',
                                    child: Text('Crítica'),
                                  ),
                                ],
                                onChanged: (v) => setState(
                                  () => item.priority = v ?? 'normal',
                                ),
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              TextField(
                                controller: item.justification,
                                minLines: 1,
                                maxLines: 3,
                                decoration: const InputDecoration(
                                  labelText: 'Justificativa (opcional)',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                    TextButton.icon(
                      onPressed: _addItem,
                      icon: const Icon(Icons.add),
                      label: const Text('Adicionar Item'),
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.brandRed,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: AppSpacing.paddingMd,
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _submitting ? null : () => _submit(false),
                      style: OutlinedButton.styleFrom(
                        padding: AppSpacing.paddingMd,
                        side: const BorderSide(color: AppColors.brandRed),
                        foregroundColor: AppColors.brandRed,
                      ),
                      child: const Text('Salvar Rascunho'),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: _submitting ? null : () => _submit(true),
                      style: ElevatedButton.styleFrom(
                        padding: AppSpacing.paddingMd,
                        backgroundColor: AppColors.brandRed,
                        foregroundColor: AppColors.white,
                      ),
                      child: _submitting
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.white,
                              ),
                            )
                          : const Text('Enviar'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
