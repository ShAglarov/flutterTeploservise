import 'package:dio/dio.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/ai_report.dart';
import '../models/permission_key.dart';
import '../providers/connectivity_provider.dart';
import '../services/incident_ai_reply_service.dart';
import '../services/permission_service.dart';
import '../services/tenant_service.dart';
import '../services/user_service.dart';
import '../utils/app_theme.dart';
import '../widgets/google_verification_pane.dart';
import '../widgets/ios_ui.dart';
import 'destinations.dart';
import 'finance_guide.dart';
import 'route_arguments.dart';
import 'finance_links.dart';

/// Mounted only inside the finance session boundary. The outer route is
/// recreated on a permission change and never restores a previous snapshot.
class FinanceInsightsScreen extends ConsumerStatefulWidget {
  const FinanceInsightsScreen(this.request, {super.key});
  final FinanceInsightRequest request;
  @override
  ConsumerState<FinanceInsightsScreen> createState() => _InsightsState();
}

class _InsightsState extends ConsumerState<FinanceInsightsScreen> {
  late final _topic = widget.request.topic;
  late final _annual = const {
    'annual',
    'activity',
    'building_year',
  }.contains(_topic);
  late final _flow = const {'overview', 'reports', 'journal'}.contains(_topic);
  late final _entry = _topic == 'calendar'
      ? (
          'Платёжный календарь',
          'На какие дни может не хватить денег?',
          CupertinoIcons.calendar,
        )
      : FinanceAnalysisMenu.topics[_topic]!;
  late int? _year = widget.request.year;
  late DateTime? _from = widget.request.from, _to = widget.request.to;
  late final _session = ref.read(tenantSessionProvider);
  late final _org = ref.read(currentOrganizationProvider);
  final _scroll = ScrollController();
  AiReportPreview? _preview;
  AiReportResult? _result;
  IncidentAiVerificationFrame? _frame;
  CancelToken? _busy;
  String? _error;
  bool _sending = false;
  bool _refresh = false;
  bool _returnToReport = false;

  bool get _offline => ref.read(isOfflineProvider);
  bool _current(CancelToken token) =>
      mounted &&
      !token.isCancelled &&
      _busy == token &&
      _session == ref.read(tenantSessionProvider) &&
      _org == ref.read(currentOrganizationProvider) &&
      widget.request.allowed(ref.read(permissionStateProvider));

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_offline) _run();
    });
  }

  @override
  void dispose() {
    _busy?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  void _top() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  static String _iso(DateTime day) =>
      DateUtils.dateOnly(day).toIso8601String().substring(0, 10);

  Map<String, dynamic> get _selection => {
    'topic': _topic,
    'house_id': ?widget.request.houseId,
    'report_version': ?widget.request.reportVersion,
    if (_topic == 'calendar') 'horizon_days': widget.request.horizonDays ?? 7,
    if (_annual && _year != null) ...{
      'date_from': '$_year-01-01',
      'date_to': '$_year-12-31',
    },
    if (_flow && _from != null && _to != null) ...{
      'date_from': _iso(_from!),
      'date_to': _iso(_to!),
    },
  };

  bool _matches(AiReportPreview preview) {
    final scope = preview.financeScope;
    // An older server may provide only an aggregate. Never treat it as the
    // selected building, saved report or cash forecast.
    final request = widget.request;
    if (scope == null) {
      return request.houseId == null &&
          request.reportVersion == null &&
          _topic != 'calendar';
    }
    return scope['organization_id'] == _org &&
        scope['topic'] == _topic &&
        scope['house_id'] == request.houseId &&
        (request.reportVersion == null ||
            request.reportVersion == scope['report_version']) &&
        (request.houseId == null ||
            !preview.hasData ||
            scope['report_version'] is int) &&
        (_topic != 'calendar' ||
            scope['horizon_days'] == (request.horizonDays ?? 7));
  }

  String _scope() {
    final request = widget.request;
    final label = request.houseLabel?.trim();
    final selected = request.houseId;
    if (selected != null) {
      return 'Только один дом · ${label == null || label.isEmpty ? "№ $selected" : label}';
    }
    return switch (_topic) {
      'building_year' =>
        'Все действующие дома организации. Чтобы проверить один дом, выберите его в отчётах.',
      'tasks' => 'Только моя очередь задач',
      'payroll' => 'Только назначенные мне договоры',
      'calendar' =>
        'Прогноз организации на ${request.horizonDays ?? 7} дн. по доступным данным',
      'annual' || 'activity' => 'Отчёт по всей организации',
      _ when _flow =>
        'Вся организация. Отбор по дому, счёту и другим фильтрам здесь не применяется.',
      _ =>
        'Доступные мне данные организации. Фильтры исходного экрана не применяются.',
    };
  }

  String _version(AiReportPreview data) {
    final version = data.financeScope?['report_version'];
    if (version != null) {
      return 'Сохранённая версия № $version. Несохранённые правки сюда не входят.';
    }
    if (_topic == 'building_year' && widget.request.houseId == null) {
      return 'Последние сохранённые версии по каждому дому.';
    }
    if (_topic == 'annual' || widget.request.houseId != null) {
      return data.hasData
          ? 'Последняя сохранённая версия. Несохранённые правки сюда не входят.'
          : 'Нет сохранённой версии за этот год.';
    }
    return 'Текущий расчёт · ${data.preparedLabel}';
  }

  void _stop() {
    final wasSending = _sending;
    _busy?.cancel();
    setState(() {
      _busy = null;
      _sending = false;
      _frame = null;
      _refresh = true;
      _error = wasSending
          ? 'Ожидание остановлено. Запрос мог уже уйти в Pulse AI. Автоматического повтора не будет.'
          : 'Загрузка остановлена. Обновите сводку, когда будете готовы.';
    });
  }

  Future<void> _run({bool analyze = false}) async {
    if (!mounted ||
        _busy != null ||
        _returnToReport ||
        _session != ref.read(tenantSessionProvider) ||
        _org != ref.read(currentOrganizationProvider) ||
        _offline ||
        !widget.request.allowed(ref.read(permissionStateProvider))) {
      return;
    }
    final snapshot = _preview?.snapshot;
    if (analyze &&
        (_refresh ||
            _preview?.hasData != true ||
            snapshot == null ||
            _result != null)) {
      return;
    }
    final token = CancelToken();
    final api = ref.read(incidentAiReplyServiceProvider);
    _top();
    setState(() {
      _busy = token;
      _sending = analyze;
      _error = null;
      _refresh = false;
      if (!analyze) {
        _preview = null;
        _result = null;
      }
    });
    try {
      if (analyze) {
        final response = await api.analyzeFinance(
          snapshot: snapshot!,
          cancelToken: token,
          onVerification: (frame) {
            if (!_current(token)) return;
            setState(() => _frame = frame);
            if (frame != null) _top();
          },
        );
        if (_current(token)) _result = response;
      } else {
        final next = await api.previewReport('finance', _selection, token);
        if (_current(token)) {
          if (!_matches(next)) {
            _returnToReport = true;
            _refresh = true;
            _error =
                'Охват или версия не совпали с выбранным отчётом. Вернитесь к нему и обновите данные.';
            return;
          }
          if (next.allOrganizations ||
              next.localLabels.isNotEmpty ||
              next.organizationFunction !=
                  ref.read(currentOrganizationFunctionProvider).apiValue) {
            throw const FormatException();
          }
          _preview = next;
        }
      }
    } catch (e) {
      if (!_current(token)) return;
      final status = e is DioException ? e.response?.statusCode : null;
      if (status == 403 || status == 401 || status == 409) _preview = null;
      // Retrying a stale saved version would loop, and dropping its number
      // would silently switch from a frozen report to a current calculation.
      _returnToReport = status == 409 && widget.request.reportVersion != null;
      _refresh = true;
      _error = switch (status) {
        401 => 'Сеанс завершён. Войдите в Pulse снова.',
        403 =>
          'Доступ к сводке изменился. Уточните права у администратора организации.',
        404 =>
          'Финансовая аналитика пока недоступна на этом сервере. Обратитесь к администратору Pulse.',
        409 when widget.request.reportVersion != null =>
          'Версия или данные изменились. Откройте актуальный отчёт и подтвердите новую сводку.',
        409 =>
          'Данные или права изменились. Обновите сводку и проверьте цифры ещё раз.',
        422 =>
          _annual
              ? 'Выберите доступный отчётный год.'
              : 'Проверьте даты. Нужен период до двух лет без будущих дат.',
        429 => 'Лимит запросов исчерпан. Обновите сводку позже.',
        502 || 503 => 'Pulse AI временно недоступен. Попробуйте позже.',
        _ =>
          analyze
              ? 'Не удалось получить ответ Pulse AI. Автоматического повтора не будет.'
              : 'Не удалось загрузить показатели. Проверьте подключение и обновите сводку.',
      };
    } finally {
      if (_current(token)) {
        setState(() {
          _busy = null;
          _sending = false;
          _frame = null;
        });
        _top();
      }
    }
  }

  Widget _calendarSources(AiReportPreview preview) {
    final grants = ref.watch(permissionStateProvider);
    final payroll = preview.metrics['Ближайшая выплата по ведомости'];
    final supplier = preview.metrics['Ближайшая оплата счёта РСО'];
    Widget link(String destination, String title, IconData icon, {int? days}) {
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: OutlinedButton.icon(
          key: ValueKey('finance-ai-open-$destination'),
          icon: Icon(icon),
          label: Text(title),
          onPressed: () {
            final access = ref.read(permissionStateProvider);
            if (!widget.request.allowed(access) ||
                (destination == 'payroll' &&
                    !access.hasPermission(PermissionKey.payrollRead))) {
              return;
            }
            Navigator.of(
              context,
            ).pushNamed('/finance/$destination', arguments: days);
          },
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Где сверить суммы',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 4),
        const Text(
          'В календаре раскройте нужную дату и выберите платёж. В разделах ниже можно проверить документы.',
        ),
        link(
          'calendar',
          'Платежи по дням',
          CupertinoIcons.calendar,
          days: widget.request.horizonDays ?? 7,
        ),
        if (payroll != null && grants.hasPermission(PermissionKey.payrollRead))
          link('payroll', 'Ведомости · $payroll', CupertinoIcons.person_2),
        if (supplier != null && grants.hasPermission(PermissionKey.financeRead))
          link('rso', 'Счета РСО · $supplier', CupertinoIcons.doc_text),
      ],
    );
  }

  // Only app-owned destinations, never instructions or links from model text.
  FinancePeriod? _sourcePeriod() {
    if (_annual && _year != null) return FinancePeriod.year(_year!);
    if (_flow && _from != null && _to != null) {
      return FinancePeriod.range(_from!, _to!);
    }
    return null;
  }

  String? _sourceRoute() {
    if (!widget.request.fromMenu) return null;
    final page = switch (_topic) {
      'receipts' => MoneyPage.shifts,
      'building_year' || 'annual' || 'activity' => MoneyPage.reports,
      _ => MoneyPage.values.where((page) => page.name == _topic).firstOrNull,
    };
    if (page == null || !page.allowed(ref.watch(permissionStateProvider))) {
      return null;
    }
    return switch (_topic) {
      'building_year' => '/finance/building-year',
      'annual' => '/finance/annual',
      'activity' => '/finance/activity',
      _ => '/finance/${page.name}',
    };
  }

  Future<void> _period() async {
    final today = DateUtils.dateOnly(DateTime.now());
    if (_annual) {
      final first = DateTime(_topic == 'activity' ? 1900 : 2025);
      final selected = await showDialog<DateTime>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Отчётный год'),
          content: SizedBox(
            width: 320,
            height: 280,
            child: YearPicker(
              firstDate: first,
              lastDate: today,
              selectedDate: DateTime(
                (_year ?? today.year).clamp(first.year, today.year),
              ),
              onChanged: (d) => Navigator.pop(context, d),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Отмена'),
            ),
          ],
        ),
      );
      if (!mounted || selected == null || _offline) return;
      _year = selected.year;
    } else {
      final start = _from, end = _to;
      final first = DateTime(1900);
      final range = await showDateRangePicker(
        context: context,
        helpText: 'Период до двух лет',
        saveText: 'Показать',
        firstDate: first,
        lastDate: today,
        initialDateRange:
            start != null &&
                end != null &&
                !start.isBefore(first) &&
                !end.isBefore(start) &&
                !DateUtils.dateOnly(end).isAfter(today)
            ? DateTimeRange(start: start, end: end)
            : null,
      );
      if (!mounted || range == null || _offline) return;
      _from = range.start;
      _to = range.end;
    }
    await _run();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final offline = ref.watch(isOfflineProvider);
    final data = _preview;
    final source = _sourceRoute();
    final response = _result;
    final loading = _busy != null;
    final blocked = loading || offline || _returnToReport;
    final color = theme.colorScheme.onSurfaceVariant;
    final user = ref.exists(currentUserProvider)
        ? ref.watch(currentUserProvider).asData?.value
        : null;
    final name = user?.organizationId == _org
        ? user?.organizationName?.trim()
        : null;
    final organization = name != null && name.isNotEmpty
        ? name
        : _org == null
        ? 'Текущая организация'
        : 'Организация № $_org';
    Widget card(Widget content, {Color? tint}) => IosGlassCard(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      tintColor: tint,
      child: content,
    );
    Widget heading(String text) => Semantics(
      header: true,
      child: Text(
        text,
        style: theme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
    );
    Widget caption(String text) => Padding(
      padding: const EdgeInsets.only(top: 5),
      child: Text(
        text,
        style: theme.textTheme.bodyMedium?.copyWith(color: color, height: 1.34),
      ),
    );
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pulse AI'),
        actions: [
          IconButton(
            tooltip: 'Обновить сводку',
            onPressed: blocked ? null : () => _run(),
            icon: const Icon(CupertinoIcons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: SingleChildScrollView(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      IosSquircleIcon(
                        icon: _entry.$3,
                        color: AppTheme.systemIndigo,
                        size: 40,
                        soft: true,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Semantics(
                              header: true,
                              child: Text(
                                _entry.$1,
                                style: theme.textTheme.titleLarge,
                              ),
                            ),
                            caption(_entry.$2),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (!loading &&
                      !_returnToReport &&
                      widget.request.reportVersion == null &&
                      (_annual || _flow))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: OutlinedButton.icon(
                        onPressed: offline ? null : _period,
                        icon: const Icon(CupertinoIcons.calendar),
                        label: Text(
                          _annual ? 'Выбрать год' : 'Изменить период',
                        ),
                      ),
                    ),
                  if (offline)
                    card(
                      const Text(
                        'Для актуальной сводки нужен интернет. После подключения обновите данные.',
                      ),
                    ),
                  if (loading)
                    card(
                      Column(
                        children: [
                          if (_frame case final frame?)
                            GoogleVerificationPane(frame)
                          else ...[
                            const LinearProgressIndicator(),
                            const SizedBox(height: 14),
                            Semantics(
                              liveRegion: true,
                              child: Text(
                                _sending
                                    ? 'Pulse AI изучает показатели…'
                                    : 'Собираем сводку…',
                              ),
                            ),
                          ],
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: _stop,
                            child: const Text('Остановить ожидание'),
                          ),
                        ],
                      ),
                    ),
                  if (_error case final message?)
                    card(
                      Semantics(liveRegion: true, child: Text(message)),
                      tint: AppTheme.orange(context),
                    ),
                  if (_returnToReport)
                    OutlinedButton.icon(
                      key: const Key('finance-return-to-report'),
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(CupertinoIcons.chevron_back),
                      label: const Text('Вернуться к отчёту'),
                    )
                  else if (!loading && !offline && (data == null || _refresh))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: FilledButton.tonal(
                        onPressed: () => _run(),
                        child: const Text('Загрузить сводку'),
                      ),
                    ),
                  if (response != null && data != null)
                    card(
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          heading(
                            response.isLocalFallback
                                ? 'Итоги без анализа ИИ'
                                : 'Разбор Pulse AI',
                          ),
                          caption(data.period),
                          const SizedBox(height: 12),
                          SelectableText(
                            response.displayText(data),
                            style: theme.textTheme.bodyLarge?.copyWith(
                              height: 1.38,
                            ),
                          ),
                          for (final warning in response.warnings)
                            caption(warning),
                          if (!response.isLocalFallback)
                            caption(
                              'Сверьте выводы с документами. Pulse AI не меняет записи и не проводит платежи.',
                            ),
                        ],
                      ),
                      tint: AppTheme.systemIndigo,
                    ),
                  if (data != null) ...[
                    card(
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          heading(
                            data.title == _entry.$1 ? 'Показатели' : data.title,
                          ),
                          caption(organization),
                          caption(_scope()),
                          caption(data.period),
                          caption(_version(data)),
                          if (_annual && _topic != 'activity' ||
                              data.financeScope?['report_version'] != null)
                            caption('Обновлено ${data.preparedLabel}'),
                          if (!data.hasData) ...[
                            const SizedBox(height: 10),
                            const Text('Пока нет данных для анализа.'),
                          ],
                          for (final row in data.displayMetrics) ...[
                            const Divider(height: 22),
                            Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 10,
                              runSpacing: 4,
                              children: [
                                Text(row.key),
                                Text(
                                  row.value,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (data.displayNotes.isNotEmpty)
                      card(
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            heading('Что проверить'),
                            for (final note in data.displayNotes) caption(note),
                          ],
                        ),
                        tint: AppTheme.accent(context),
                      ),
                    if (_topic == 'calendar' && !loading && !_refresh)
                      card(_calendarSources(data)),
                    if (response == null &&
                        !loading &&
                        !_refresh &&
                        data.hasData)
                      if (data.unavailable case final message?)
                        card(Text(message))
                      else if (data.snapshot != null)
                        card(
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              heading('Запросить разбор'),
                              caption(
                                'Проверьте охват и период в показателях выше.',
                              ),
                              caption(
                                'Pulse AI выделит важные показатели и подскажет, что проверить. В анализ попадёт сводка без имён, реквизитов и первичных документов.',
                              ),
                              const SizedBox(height: 14),
                              FilledButton.icon(
                                key: const Key('finance-confirm-ai'),
                                onPressed: offline
                                    ? null
                                    : () => _run(analyze: true),
                                icon: const Icon(CupertinoIcons.sparkles),
                                label: const Text('Отправить в Pulse AI'),
                              ),
                              const SizedBox(height: 8),
                              OutlinedButton(
                                key: const Key('finance-cancel-ai'),
                                onPressed: () =>
                                    Navigator.of(context).maybePop(),
                                child: const Text('Отмена'),
                              ),
                            ],
                          ),
                          tint: AppTheme.systemIndigo,
                        ),
                    if (_topic == 'building_year' &&
                        widget.request.houseId == null &&
                        !loading)
                      OutlinedButton.icon(
                        key: const Key('finance-select-house'),
                        onPressed: () => widget.request.fromMenu
                            ? Navigator.of(
                                context,
                              ).pushNamed(
                                '/finance/building-year',
                                arguments: _sourcePeriod(),
                              )
                            : Navigator.of(context).maybePop(),
                        icon: const Icon(CupertinoIcons.house),
                        label: const Text('Выбрать один дом'),
                      )
                    else if (source != null && !loading)
                      OutlinedButton.icon(
                        key: const Key('finance-open-source'),
                        onPressed: () => Navigator.of(
                          context,
                        ).pushNamed(source, arguments: _sourcePeriod()),
                        icon: const Icon(CupertinoIcons.arrow_up_right_square),
                        label: Text('Открыть раздел «${_entry.$1}»'),
                      ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
