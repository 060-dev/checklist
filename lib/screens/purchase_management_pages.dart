import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import 'package:morro_do_peo/components/error_banner.dart';
import 'package:morro_do_peo/components/responsive_body.dart';
import 'package:morro_do_peo/models/purchase_models.dart';
import 'package:morro_do_peo/services/mobile_api_client.dart';
import 'package:morro_do_peo/services/mobile_api_services.dart';
import 'package:morro_do_peo/state/app_session.dart';
import 'package:morro_do_peo/theme.dart';

class PurchaseHistoryPage extends StatefulWidget {
  const PurchaseHistoryPage({super.key});

  @override
  State<PurchaseHistoryPage> createState() => _PurchaseHistoryPageState();
}

class _PurchaseHistoryPageState extends State<PurchaseHistoryPage> {
  final _searchCtrl = TextEditingController();
  bool _loading = true;
  String? _error;
  List<PurchaseHistoryItem> _items = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final session = context.read<AppSession>();
    final client = session.createApiClient();
    final api = MobileApiServices(client: client);
    try {
      final list = await api.listPurchaseHistory(search: _searchCtrl.text);
      if (!mounted) return;
      setState(() {
        _items = list;
        _loading = false;
      });
    } on MobileApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Falha ao carregar histórico de compras.';
        _loading = false;
      });
    } finally {
      client.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Histórico de Compras')),
      body: ResponsiveBody(
        child: Padding(
          padding: AppSpacing.paddingMd,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchCtrl,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) => _load(),
                      decoration: const InputDecoration(
                        labelText: 'Buscar produto ou descrição',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.search),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  FilledButton(
                    onPressed: _loading ? null : _load,
                    child: const Text('Filtrar'),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              if (_error != null) ErrorBanner(message: _error!, onRetry: _load),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _items.isEmpty
                        ? const Center(
                            child: Text('Nenhum registro de compra encontrado.'),
                          )
                        : RefreshIndicator(
                            onRefresh: _load,
                            child: ListView.separated(
                              itemCount: _items.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: AppSpacing.sm),
                              itemBuilder: (context, index) {
                                final item = _items[index];
                                return Card(
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.md,
                                    ),
                                    side: const BorderSide(
                                      color: AppColors.brandBorder,
                                    ),
                                  ),
                                  child: Padding(
                                    padding: AppSpacing.paddingMd,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          item.description,
                                          style: context
                                              .textStyles
                                              .titleMedium
                                              ?.bold,
                                        ),
                                        const SizedBox(height: AppSpacing.xs),
                                        Text(
                                          '${item.purchaseCount} compra(s) · Qtd. total: ${item.totalQuantity} ${item.unit}',
                                          style: context.textStyles.bodySmall
                                              ?.withColor(
                                                AppColors.textSecondary,
                                              ),
                                        ),
                                        const SizedBox(height: AppSpacing.xs),
                                        Text(
                                          'Preço médio: R\$ ${item.averageUnitPrice} · Total gasto: R\$ ${item.totalSpent}',
                                          style: context.textStyles.bodyMedium,
                                        ),
                                        if (item.lastPurchaseOn != null) ...[
                                          const SizedBox(height: AppSpacing.xs),
                                          Text(
                                            'Última compra: ${item.lastPurchaseOn}',
                                            style: context.textStyles.bodySmall,
                                          ),
                                        ],
                                        if (item.suppliers.isNotEmpty) ...[
                                          const SizedBox(height: AppSpacing.sm),
                                          Wrap(
                                            spacing: 6,
                                            runSpacing: 6,
                                            children: item.suppliers
                                                .map(
                                                  (s) => Chip(
                                                    label: Text(s),
                                                    visualDensity:
                                                        VisualDensity.compact,
                                                  ),
                                                )
                                                .toList(),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class PurchaseProductsPage extends StatefulWidget {
  const PurchaseProductsPage({super.key});

  @override
  State<PurchaseProductsPage> createState() => _PurchaseProductsPageState();
}

class _PurchaseProductsPageState extends State<PurchaseProductsPage> {
  bool _loading = true;
  String? _error;
  List<PurchaseProduct> _products = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final session = context.read<AppSession>();
    final client = session.createApiClient();
    final api = MobileApiServices(client: client);
    try {
      final list = await api.listProducts(includeInactive: true);
      if (!mounted) return;
      setState(() {
        _products = list;
        _loading = false;
      });
    } on MobileApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Falha ao carregar catálogo de produtos.';
        _loading = false;
      });
    } finally {
      client.dispose();
    }
  }

  Future<void> _openEditor([PurchaseProduct? existing]) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final skuCtrl = TextEditingController(text: existing?.sku ?? '');
    final unitCtrl = TextEditingController(
      text: existing?.defaultUnit ?? 'un',
    );
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    var isActive = existing?.isActive ?? true;
    try {
      final saved = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: Text(existing == null ? 'Novo Produto' : 'Editar Produto'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(labelText: 'Nome *'),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    controller: unitCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Unidade padrão *',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    controller: skuCtrl,
                    decoration: const InputDecoration(labelText: 'SKU'),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    controller: descCtrl,
                    minLines: 2,
                    maxLines: 3,
                    decoration: const InputDecoration(labelText: 'Descrição'),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Ativo'),
                    value: isActive,
                    onChanged: (v) => setDialogState(() => isActive = v),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () {
                  if (nameCtrl.text.trim().length < 2 ||
                      unitCtrl.text.trim().isEmpty) {
                    return;
                  }
                  Navigator.of(dialogContext).pop(true);
                },
                child: const Text('Salvar'),
              ),
            ],
          ),
        ),
      );
      if (saved != true || !mounted) return;
      final session = context.read<AppSession>();
      final client = session.createApiClient();
      final api = MobileApiServices(client: client);
      try {
        final payload = <String, dynamic>{
          'name': nameCtrl.text.trim(),
          'default_unit': unitCtrl.text.trim(),
          'sku': skuCtrl.text.trim().isEmpty ? null : skuCtrl.text.trim(),
          'description':
              descCtrl.text.trim().isEmpty ? null : descCtrl.text.trim(),
          'is_active': isActive,
        };
        if (existing == null) {
          await api.createProduct(
            payload: payload,
            idempotencyKey: const Uuid().v4(),
          );
        } else {
          await api.updateProduct(
            productId: existing.id,
            payload: payload,
            idempotencyKey: const Uuid().v4(),
          );
        }
        if (!mounted) return;
        await _load();
      } on MobileApiException catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      } finally {
        client.dispose();
      }
    } finally {
      nameCtrl.dispose();
      skuCtrl.dispose();
      unitCtrl.dispose();
      descCtrl.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final canEdit = context.watch<AppSession>().purchaseCapabilities.manageCatalogs;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Catálogo de Produtos')),
      floatingActionButton: canEdit
          ? FloatingActionButton(
              backgroundColor: AppColors.brandRed,
              foregroundColor: AppColors.white,
              onPressed: () => _openEditor(),
              child: const Icon(Icons.add),
            )
          : null,
      body: ResponsiveBody(
        child: Padding(
          padding: AppSpacing.paddingMd,
          child: Column(
            children: [
              if (_error != null) ErrorBanner(message: _error!, onRetry: _load),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _products.isEmpty
                        ? const Center(child: Text('Nenhum produto cadastrado.'))
                        : RefreshIndicator(
                            onRefresh: _load,
                            child: ListView.separated(
                              itemCount: _products.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: AppSpacing.sm),
                              itemBuilder: (context, index) {
                                final p = _products[index];
                                return Card(
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.md,
                                    ),
                                    side: const BorderSide(
                                      color: AppColors.brandBorder,
                                    ),
                                  ),
                                  child: ListTile(
                                    title: Text(
                                      p.name,
                                      style: context
                                          .textStyles
                                          .titleMedium
                                          ?.bold,
                                    ),
                                    subtitle: Text(
                                      'Unidade: ${p.defaultUnit}${p.sku != null && p.sku!.isNotEmpty ? ' · SKU: ${p.sku}' : ''}${p.isActive ? '' : ' · Inativo'}',
                                    ),
                                    trailing: canEdit
                                        ? IconButton(
                                            icon: const Icon(Icons.edit_outlined),
                                            onPressed: () => _openEditor(p),
                                          )
                                        : null,
                                  ),
                                );
                              },
                            ),
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class PurchaseSuppliersPage extends StatefulWidget {
  const PurchaseSuppliersPage({super.key});

  @override
  State<PurchaseSuppliersPage> createState() => _PurchaseSuppliersPageState();
}

class _PurchaseSuppliersPageState extends State<PurchaseSuppliersPage> {
  bool _loading = true;
  String? _error;
  List<Supplier> _suppliers = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final session = context.read<AppSession>();
    final client = session.createApiClient();
    final api = MobileApiServices(client: client);
    try {
      final list = await api.listSuppliers(includeInactive: true);
      if (!mounted) return;
      setState(() {
        _suppliers = list;
        _loading = false;
      });
    } on MobileApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Falha ao carregar fornecedores.';
        _loading = false;
      });
    } finally {
      client.dispose();
    }
  }

  Future<void> _openEditor([Supplier? existing]) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final taxCtrl = TextEditingController(text: existing?.taxId ?? '');
    final contactCtrl = TextEditingController(
      text: existing?.contactName ?? '',
    );
    final emailCtrl = TextEditingController(text: existing?.email ?? '');
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');
    var isActive = existing?.isActive ?? true;
    try {
      final saved = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: Text(
              existing == null ? 'Novo Fornecedor' : 'Editar Fornecedor',
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(labelText: 'Nome *'),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    controller: taxCtrl,
                    decoration: const InputDecoration(labelText: 'CNPJ / CPF'),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    controller: contactCtrl,
                    decoration: const InputDecoration(labelText: 'Contato'),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    controller: emailCtrl,
                    decoration: const InputDecoration(labelText: 'E-mail'),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    controller: phoneCtrl,
                    decoration: const InputDecoration(labelText: 'Telefone'),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    controller: notesCtrl,
                    minLines: 2,
                    maxLines: 3,
                    decoration: const InputDecoration(labelText: 'Observações'),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Ativo'),
                    value: isActive,
                    onChanged: (v) => setDialogState(() => isActive = v),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () {
                  if (nameCtrl.text.trim().length < 2) return;
                  Navigator.of(dialogContext).pop(true);
                },
                child: const Text('Salvar'),
              ),
            ],
          ),
        ),
      );
      if (saved != true || !mounted) return;
      final session = context.read<AppSession>();
      final client = session.createApiClient();
      final api = MobileApiServices(client: client);
      try {
        final payload = <String, dynamic>{
          'name': nameCtrl.text.trim(),
          'tax_id': taxCtrl.text.trim().isEmpty ? null : taxCtrl.text.trim(),
          'contact_name':
              contactCtrl.text.trim().isEmpty ? null : contactCtrl.text.trim(),
          'email':
              emailCtrl.text.trim().isEmpty ? null : emailCtrl.text.trim(),
          'phone':
              phoneCtrl.text.trim().isEmpty ? null : phoneCtrl.text.trim(),
          'notes':
              notesCtrl.text.trim().isEmpty ? null : notesCtrl.text.trim(),
          'is_active': isActive,
        };
        if (existing == null) {
          await api.createSupplier(
            payload: payload,
            idempotencyKey: const Uuid().v4(),
          );
        } else {
          await api.updateSupplier(
            supplierId: existing.id,
            payload: payload,
            idempotencyKey: const Uuid().v4(),
          );
        }
        if (!mounted) return;
        await _load();
      } on MobileApiException catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      } finally {
        client.dispose();
      }
    } finally {
      nameCtrl.dispose();
      taxCtrl.dispose();
      contactCtrl.dispose();
      emailCtrl.dispose();
      phoneCtrl.dispose();
      notesCtrl.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final canEdit = context.watch<AppSession>().purchaseCapabilities.manageCatalogs;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Fornecedores')),
      floatingActionButton: canEdit
          ? FloatingActionButton(
              backgroundColor: AppColors.brandRed,
              foregroundColor: AppColors.white,
              onPressed: () => _openEditor(),
              child: const Icon(Icons.add),
            )
          : null,
      body: ResponsiveBody(
        child: Padding(
          padding: AppSpacing.paddingMd,
          child: Column(
            children: [
              if (_error != null) ErrorBanner(message: _error!, onRetry: _load),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _suppliers.isEmpty
                        ? const Center(
                            child: Text('Nenhum fornecedor cadastrado.'),
                          )
                        : RefreshIndicator(
                            onRefresh: _load,
                            child: ListView.separated(
                              itemCount: _suppliers.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: AppSpacing.sm),
                              itemBuilder: (context, index) {
                                final s = _suppliers[index];
                                final details = [
                                  if ((s.taxId ?? '').isNotEmpty) s.taxId!,
                                  if ((s.contactName ?? '').isNotEmpty)
                                    s.contactName!,
                                  if ((s.phone ?? '').isNotEmpty) s.phone!,
                                  if (!s.isActive) 'Inativo',
                                ].join(' · ');
                                return Card(
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.md,
                                    ),
                                    side: const BorderSide(
                                      color: AppColors.brandBorder,
                                    ),
                                  ),
                                  child: ListTile(
                                    title: Text(
                                      s.name,
                                      style: context
                                          .textStyles
                                          .titleMedium
                                          ?.bold,
                                    ),
                                    subtitle: details.isEmpty
                                        ? null
                                        : Text(details),
                                    trailing: canEdit
                                        ? IconButton(
                                            icon: const Icon(Icons.edit_outlined),
                                            onPressed: () => _openEditor(s),
                                          )
                                        : null,
                                  ),
                                );
                              },
                            ),
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class PurchaseApprovalRulesPage extends StatefulWidget {
  const PurchaseApprovalRulesPage({super.key});

  @override
  State<PurchaseApprovalRulesPage> createState() =>
      _PurchaseApprovalRulesPageState();
}

class _PurchaseApprovalRulesPageState extends State<PurchaseApprovalRulesPage> {
  bool _loading = true;
  String? _error;
  List<PurchaseApprovalRule> _rules = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final session = context.read<AppSession>();
    final client = session.createApiClient();
    final api = MobileApiServices(client: client);
    try {
      final list = await api.listApprovalRules();
      if (!mounted) return;
      setState(() {
        _rules = list;
        _loading = false;
      });
    } on MobileApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Falha ao carregar regras de aprovação.';
        _loading = false;
      });
    } finally {
      client.dispose();
    }
  }

  Future<void> _openEditor([PurchaseApprovalRule? existing]) async {
    final users = context.read<AppSession>().purchaseContext?.users ?? const [];
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final minCtrl = TextEditingController(text: existing?.minValue ?? '0');
    final maxCtrl = TextEditingController(text: existing?.maxValue ?? '');
    final reqCtrl = TextEditingController(
      text: (existing?.requiredApprovals ?? 1).toString(),
    );
    final slaCtrl = TextEditingController(
      text: (existing?.slaHours ?? 24).toString(),
    );
    final tolCtrl = TextEditingController(
      text: existing?.priceTolerancePercent ?? '10',
    );
    var priority = existing?.priority;
    var mode = existing?.mode ?? 'sequential';
    var autoApproveRecurring = existing?.autoApproveRecurring ?? false;
    var isActive = existing?.isActive ?? true;
    final selectedApprovers = Set<int>.from(existing?.approverUserIds ?? const []);
    try {
      final saved = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: Text(
              existing == null ? 'Nova Regra de Aprovação' : 'Editar Regra',
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(labelText: 'Nome *'),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  DropdownButtonFormField<String?>(
                    initialValue: priority,
                    decoration: const InputDecoration(labelText: 'Prioridade'),
                    items: const [
                      DropdownMenuItem(value: null, child: Text('Qualquer')),
                      DropdownMenuItem(value: 'low', child: Text('Baixa')),
                      DropdownMenuItem(value: 'normal', child: Text('Padrão')),
                      DropdownMenuItem(value: 'high', child: Text('Alta')),
                      DropdownMenuItem(value: 'urgent', child: Text('Urgente')),
                      DropdownMenuItem(
                        value: 'critical',
                        child: Text('Crítica'),
                      ),
                    ],
                    onChanged: (v) => setDialogState(() => priority = v),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  DropdownButtonFormField<String>(
                    initialValue: mode,
                    decoration: const InputDecoration(labelText: 'Modo'),
                    items: const [
                      DropdownMenuItem(
                        value: 'sequential',
                        child: Text('Sequencial'),
                      ),
                      DropdownMenuItem(
                        value: 'parallel',
                        child: Text('Paralelo'),
                      ),
                    ],
                    onChanged: (v) =>
                        setDialogState(() => mode = v ?? 'sequential'),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: minCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Valor mín.',
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: TextField(
                          controller: maxCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Valor máx.',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: reqCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Aprovações req.',
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: TextField(
                          controller: slaCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'SLA (horas)',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    controller: tolCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Tolerância de preço (%)',
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Aprovar recorrentes automaticamente'),
                    value: autoApproveRecurring,
                    onChanged: (v) =>
                        setDialogState(() => autoApproveRecurring = v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Ativa'),
                    value: isActive,
                    onChanged: (v) => setDialogState(() => isActive = v),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  const Text(
                    'Aprovadores *',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  ...users.map(
                    (u) => CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(u.name),
                      value: selectedApprovers.contains(u.id),
                      onChanged: (checked) => setDialogState(() {
                        if (checked == true) {
                          selectedApprovers.add(u.id);
                        } else {
                          selectedApprovers.remove(u.id);
                        }
                      }),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () {
                  if (nameCtrl.text.trim().length < 2 ||
                      selectedApprovers.isEmpty) {
                    return;
                  }
                  Navigator.of(dialogContext).pop(true);
                },
                child: const Text('Salvar'),
              ),
            ],
          ),
        ),
      );
      if (saved != true || !mounted) return;
      final session = context.read<AppSession>();
      final client = session.createApiClient();
      final api = MobileApiServices(client: client);
      try {
        final payload = <String, dynamic>{
          'name': nameCtrl.text.trim(),
          if (priority != null) 'priority': priority,
          'min_value': minCtrl.text.trim().isEmpty ? '0' : minCtrl.text.trim(),
          'max_value': maxCtrl.text.trim().isEmpty ? null : maxCtrl.text.trim(),
          'mode': mode,
          'required_approvals': int.tryParse(reqCtrl.text.trim()) ?? 1,
          'approver_user_ids': selectedApprovers.toList(),
          'auto_approve_recurring': autoApproveRecurring,
          'price_tolerance_percent':
              tolCtrl.text.trim().isEmpty ? '10' : tolCtrl.text.trim(),
          'sla_hours': int.tryParse(slaCtrl.text.trim()) ?? 24,
          'is_active': isActive,
        };
        if (existing == null) {
          await api.createApprovalRule(
            payload: payload,
            idempotencyKey: const Uuid().v4(),
          );
        } else {
          await api.updateApprovalRule(
            ruleId: existing.id,
            payload: payload,
            idempotencyKey: const Uuid().v4(),
          );
        }
        if (!mounted) return;
        await _load();
      } on MobileApiException catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      } finally {
        client.dispose();
      }
    } finally {
      nameCtrl.dispose();
      minCtrl.dispose();
      maxCtrl.dispose();
      reqCtrl.dispose();
      slaCtrl.dispose();
      tolCtrl.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final canEdit =
        context.watch<AppSession>().purchaseCapabilities.configureApprovals;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Regras de Aprovação')),
      floatingActionButton: canEdit
          ? FloatingActionButton(
              backgroundColor: AppColors.brandRed,
              foregroundColor: AppColors.white,
              onPressed: () => _openEditor(),
              child: const Icon(Icons.add),
            )
          : null,
      body: ResponsiveBody(
        child: Padding(
          padding: AppSpacing.paddingMd,
          child: Column(
            children: [
              if (_error != null) ErrorBanner(message: _error!, onRetry: _load),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _rules.isEmpty
                        ? const Center(
                            child: Text('Nenhuma regra de aprovação cadastrada.'),
                          )
                        : RefreshIndicator(
                            onRefresh: _load,
                            child: ListView.separated(
                              itemCount: _rules.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: AppSpacing.sm),
                              itemBuilder: (context, index) {
                                final r = _rules[index];
                                return Card(
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.md,
                                    ),
                                    side: const BorderSide(
                                      color: AppColors.brandBorder,
                                    ),
                                  ),
                                  child: ListTile(
                                    title: Text(
                                      r.name,
                                      style: context
                                          .textStyles
                                          .titleMedium
                                          ?.bold,
                                    ),
                                    subtitle: Text(
                                      'Modo: ${r.mode} · Mín R\$ ${r.minValue}${r.maxValue != null ? ' · Máx R\$ ${r.maxValue}' : ''} · SLA ${r.slaHours}h${r.isActive ? '' : ' · Inativa'}',
                                    ),
                                    trailing: canEdit
                                        ? IconButton(
                                            icon: const Icon(Icons.edit_outlined),
                                            onPressed: () => _openEditor(r),
                                          )
                                        : null,
                                  ),
                                );
                              },
                            ),
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class PurchaseAccessProfilesPage extends StatefulWidget {
  const PurchaseAccessProfilesPage({super.key});

  @override
  State<PurchaseAccessProfilesPage> createState() =>
      _PurchaseAccessProfilesPageState();
}

class _PurchaseAccessProfilesPageState
    extends State<PurchaseAccessProfilesPage> {
  bool _loading = true;
  String? _error;
  List<PurchaseAccessProfile> _profiles = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final session = context.read<AppSession>();
    final client = session.createApiClient();
    final api = MobileApiServices(client: client);
    try {
      final list = await api.listPurchaseAccessProfiles();
      if (!mounted) return;
      setState(() {
        _profiles = list;
        _loading = false;
      });
    } on MobileApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Falha ao carregar perfis de acesso.';
        _loading = false;
      });
    } finally {
      client.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Perfis de Acesso')),
      body: ResponsiveBody(
        child: Padding(
          padding: AppSpacing.paddingMd,
          child: Column(
            children: [
              if (_error != null) ErrorBanner(message: _error!, onRetry: _load),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _profiles.isEmpty
                        ? const Center(
                            child: Text('Nenhum perfil de acesso retornado.'),
                          )
                        : RefreshIndicator(
                            onRefresh: _load,
                            child: ListView.separated(
                              itemCount: _profiles.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: AppSpacing.sm),
                              itemBuilder: (context, index) {
                                final prof = _profiles[index];
                                return Card(
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.md,
                                    ),
                                    side: const BorderSide(
                                      color: AppColors.brandBorder,
                                    ),
                                  ),
                                  child: Padding(
                                    padding: AppSpacing.paddingMd,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                prof.label.isNotEmpty
                                                    ? prof.label
                                                    : prof.role,
                                                style: context
                                                    .textStyles
                                                    .titleMedium
                                                    ?.bold,
                                              ),
                                            ),
                                            Chip(
                                              label: Text(prof.role),
                                              visualDensity:
                                                  VisualDensity.compact,
                                            ),
                                          ],
                                        ),
                                        if (prof.description.isNotEmpty) ...[
                                          const SizedBox(height: AppSpacing.xs),
                                          Text(
                                            prof.description,
                                            style: context.textStyles.bodyMedium,
                                          ),
                                        ],
                                        if (prof.permissions.isNotEmpty) ...[
                                          const SizedBox(height: AppSpacing.sm),
                                          Text(
                                            'Permissões',
                                            style: context
                                                .textStyles
                                                .labelMedium
                                                ?.bold,
                                          ),
                                          const SizedBox(height: AppSpacing.xs),
                                          Wrap(
                                            spacing: 6,
                                            runSpacing: 6,
                                            children: prof.permissions
                                                .map(
                                                  (p) => Chip(
                                                    label: Text(p),
                                                    backgroundColor:
                                                        AppColors.successLight,
                                                    visualDensity:
                                                        VisualDensity.compact,
                                                  ),
                                                )
                                                .toList(),
                                          ),
                                        ],
                                        if (prof.restrictions.isNotEmpty) ...[
                                          const SizedBox(height: AppSpacing.sm),
                                          Text(
                                            'Restrições',
                                            style: context
                                                .textStyles
                                                .labelMedium
                                                ?.bold,
                                          ),
                                          const SizedBox(height: AppSpacing.xs),
                                          Wrap(
                                            spacing: 6,
                                            runSpacing: 6,
                                            children: prof.restrictions
                                                .map(
                                                  (r) => Chip(
                                                    label: Text(r),
                                                    backgroundColor:
                                                        AppColors.warningLight,
                                                    visualDensity:
                                                        VisualDensity.compact,
                                                  ),
                                                )
                                                .toList(),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
