import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import 'package:morro_do_peo/components/error_banner.dart';
import 'package:morro_do_peo/components/responsive_body.dart';
import 'package:morro_do_peo/components/sync_indicator.dart';
import 'package:morro_do_peo/models/mobile_api_models.dart';
import 'package:morro_do_peo/services/local_cache_service.dart';
import 'package:morro_do_peo/services/mobile_api_client.dart';
import 'package:morro_do_peo/services/mobile_api_services.dart';
import 'package:morro_do_peo/state/app_session.dart';
import 'package:morro_do_peo/theme.dart';

class TodayPage extends StatefulWidget {
  const TodayPage({super.key});

  @override
  State<TodayPage> createState() => _TodayPageState();
}

class _TodayPageState extends State<TodayPage> {
  static const String _scope = 'today';

  bool _loading = true;
  String? _error;
  List<ExecutionSummary> _items = const [];
  List<ChecklistContributionSummary> _contributions = const [];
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
        _items = const [];
        _error = 'Selecione seu nome novamente.';
      });
      return;
    }

    final client = session.createApiClient();
    final api = MobileApiServices(client: client);
    try {
      // The "today" boundary follows the device's local calendar day.
      final ymd = DateFormat('yyyy-MM-dd').format(DateTime.now().toLocal());
      final res = await api.listExecutions(
        employeeId: employeeId,
        dateFrom: ymd,
        dateTo: ymd,
        order: 'due_asc',
        pageSize: 100,
      );

      final items = res.items;
      items.sort(
        (a, b) => _statusRank(a.status).compareTo(_statusRank(b.status)),
      );
      List<ChecklistContributionSummary> contributions = const [];
      try {
        contributions = await api.listMyContributions();
      } catch (_) {
        // Best-effort: contributions may be unavailable on older servers.
      }
      unawaited(
        LocalCacheService.instance.saveExecutions(
          employeeId,
          items,
          scope: _scope,
        ),
      );

      setState(() {
        _items = items;
        _contributions = contributions;
        _fromCache = false;
        _loading = false;
      });
    } on MobileApiException catch (e) {
      await _fallBackToCache(employeeId, e.message);
    } catch (_) {
      await _fallBackToCache(employeeId, 'Falha ao carregar.');
    } finally {
      client.dispose();
    }
  }

  Future<void> _fallBackToCache(String employeeId, String errorMessage) async {
    final cached = await LocalCacheService.instance.getExecutions(
      employeeId,
      scope: _scope,
    );
    if (cached == null) {
      setState(() {
        _error = errorMessage;
        _items = const [];
        _fromCache = false;
        _loading = false;
      });
      return;
    }
    final items = List<ExecutionSummary>.from(cached.items)
      ..sort((a, b) => _statusRank(a.status).compareTo(_statusRank(b.status)));
    setState(() {
      _items = items;
      _fromCache = true;
      _error = null;
      _loading = false;
    });
  }

  int _statusRank(String status) {
    switch (status) {
      case 'overdue':
        return 0;
      case 'unassigned':
      case 'pending':
        return 1;
      case 'in_progress':
        return 2;
      case 'completed':
        return 3;
      default:
        return 9;
    }
  }

  Future<void> _openFloatingChecklistsSheet() async {
    final session = context.read<AppSession>();
    if (!session.hasApiConfig) return;

    final client = session.createApiClient();
    final api = MobileApiServices(client: client);
    List<FloatingChecklistTemplate> templates;
    try {
      templates = await api.listFloatingChecklists();
    } catch (e) {
      client.dispose();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erro ao carregar checklists avulsos: $e')),
      );
      return;
    }

    if (!mounted) {
      client.dispose();
      return;
    }

    if (templates.isEmpty) {
      client.dispose();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nenhum checklist avulso disponível.')),
      );
      return;
    }

    final locationCtrl = TextEditingController();
    FloatingChecklistTemplate? selected = templates.first;
    var starting = false;

    final startedExecution = await showModalBottomSheet<ExecutionSummary>(
      context: context,
      isScrollControlled: true,
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (sheetCtx, setSheetState) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.lg,
                AppSpacing.lg,
                MediaQuery.viewInsetsOf(sheetCtx).bottom + AppSpacing.lg,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Iniciar checklist avulso',
                    style: Theme.of(sheetCtx).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  DropdownButtonFormField<int>(
                    isExpanded: true,
                    initialValue: selected?.id,
                    decoration: const InputDecoration(labelText: 'Checklist'),
                    items: templates
                        .map(
                          (t) => DropdownMenuItem<int>(
                            value: t.id,
                            child: Text(t.title, overflow: TextOverflow.ellipsis),
                          ),
                        )
                        .toList(),
                    onChanged: starting
                        ? null
                        : (val) {
                            setSheetState(() {
                              selected = templates
                                  .where((t) => t.id == val)
                                  .firstOrNull;
                            });
                          },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextField(
                    controller: locationCtrl,
                    enabled: !starting,
                    decoration: const InputDecoration(
                      labelText: 'Local (opcional)',
                      hintText: 'Ex: Curral 2',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  FilledButton.icon(
                    onPressed: (starting || selected == null)
                        ? null
                        : () async {
                            setSheetState(() => starting = true);
                            try {
                              final exec = await api.startFloatingChecklist(
                                checklistId: selected!.id.toString(),
                                location: locationCtrl.text.trim(),
                                idempotencyKey: const Uuid().v4(),
                              );
                              if (!sheetCtx.mounted) return;
                              Navigator.pop(sheetCtx, exec);
                            } catch (e) {
                              if (!sheetCtx.mounted) return;
                              setSheetState(() => starting = false);
                              ScaffoldMessenger.of(sheetCtx).showSnackBar(
                                SnackBar(
                                  content: Text('Erro ao iniciar: $e'),
                                ),
                              );
                            }
                          },
                    icon: starting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.play_arrow),
                    label: const Text('Iniciar agora'),
                  ),
                ],
              ),
            );
          },
        );
      },
    );

    locationCtrl.dispose();
    client.dispose();

    if (startedExecution != null && mounted) {
      final res = await context.push(
        '/api/executions/${startedExecution.executionId}',
      );
      if (res == true) await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: ResponsiveBody(
        maxWidth: 780,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _openFloatingChecklistsSheet,
                        icon: const Icon(Icons.add_task_rounded, size: 18),
                        label: const Text('Checklist avulso'),
                      ),
                    ],
                  ),
                  if ((_error ?? '').trim().isNotEmpty) ...[
                    ErrorBanner(message: _error!, onRetry: _load),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  if (_fromCache) ...[
                    const SizedBox(height: AppSpacing.sm),
                    const OfflineIndicator(pendingCount: 0),
                  ],
                  if (_contributions.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      'Colaborações',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    for (final c in _contributions) ...[
                      Card(
                        margin: const EdgeInsets.only(bottom: AppSpacing.xs),
                        child: ListTile(
                          leading: Icon(
                            Icons.group_outlined,
                            color: theme.colorScheme.primary,
                          ),
                          title: Text(
                            c.title,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          subtitle: (c.location ?? '').trim().isNotEmpty
                              ? Text(c.location!)
                              : null,
                          trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                          onTap: c.executionId.isEmpty
                              ? null
                              : () async {
                                  final res = await context.push(
                                    '/api/executions/${c.executionId}',
                                  );
                                  if (res == true) await _load();
                                },
                        ),
                      ),
                    ],
                  ],
                  const SizedBox(height: AppSpacing.sm),
                  if (_items.isEmpty)
                    Expanded(
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.check_circle_outline,
                              size: 54,
                              color: theme.colorScheme.primary,
                            ),
                            const SizedBox(height: AppSpacing.md),
                            Text(
                              'Nenhum checklist para hoje',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            FilledButton.icon(
                              onPressed: _load,
                              icon: Icon(
                                Icons.refresh,
                                color: theme.colorScheme.onPrimary,
                              ),
                              label: Text(
                                'Atualizar',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w900,
                                  color: theme.colorScheme.onPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    Expanded(
                      child: RefreshIndicator(
                        onRefresh: _load,
                        child: ListView.separated(
                          itemCount: _items.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: AppSpacing.md),
                          itemBuilder: (context, i) {
                            final it = _items[i];
                            return _ExecutionCard(
                              item: it,
                              onTap: () async {
                                final res = await context.push(
                                  '/api/executions/${it.executionId}',
                                );
                                if (res == true) await _load();
                              },
                            );
                          },
                        ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}

class _ExecutionCard extends StatelessWidget {
  final ExecutionSummary item;
  final VoidCallback onTap;
  const _ExecutionCard({required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status = item.status;

    final timeText = (status != 'completed' && item.dueAt != null)
        ? DateFormat('HH:mm').format(item.dueAt!.toLocal())
        : null;

    final scheduledDateText = item.scheduledFor != null
        ? DateFormat('dd/MM').format(item.scheduledFor!.toLocal())
        : null;

    final (Color iconBg, Color iconFg, IconData statusIcon) = switch (status) {
      'completed' when item.completionStatus == 'completed_late' => (
        AppColors.warningLight,
        AppColors.warning,
        Icons.timer_off_rounded,
      ),
      'completed' => (
        AppColors.successLight,
        AppColors.success,
        Icons.check_circle_rounded,
      ),
      'overdue' => (
        AppColors.errorLight,
        AppColors.error,
        Icons.warning_rounded,
      ),
      'in_progress' => (
        AppColors.infoLight,
        AppColors.info,
        Icons.play_circle_filled_rounded,
      ),
      'unassigned' => (
        AppColors.surfaceVariant,
        AppColors.textSecondary,
        Icons.person_outline_rounded,
      ),
      _ => (
        theme.colorScheme.primary.withValues(alpha: 0.12),
        theme.colorScheme.primary,
        Icons.assignment_outlined,
      ),
    };

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        constraints: const BoxConstraints(minHeight: 64),
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          color: theme.colorScheme.primary.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(AppRadius.xl),
          border: Border.all(
            color: theme.colorScheme.primary.withValues(alpha: 0.22),
            width: 2,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(AppRadius.lg),
              ),
              child: Icon(statusIcon, color: iconFg, size: 24),
            ),
            const SizedBox(width: AppSpacing.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  if ((item.location ?? '').trim().isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      item.location!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  if (timeText != null ||
                      scheduledDateText != null ||
                      (item.shiftLabel ?? '').trim().isNotEmpty ||
                      item.isFloating) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      children: [
                        if (item.isFloating)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.infoLight,
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              'Avulso',
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: AppColors.info,
                              ),
                            ),
                          ),
                        if ((item.shiftLabel ?? '').trim().isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              item.shiftLabel!.trim(),
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        if (scheduledDateText != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.calendar_today_rounded,
                                  size: 14,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  scheduledDateText,
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if (timeText != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: status == 'overdue'
                                  ? AppColors.errorLight
                                  : theme.colorScheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.access_time_rounded,
                                  size: 14,
                                  color: status == 'overdue'
                                      ? AppColors.error
                                      : theme.colorScheme.onSurfaceVariant,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Até $timeText',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Icon(
              Icons.arrow_forward_ios,
              color: theme.colorScheme.primary,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
}
