import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import 'package:morro_do_peo/components/error_banner.dart';
import 'package:morro_do_peo/components/responsive_body.dart';
import 'package:morro_do_peo/models/mobile_api_models.dart';
import 'package:morro_do_peo/services/mobile_api_client.dart';
import 'package:morro_do_peo/services/mobile_api_services.dart';
import 'package:morro_do_peo/state/app_session.dart';
import 'package:morro_do_peo/theme.dart';
import 'package:morro_do_peo/utils/connectivity.dart';

class CreateOccurrencePage extends StatefulWidget {
  const CreateOccurrencePage({super.key});

  @override
  State<CreateOccurrencePage> createState() => _CreateOccurrencePageState();
}

class _CreateOccurrencePageState extends State<CreateOccurrencePage> {
  bool _submitting = false;
  String? _error;

  final _title = TextEditingController();
  final _description = TextEditingController();
  final _location = TextEditingController();
  String _activity = 'other';
  int? _farmId;
  int? _territoryAreaId;
  int? _plotId;
  String _priority = 'normal';
  DateTime? _dueAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final session = context.read<AppSession>();
      if (session.territories == null && session.hasApiConfig) {
        session.refreshTerritories();
      }
    });
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _location.dispose();
    super.dispose();
  }

  Future<void> _pickDueAt() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
      initialDate: _dueAt ?? now,
    );
    if (date == null) return;
    if (!mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_dueAt ?? now),
    );
    if (time == null) return;
    setState(() {
      _dueAt = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
    });
  }

  String _formatIsoWithOffset(DateTime dt) {
    String two(int v) => v.toString().padLeft(2, '0');
    final local = dt.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = two(local.month);
    final d = two(local.day);
    final hh = two(local.hour);
    final mm = two(local.minute);
    final ss = two(local.second);
    final off = local.timeZoneOffset;
    final sign = off.isNegative ? '-' : '+';
    final offAbs = off.abs();
    final offH = two(offAbs.inHours);
    final offM = two(offAbs.inMinutes.remainder(60));
    return '$y-$m-${d}T$hh:$mm:$ss$sign$offH:$offM';
  }

  Future<void> _submit() async {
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

    // Creating requires a server-generated occurrence_id before attachments
    // can be linked to it, so — unlike completion/resolve/attachments —
    // this can't be deferred to the offline queue.
    if (!Connectivity.instance.isOnline) {
      setState(() {
        _submitting = false;
        _error =
            'Sem conexão. Conecte-se à internet para criar uma ocorrência.';
      });
      return;
    }

    final due = _dueAt;
    if (due == null) {
      setState(() {
        _submitting = false;
        _error = 'Informe um prazo para a ocorrência.';
      });
      return;
    }

    final loc = _location.text.trim();
    final payload = <String, dynamic>{
      'title': _title.text.trim(),
      'description': _description.text.trim(),
      'location': loc.isEmpty ? null : loc,
      'activity': _activity,
      if (_farmId != null) 'farm_id': _farmId,
      if (_territoryAreaId != null) 'territory_area_id': _territoryAreaId,
      if (_plotId != null) 'plot_id': _plotId,
      'priority': _priority,
      'due_at': _formatIsoWithOffset(due),
    };

    final client = session.createApiClient();
    final api = MobileApiServices(client: client);
    try {
      final created = await api.createOccurrence(
        employeeId: employeeId,
        idempotencyKey: const Uuid().v4(),
        payload: payload,
      );
      if (!mounted) return;
      final newId =
          (created['occurrence_id'] as num?)?.toString() ??
          (created['id'] as num?)?.toString() ??
          '';
      context.pop(newId.isNotEmpty ? newId : true);
    } on MobileApiException catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      debugPrint('Create occurrence failed: $e');
      setState(() => _error = 'Falha ao criar ocorrência.');
    } finally {
      client.dispose();
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final farms = context.watch<AppSession>().territories?.farms ?? const <TerritoryFarm>[];
    final selectedFarm = _farmId == null
        ? null
        : farms.where((f) => f.id == _farmId).firstOrNull;
    final areas = selectedFarm?.areas ?? const <TerritoryArea>[];
    final selectedArea = _territoryAreaId == null
        ? null
        : areas.where((a) => a.id == _territoryAreaId).firstOrNull;
    final plots = (selectedArea != null && selectedArea.plots.isNotEmpty)
        ? selectedArea.plots
        : (selectedFarm?.plots ?? const <TerritoryPlot>[]);
    final dueLabel = _dueAt == null
        ? 'Selecionar prazo'
        : 'Prazo: ${_dueAt!.toLocal().day.toString().padLeft(2, '0')}/${_dueAt!.toLocal().month.toString().padLeft(2, '0')}/${_dueAt!.toLocal().year} ${_dueAt!.toLocal().hour.toString().padLeft(2, '0')}:${_dueAt!.toLocal().minute.toString().padLeft(2, '0')}';

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, size: 28),
          onPressed: () => context.pop(),
        ),
        title: const Text('Nova ocorrência'),
      ),
      body: SafeArea(
        child: ResponsiveBody(
          maxWidth: 640,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if ((_error ?? '').trim().isNotEmpty) ...[
                  ErrorBanner(message: _error!),
                  const SizedBox(height: AppSpacing.md),
                ],
                TextField(
                  controller: _title,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(labelText: 'Título'),
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: _description,
                  textInputAction: TextInputAction.next,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(labelText: 'Descrição'),
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: _location,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(labelText: 'Local'),
                ),
                const SizedBox(height: AppSpacing.md),
                DropdownButtonFormField<String>(
                  initialValue: _activity,
                  items: const [
                    DropdownMenuItem(value: 'livestock', child: Text('Pecuária')),
                    DropdownMenuItem(value: 'agriculture', child: Text('Agricultura')),
                    DropdownMenuItem(value: 'administrative', child: Text('Administrativo')),
                    DropdownMenuItem(value: 'other', child: Text('Outro')),
                  ],
                  onChanged: (v) => setState(() => _activity = v ?? 'other'),
                  decoration: const InputDecoration(labelText: 'Atividade'),
                ),
                const SizedBox(height: AppSpacing.md),
                if (farms.isNotEmpty) ...[
                  DropdownButtonFormField<int?>(
                    key: ValueKey('farm-$_farmId'),
                    initialValue: _farmId,
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('Sem fazenda vinculada'),
                      ),
                      ...farms.map(
                        (f) => DropdownMenuItem<int?>(
                          value: f.id,
                          child: Text(f.name),
                        ),
                      ),
                    ],
                    onChanged: (v) => setState(() {
                      _farmId = v;
                      _territoryAreaId = null;
                      _plotId = null;
                    }),
                    decoration: const InputDecoration(labelText: 'Fazenda (opcional)'),
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                if (areas.isNotEmpty) ...[
                  DropdownButtonFormField<int?>(
                    key: ValueKey('area-$_farmId-$_territoryAreaId'),
                    initialValue: _territoryAreaId,
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('Sem área vinculada'),
                      ),
                      ...areas.map(
                        (a) => DropdownMenuItem<int?>(
                          value: a.id,
                          child: Text(a.name),
                        ),
                      ),
                    ],
                    onChanged: (v) => setState(() {
                      _territoryAreaId = v;
                      _plotId = null;
                    }),
                    decoration: const InputDecoration(labelText: 'Área / Setor (opcional)'),
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                if (plots.isNotEmpty) ...[
                  DropdownButtonFormField<int?>(
                    key: ValueKey('plot-$_farmId-$_territoryAreaId-$_plotId'),
                    initialValue: _plotId,
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('Sem talhão / pasto vinculado'),
                      ),
                      ...plots.map(
                        (p) => DropdownMenuItem<int?>(
                          value: p.id,
                          child: Text(p.name),
                        ),
                      ),
                    ],
                    onChanged: (v) => setState(() => _plotId = v),
                    decoration: const InputDecoration(labelText: 'Talhão / Pasto (opcional)'),
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                DropdownButtonFormField<String>(
                  initialValue: _priority,
                  items: const [
                    DropdownMenuItem(value: 'low', child: Text('Baixa')),
                    DropdownMenuItem(value: 'normal', child: Text('Padrão')),
                    DropdownMenuItem(value: 'high', child: Text('Crítico')),
                    DropdownMenuItem(value: 'urgent', child: Text('Urgente')),
                  ],
                  onChanged: (v) => setState(() => _priority = v ?? 'normal'),
                  decoration: const InputDecoration(labelText: 'Prioridade'),
                ),
                const SizedBox(height: AppSpacing.md),
                OutlinedButton.icon(
                  onPressed: _submitting ? null : _pickDueAt,
                  icon: Icon(Icons.event, color: theme.colorScheme.primary),
                  label: Text(dueLabel, overflow: TextOverflow.ellipsis),
                ),
                const SizedBox(height: AppSpacing.lg),
                SizedBox(
                  height: 60,
                  child: FilledButton.icon(
                    onPressed: _submitting ? null : _submit,
                    style: FilledButton.styleFrom(
                      backgroundColor: theme.colorScheme.primary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.xl),
                      ),
                    ),
                    icon: _submitting
                        ? SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: theme.colorScheme.onPrimary,
                            ),
                          )
                        : Icon(Icons.send, color: theme.colorScheme.onPrimary),
                    label: Text(
                      'Criar ocorrência',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: theme.colorScheme.onPrimary,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
