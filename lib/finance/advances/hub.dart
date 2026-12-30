import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/tenant_service.dart';
import '../purchases/presentation.dart';
import 'access.dart';
import 'activity.dart';
import 'annual.dart';
import 'api.dart';
import 'form_status.dart';
import 'assist.dart';
import 'bank.dart';
import 'case_screen.dart';
import 'cash.dart';
import 'expense.dart';
import 'export.dart';
import 'forms.dart';
import 'legacy.dart';
import 'purchases.dart';
import 'records.dart';
import 'reports.dart';
import 'staff.dart';
import 'tasks.dart';

const _title = 'Подотчёт и закупки';

/// Route arguments identify what to show. The current server session and
/// rights always determine whether the user may see it.
class AdvanceHub extends ConsumerStatefulWidget {
  const AdvanceHub({
    super.key,
    this.purchaseId,
    this.section,
    this.incidentId,
    this.recordId,
    this.houseId,
    this.workId,
  });

  final int? purchaseId;
  final String? section;
  final int? incidentId;
  final int? recordId;
  final int? houseId;
  final int? workId;

  @override
  ConsumerState<AdvanceHub> createState() => _AdvanceHubState();
}

class _AdvanceHubState extends ConsumerState<AdvanceHub> {
  final _navigation = GlobalKey<NavigatorState>();
  late final _api = ref.read(advanceApiProvider);

  @override
  Widget build(BuildContext context) {
    if (!identical(_api, ref.watch(advanceApiProvider))) {
      return Scaffold(
        appBar: AppBar(title: const Text(_title)),
        body: const SafeArea(
          child: Center(
            child: PurchaseNote(
              'Сеанс или доступ изменился. Откройте раздел заново.',
            ),
          ),
        ),
      );
    }
    final workspace = NavigatorPopHandler<void>(
      onPopWithResult: (_) => _navigation.currentState?.maybePop(),
      child: Navigator(
        key: _navigation,
        onGenerateRoute: (settings) {
          if (settings.name != '/') {
            return Navigator.of(
              context,
              rootNavigator: true,
            ).widget.onGenerateRoute?.call(settings);
          }
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => _Workspace(
              api: _api,
              args: widget,
              close: () => Navigator.of(context).maybePop(),
            ),
          );
        },
      ),
    );
    final settings = ModalRoute.settingsOf(context);
    return settings is AdvanceTaskSettings ? settings.trackForms(workspace) : workspace;
  }
}

enum _Section {
  purchases('Заявка и согласование', Icons.edit_note, {
    'create',
    'buy',
    'approve',
    'read',
    'account',
  }),
  expense('Авансовые отчёты', Icons.receipt_long_outlined, {
    'buy',
    'account',
    'approve',
    'read',
  }),
  forms('Документы', Icons.print_outlined, {
    'create',
    'buy',
    'approve',
    'read',
    'account',
    'bank',
    'cash',
    'material',
  }),
  cash('Касса и ордера', Icons.payments_outlined, {
    'cash',
    'account',
    'manage',
    'read',
  }),
  bank('Банк и сверка', Icons.account_balance_outlined, {'bank'}),
  access('Кассы, счета и смены', Icons.point_of_sale, {
    'cash',
    'bank',
    'account',
    'manage',
  }),
  activity('Материалы и работы', Icons.inventory_2_outlined, {
    'material',
    'read',
    'account',
    'approve',
    'buy',
  }),
  records('Документы организации', Icons.mail_outline, {'records'}),
  legacy('Документы разделов', Icons.folder_copy_outlined, {
    'records',
    'read',
    'account',
    'approve',
    'material',
    'buy',
    'create',
    'export',
  }),
  reports('Реестры и Excel', Icons.table_view_outlined, {
    'account',
    'read',
    'approve',
    'records',
    'material',
  }),
  annual('Годовая отчётность', Icons.event_note_outlined, {'account', 'read'}),
  export('Собрать пакет', Icons.folder_zip_outlined, {'export'}),
  staff('Сотрудники и полномочия', Icons.badge_outlined, {
    'buy',
    'manage',
    'account',
    'bank',
    'approve',
    'read',
  }),
  tasks('Задачи и сроки', Icons.task_alt, {}),
  assist('Pulse AI', Icons.auto_awesome_outlined, {
    'create',
    'buy',
    'approve',
    'account',
    'cash',
    'bank',
    'read',
    'records',
  }),
  history('История заявки', Icons.history, {}),
  transition('Ведомость прежних закупок', Icons.fact_check_outlined, {
    'account',
    'read',
  });

  const _Section(this.title, this.icon, this.grants);
  final String title;
  final IconData icon;
  final Set<String> grants;

  bool allowed(AdvanceScope scope) {
    if (this == history && scope.purchase == null) return false;
    if (this == purchases && scope.purchase == null) {
      return scope.can('advance.create');
    }
    if ((this == access || this == transition) && scope.purchase != null) {
      return false;
    }
    if (this == export &&
        !forms.allowed(scope) &&
        !scope.can('advance.records')) {
      return false;
    }
    return grants.isEmpty || grants.any((grant) => scope.can('advance.$grant'));
  }

  String label(AdvanceScope scope) =>
      this == purchases && scope.purchase == null && scope.can('advance.create')
      ? 'Новая заявка'
      : title;

  Widget build(AdvanceScope scope, AdvanceHub args) => switch (this) {
    purchases => PurchasesSection(scope: scope),
    expense => ExpenseSection(scope: scope),
    forms => FormsSection(scope: scope),
    cash => CashSection(scope: scope),
    bank => BankSection(scope: scope),
    access => AccessSection(scope: scope),
    activity => ActivitySection(scope: scope),
    records => RecordsSection(
      scope: scope,
      recordId: args.recordId,
      houseId: args.houseId,
      incidentId: args.incidentId,
      workId: args.workId,
    ),
    legacy => LegacySection(scope: scope),
    reports => ReportsSection(scope: scope),
    annual => AnnualSection(scope: scope),
    export => ExportSection(scope: scope),
    staff => StaffSection(scope: scope),
    tasks => TasksSection(scope: scope),
    assist => AssistSection(scope: scope),
    history || transition => AdvanceArchive(scope: scope),
  };
}

class _Workspace extends StatefulWidget {
  const _Workspace({required this.api, required this.args, this.close});
  final AdvanceApi api;
  final AdvanceHub args;
  final VoidCallback? close;

  @override
  State<_Workspace> createState() => _WorkspaceState();
}

class _WorkspaceState extends State<_Workspace> {
  AdvanceHub get args => widget.args;
  AdvanceApi get api => widget.api;
  AdvanceScope? _scope;
  List<AdvanceJson> _purchases = const [];
  AdvanceException? _error;
  bool _loading = false;
  int _revision = 0;
  late String? _selected =
      args.section ??
      (args.recordId != null
          ? 'records'
          : args.incidentId != null && args.purchaseId == null
          ? 'purchases'
          : null);

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _open(int id) => _push(
    AdvanceHub(
      purchaseId: id,
      section:
          const {
            'forms',
            'cash',
            'bank',
            'activity',
            'expense',
            'reports',
            'export',
          }.contains(_selected)
          ? _selected
          : null,
    ),
  );

  Future<void> _push(AdvanceHub destination) async {
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => _Workspace(api: api, args: destination),
      ),
    );
    if (mounted) await _refresh();
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    final rev = ++_revision;
    setState(() => _loading = true);
    final id = args.purchaseId;
    try {
      if ([
        id,
        args.incidentId,
        args.recordId,
        args.houseId,
        args.workId,
      ].whereType<int>().any((v) => v <= 0)) {
        throw const AdvanceException(
          'Проверьте ссылку на документ.',
          statusCode: 404,
        );
      }
      final response = await api.get(
        '',
        query: id == null ? null : {'context_only': true},
      );
      if (!mounted || rev != _revision) return;
      if (response is! AdvanceJson ||
          response['context'] is! AdvanceJson ||
          response['purchases'] is! List) {
        throw const AdvanceException(
          'Не удалось получить список заявок. Обновите раздел.',
        );
      }
      final data = response['context'] as AdvanceJson;
      final org = TenantService.currentOrganizationId;
      final previous = _scope?.contextData;
      final rights = data['rights'];
      if (data['organization_id'] is! int ||
          data['user_id'] is! int ||
          org != null && data['organization_id'] != org ||
          previous != null &&
              (previous['organization_id'] != data['organization_id'] ||
                  previous['user_id'] != data['user_id']) ||
          rights is! List ||
          !rights.whereType<String>().any((r) => r.startsWith('advance.'))) {
        throw const AdvanceException(
          'Нет доступа к подотчёту в этой организации.',
          statusCode: 403,
        );
      }
      final purchase = id == null ? null : await api.get('/$id');
      if (!mounted || rev != _revision) return;
      if (id != null &&
          (purchase is! AdvanceJson ||
              purchase['id'] != id ||
              purchase['version'] is! int ||
              purchase['organization_id'] != null &&
                  purchase['organization_id'] != data['organization_id'])) {
        throw const AdvanceException('Заявка недоступна.', statusCode: 404);
      }
      final scope = AdvanceScope(
        api: api,
        contextData: {
          ...data,
          'incident_id': ?args.incidentId,
          'house_id': ?args.houseId,
          'work_id': ?args.workId,
          'record_id': ?args.recordId,
        },
        purchase: purchase,
        refresh: _refresh,
        open: _open,
        command: _command,
        upload: (kind) => api.upload(kind, purchaseId: id),
      );
      final rows = (response['purchases'] as List)
          .whereType<AdvanceJson>()
          .where((p) => p['id'] is int)
          .toList();
      if (rows.any(
        (p) =>
            p['organization_id'] != null &&
            p['organization_id'] != data['organization_id'],
      )) {
        throw const AdvanceException(
          'Организация изменилась. Откройте раздел заново.',
          statusCode: 403,
        );
      }
      setState(() {
        _scope = scope;
        _error = null;
        _purchases = rows;
      });
    } catch (e) {
      if (!mounted || rev != _revision) return;
      setState(() {
        _error = e is AdvanceException
            ? e
            : const AdvanceException(
                'Не удалось загрузить заявки. Проверьте подключение.',
              );
        if (const {401, 403, 404, 410}.contains(_error?.statusCode)) {
          _scope = null;
          _purchases = const [];
        }
      });
    } finally {
      if (mounted && rev == _revision) setState(() => _loading = false);
    }
  }

  Future<AdvanceJson> _command(
    String action,
    AdvanceJson body, {
    String? requestId,
    int? purchaseId,
    int? version,
  }) async {
    if (!mounted || _scope == null) {
      throw const AdvanceException('Откройте заявку заново.');
    }
    final AdvanceJson confirmed;
    try {
      confirmed = await api.command(
        action,
        body,
        requestId: requestId,
        purchaseId: purchaseId,
        version: version,
      );
    } on AdvanceException catch (error) {
      if (const {401, 403, 404, 409}.contains(error.statusCode)) {
        await _refresh();
      }
      rethrow;
    }
    // A refresh failure cannot turn a confirmed movement into a failed one.
    await _refresh();
    return confirmed;
  }

  List<_Section> _sections(AdvanceScope scope) =>
      _Section.values.where((e) => e.allowed(scope)).toList();

  void _switch(_Section section) {
    if (_selected == section.name) return;
    if (args.purchaseId == null) {
      _push(
        AdvanceHub(
          section: section.name,
          houseId: args.houseId,
          incidentId: args.incidentId,
          workId: args.workId,
        ),
      );
    } else {
      setState(() => _selected = section.name);
    }
  }

  Future<void> _menu(AdvanceScope scope) async {
    final sections = _sections(scope);
    final selected = await showModalBottomSheet<_Section>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: PurchaseHeading('Разделы'),
            ),
            for (final section in sections)
              ListTile(
                leading: Icon(section.icon),
                title: Text(section.label(scope)),
                selected: section.name == _selected,
                onTap: () => Navigator.pop(context, section),
              ),
          ],
        ),
      ),
    );
    if (mounted &&
        selected != null &&
        _scope != null &&
        selected.allowed(_scope!)) {
      _switch(selected);
    }
  }

  Widget _shortcuts(
    AdvanceScope scope,
    List<_Section> sections, {
    AdvanceCaseView? view,
    _Section? selected,
  }) {
    final main = _Section.values
        .where((s) => s.name == view?.nextSection)
        .firstOrNull;
    final priorities = view == null
        ? <_Section>{
            if (scope.can('advance.cash')) _Section.cash,
            if (scope.can('advance.bank')) _Section.bank,
            if (scope.can('advance.cash') || scope.can('advance.bank'))
              _Section.access,
            if (scope.can('advance.records')) _Section.records,
            if (scope.can('advance.account') || scope.can('advance.read'))
              _Section.reports,
            if (scope.can('advance.manage')) _Section.staff,
            if (scope.can('advance.material')) _Section.activity,
            _Section.expense,
          }
        : <_Section>{
            ?main,
            _Section.purchases,
            _Section.expense,
            if (scope.can('advance.cash')) _Section.cash,
            if (scope.can('advance.bank')) _Section.bank,
            _Section.activity,
          };
    final shortcuts = <_Section>{
      ...priorities.where(sections.contains).take(view == null ? 2 : 3),
      if (view == null) _Section.tasks,
      if (view != null) _Section.forms,
      if (view != null) _Section.history else _Section.transition,
      _Section.export,
    }.where(sections.contains).toList();
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        for (final section in shortcuts)
          if (view == null
              ? section == shortcuts.first && !scope.can('advance.create')
              : section == selected)
            FilledButton(
              onPressed: () => _switch(section),
              child: PurchaseButtonLabel(section.icon, section.label(scope)),
            )
          else
            OutlinedButton(
              onPressed: () => _switch(section),
              child: PurchaseButtonLabel(section.icon, section.label(scope)),
            ),
        OutlinedButton(
          onPressed: () => _menu(scope),
          child: const PurchaseButtonLabel(Icons.apps, 'Все разделы'),
        ),
      ],
    );
  }

  Widget _content(AdvanceScope scope) {
    final sections = _sections(scope);
    final purchase = scope.purchase;
    if (purchase == null &&
        (_selected == null || advanceQueues(scope).containsKey(_selected))) {
      return AdvanceQueue(
        scope: scope,
        purchases: _purchases,
        initial: _selected,
        header: _shortcuts(scope, sections),
        create: scope.can('advance.create')
            ? PurchasesSection(scope: scope)
            : null,
      );
    }
    final view = purchase == null
        ? null
        : AdvanceCaseView(purchase, scope.contextData);
    final current = sections.where((s) => s.name == _selected).firstOrNull;
    if (_selected != null && current == null) {
      return const Center(
        child: PurchaseEmpty(
          'Раздел недоступен',
          'Проверьте полномочия в выбранной организации.',
          icon: Icons.lock_outline,
        ),
      );
    }
    final section =
        current ??
        sections.where((s) => s.name == view?.nextSection).firstOrNull ??
        sections
            .where((s) => s != _Section.history && s != _Section.tasks)
            .firstOrNull ??
        _Section.history;
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          if (view != null) ...[
            AdvanceCaseSummary(view: view),
            _shortcuts(scope, sections, view: view, selected: section),
            const Divider(height: 1),
          ],
          PurchaseHeading(section.label(scope), icon: section.icon),
          KeyedSubtree(
            key: ValueKey(section),
            child: section.build(scope, args),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scope = _scope;
    final error = _error;
    final title = args.purchaseId != null
        ? 'Заявка № ${scope?.state['number'] ?? args.purchaseId}'
        : _title;
    return Scaffold(
      appBar: AppBar(
        leading: widget.close == null
            ? null
            : BackButton(onPressed: widget.close),
        title: Text(title, overflow: TextOverflow.ellipsis),
        actions: [
          if (scope != null)
            IconButton(
              tooltip: 'Разделы',
              onPressed: () => _menu(scope),
              icon: const Icon(Icons.apps),
            ),
          IconButton(
            tooltip: 'Обновить',
            onPressed: _loading ? null : _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_loading) const LinearProgressIndicator(),
                if (error != null && scope != null)
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.sizeOf(context).height * .25,
                    ),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(10),
                      child: PurchaseNote(
                        'Показаны прежние данные. ${error.message}',
                        warning: true,
                      ),
                    ),
                  ),
                if (scope != null)
                  Expanded(
                    child: RefreshIndicator(
                      onRefresh: _refresh,
                      child: _content(scope),
                    ),
                  )
                else if (error != null && !_loading)
                  Expanded(
                    child: SingleChildScrollView(
                      child: PurchaseEmpty(
                        'Не удалось открыть раздел',
                        error.message,
                        action: TextButton(
                          onPressed: _refresh,
                          child: const Text('Повторить'),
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
