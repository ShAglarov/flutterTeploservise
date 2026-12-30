import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show listEquals, mapEquals;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';
import 'package:uuid/uuid.dart';

import '../../services/permission_service.dart';
import '../../utils/app_theme.dart';
import '../finance_api.dart';
import '../finance_guide.dart';
import '../finance_sync.dart';
import '../route_arguments.dart';
import 'payments.dart';
import 'ui.dart';

part 'directory.dart';
part 'employee.dart';
part 'settlement.dart';
part 'forms.dart';
part 'contract.dart';
part 'accrual.dart';
part 'report.dart';
part 'obligations.dart';

typedef _Row = Map<String, dynamic>;

List<_Row> _rows(dynamic value) => (value as List? ?? const []).cast<_Row>();

String _day(String? iso) {
  if (iso == null) return '—';
  return iso.substring(0, 10).split('-').reversed.join('.');
}

String _month(String iso) => _day(iso).substring(3);
String _iso(DateTime day) => day.toIso8601String().substring(0, 10);
int _sum(Iterable<_Row> rows, String field) =>
    rows.fold(0, (total, row) => total + (row[field] as int? ?? 0));

const _directions = {
  'uk': 'УК',
  'rso': 'РСО',
  'common': 'Общее',
  'unallocated': 'Не распределено',
};
const _parts = {
  'first': 'Первая часть',
  'final': 'Итог месяца',
  'calendar': 'Вознаграждение',
  'act': 'Приёмка',
  'opening': 'Начальный долг',
  'advance': 'Предоплата',
};
const _statuses = {
  'waiting': 'Ожидает подтверждения',
  'closed': 'Закрытый период · нужна поправка',
  'partial': 'Частично принято',
  'confirmed': 'Подтверждено',
  'paused': 'Приостановлено',
  'declined': 'Остаток не принят',
};
String _contractLabel(_Row contract) =>
    '${contract['kind'] == 'staff' ? 'Штат' : 'ГПХ'} № ${contract['number']}';
String _person(_Row row) => '${row['name']} · № ${row['user_id'] ?? row['id']}';

class PayrollScreen extends ConsumerWidget {
  const PayrollScreen({super.key, this.userId, this.paymentId, this.source});
  final PayrollSource? source;

  final int? userId;
  final int? paymentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.watch(financeApiProvider);
    final can = ref.watch(permissionStateProvider).hasPermission;
    final rights = (
      read: can('payroll.read'),
      manage: can('payroll.manage'),
      pay: can('payroll.pay'),
      export: can('payroll.export'),
      cashier: can('finance.cashier'),
      journal: can('finance.read'),
      reconcile: can('finance.reconcile'),
    );
    final hasCards = rights.read || rights.manage || rights.pay;
    if (!hasCards && !rights.cashier) {
      return Scaffold(
        appBar: AppBar(title: const Text('Расчёты с сотрудниками')),
        body: const Center(child: Text('Нет доступа к расчётам')),
      );
    }
    if (!hasCards || paymentId != null) {
      return PayrollPaymentsScreen(
        key: ValueKey((api, rights, paymentId)),
        paymentId: paymentId,
      );
    }
    // Уничтожаем весь стек с формами и просмотром актов при смене сеанса.
    return _Workspace(
      key: ValueKey((api, rights, userId, source)),
      source: source,
      api: api,
      userId: userId,
      manage: rights.manage,
      report: rights.read || rights.manage,
      export: rights.export,
      prepare: rights.manage || rights.pay,
      pay: rights.pay,
    );
  }
}

class _Workspace extends StatefulWidget {
  const _Workspace({
    super.key,
    required this.api,
    required this.userId,
    required this.source,
    required this.manage,
    required this.report,
    required this.export,
    required this.prepare,
    required this.pay,
  });

  final FinanceApi api;
  final PayrollSource? source;
  final int? userId;
  final bool manage, report, export, prepare, pay;

  @override
  State<_Workspace> createState() => _WorkspaceState();
}

class _WorkspaceState extends State<_Workspace> {
  final _navigator = GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) {
    final sync = financeSyncFor(widget.api);
    if (sync == null) return _pages();
    return ListenableBuilder(
      listenable: sync,
      child: _pages(),
      builder: (context, pages) => sync.denied
          ? Scaffold(
              body: SafeArea(
                child: ListView(children: [FinanceSyncBar(api: widget.api)]),
              ),
            )
          : pages!,
    );
  }

  Widget _pages() => NavigatorPopHandler<Object?>(
    onPopWithResult: (result) => _navigator.currentState?.maybePop(result),
    child: ScaffoldMessenger(
      child: Navigator(
        key: _navigator,
        onGenerateRoute: (settings) {
          // Keep the guide's analysis inside the same private session stack.
          if (settings.name == FinanceInsightRequest.route) {
            return Navigator.of(
              context,
              rootNavigator: true,
            ).widget.onGenerateRoute?.call(settings);
          }
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => _Directory(
              scope: widget,
              userId: widget.userId,
              onExit: () => Navigator.of(context).maybePop(),
            ),
          );
        },
      ),
    ),
  );
}

/// Keep the current list mounted while reading the next snapshot. A signal
/// during a request schedules a trailing GET, never a replay of a command.
mixin _PayrollRead<T extends StatefulWidget, V extends Object> on State<T> {
  V? _result;
  Object? _loadError;
  bool _loading = false;
  bool _again = false;

  Future<V> _load();

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
  }

  Future<void> _refresh({bool clear = false}) async {
    if (!mounted) return;
    if (clear) setState(() => _result = null);
    if (_loading) {
      _again = true;
      return;
    }
    setState(() {
      _loading = true;
      _loadError = null;
    });
    do {
      _again = false;
      try {
        final next = await _load();
        if (!mounted) return;
        if (!_again) _result = next;
      } catch (error) {
        if (!mounted) return;
        if (!_again) {
          _result = null;
          _loadError = error;
        }
      }
    } while (_again);
    setState(() => _loading = false);
  }

  Widget _readState(FinanceApi api) => ListView(
    children: [
      FinanceSyncBar(api: api),
      if (_loadError != null)
        _Retry(_loadError!, _refresh)
      else
        const Center(child: CircularProgressIndicator()),
    ],
  );
}

Future<T?> _open<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(MaterialPageRoute<T>(builder: (_) => page));

class _Panel extends StatelessWidget {
  const _Panel(this.children, {this.highlight = false, this.spacing = 12});
  final double spacing;
  final List<Widget> children;
  final bool highlight;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 12),
    elevation: 0,
    color: Theme.of(context).colorScheme.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppTheme.cardCornerRadius),
      side: BorderSide(
        color: highlight
            ? AppTheme.accent(context).withAlpha(80)
            : AppTheme.glassBorder(context),
        width: AppTheme.cardBorderWidth,
      ),
    ),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: spacing,
        children: children,
      ),
    ),
  );
}

class _Totals extends StatelessWidget {
  const _Totals(this.entries);
  final Map<String, int> entries;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, size) {
      final theme = Theme.of(context);
      final columns =
          (size.maxWidth / (MediaQuery.textScalerOf(context).scale(14) * 9.5))
              .floor()
              .clamp(1, 4);
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final item in entries.entries)
            SizedBox(
              width: (size.maxWidth - 12 * (columns - 1)) / columns,
              child: MergeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.key,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      formatMoney(item.value),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        color: item.key == 'Просрочено' && item.value > 0
                            ? theme.colorScheme.error
                            : null,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );
}

class _Retry extends StatelessWidget {
  const _Retry(this.error, this.retry);
  final Object error;
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(financeError(error), textAlign: TextAlign.center),
          TextButton.icon(
            onPressed: retry,
            icon: const Icon(Icons.refresh),
            label: const Text('Проверить результат'),
          ),
        ],
      ),
    ),
  );
}

void _message(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}
