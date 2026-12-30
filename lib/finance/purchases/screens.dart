import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../database/offline_identity.dart';
import '../../models/incident_models.dart';
import '../../providers/incident_providers.dart';
import '../../services/permission_service.dart';
import '../../services/secure_storage_service.dart';
import '../finance_api.dart';
import '../finance_guide.dart';
import '../finance_sync.dart';
import '../finance_widgets.dart';
import 'control_recipient.dart';
import 'documents.dart';
import 'presentation.dart';

part 'actions.dart';
part 'act_template.dart';
part 'budget.dart';
part 'budget_approval.dart';
part 'detail.dart';
part 'drafts.dart';
part 'editor.dart';
part 'queue.dart';
part 'widgets.dart';

typedef _Json = Map<String, dynamic>;

List<_Json> _rows(dynamic value) => (value as List? ?? const []).cast<_Json>();

// A deferred request or an incomplete reply cannot confirm a purchase.
_Json _confirmedOrder(dynamic result, {int? expectedId}) {
  if (result is! _Json ||
      result['id'] is! int ||
      result['id'] <= 0 ||
      (expectedId != null && result['id'] != expectedId) ||
      result['version'] is! int) {
    throw StateError('Сервер не подтвердил изменение закупки.');
  }
  return result;
}

bool _mustHide(FinanceApi api, Object error) =>
    financeSyncFor(api)?.denied == true ||
    error is DioException &&
        const [401, 403, 404].contains(error.response?.statusCode);

String _day(Object? value) {
  final date = DateTime.tryParse('$value');
  if (date == null) return '—';
  return '${_two(date.day)}.${_two(date.month)}.${date.year}';
}

String _two(int i) => i.toString().padLeft(2, '0');
String _iso(DateTime date) => date.toIso8601String().substring(0, 10);
String _rubles(int cents) => '${cents ~/ 100},${_two(cents % 100)}';

Future<T?> _open<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push(MaterialPageRoute<T>(builder: (_) => page));

class PurchasesScreen extends StatelessWidget {
  const PurchasesScreen({
    super.key,
    this.purchaseId,
    this.incidentId,
    this.create = false,
  });
  final int? purchaseId;
  final int? incidentId;
  final bool create;

  @override
  Widget build(BuildContext context) => _PurchaseWorkspace(
    title: 'Закупки',
    root: (_, session, back) => purchaseId == null
        ? _Queue(session, back: back, incidentId: incidentId, create: create)
        : _Detail(session, purchaseId!, back: back),
  );
}

/// Administration has its own entry point. It never opens the order queue.
class PurchaseSettingsScreen extends StatelessWidget {
  const PurchaseSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) => _PurchaseWorkspace(
    title: 'Настройки закупок',
    root: (inner, session, back) => Scaffold(
      appBar: AppBar(leading: back, title: const Text('Настройки закупок')),
      body: !session.can('finance.manage')
          ? const Center(child: Text('Нет права на настройку финансов.'))
          : SafeArea(
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  FinanceSyncBar(api: session.api, keys: const ['/context']),
                  for (final (icon, title, hint, page) in [
                    (
                      Icons.account_balance_wallet_outlined,
                      'Бюджеты домов',
                      'Утвердите лимит статьи на период и проверьте остаток.',
                      _Budgets(session),
                    ),
                    (
                      Icons.assignment_ind_outlined,
                      'Директор и замещение',
                      'Назначьте получателя заявлений и выберите, когда резервировать деньги.',
                      _Settings(session),
                    ),
                    (
                      Icons.description_outlined,
                      'Форма внутреннего акта',
                      'Подготовьте название и подписи. Проверьте образец для печати.',
                      _ActTemplate(session),
                    ),
                    (
                      Icons.inventory_2_outlined,
                      'Каталог товаров',
                      'Найдите позицию по модели или добавьте новый товар для смет.',
                      _Catalog(session, choose: false),
                    ),
                  ])
                    Card(
                      clipBehavior: Clip.antiAlias,
                      margin: const EdgeInsets.only(bottom: 12),
                      child: InkWell(
                        onTap: () => _open<_Json>(inner, page),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 8,
                            children: [
                              PurchaseHeading(
                                title,
                                icon: icon,
                                trailing: const Icon(
                                  Icons.chevron_right_rounded,
                                ),
                              ),
                              Text(
                                hint,
                                style: Theme.of(inner).textTheme.bodyMedium,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
    ),
  );
}

/// All purchase routes and forms are scoped to one authenticated session.
class _PurchaseWorkspace extends ConsumerStatefulWidget {
  const _PurchaseWorkspace({required this.title, required this.root});

  final String title;
  final Widget Function(BuildContext, _Session, Widget) root;

  @override
  ConsumerState<_PurchaseWorkspace> createState() => _PurchaseWorkspaceState();
}

class _PurchaseWorkspaceState extends ConsumerState<_PurchaseWorkspace>
    with FinanceLiveState<_PurchaseWorkspace> {
  final _navigator = GlobalKey<NavigatorState>();
  late final _api = ref.read(financeApiProvider);
  late Future<dynamic> _context = _api.get('/context');

  Future<void> _retryContext() async {
    if (financeSyncFor(_api)?.denied == true) {
      setState(() {});
      return;
    }
    try {
      await _context;
    } catch (_) {
      if (mounted &&
          !financeIsOffline(_api) &&
          financeSyncFor(_api)?.denied != true) {
        setState(() => _context = _api.get('/context'));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final api = ref.watch(financeApiProvider);
    watchFinance(api, _retryContext);
    if (!identical(_api, api)) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: const Center(
          child: Text('Сеанс или доступ изменился. Откройте закупки заново.'),
        ),
      );
    }
    final rights = ref.watch(permissionStateProvider);
    final identity = ref.watch(offlineIdentityProvider);
    final workspace = FutureBuilder(
      future: _context,
      builder: (context, snapshot) {
        if (!snapshot.hasData ||
            snapshot.connectionState != ConnectionState.done) {
          return Scaffold(
            appBar: AppBar(title: Text(widget.title)),
            body: _Loading(
              snapshot.error,
              () => setState(() => _context = api.get('/context')),
              api: api,
            ),
          );
        }
        final session = _Session(api, snapshot.data, rights, identity);
        return NavigatorPopHandler<void>(
          onPopWithResult: (_) => _navigator.currentState?.maybePop(),
          child: Navigator(
            key: _navigator,
            onGenerateRoute: (settings) {
              // The guide uses the nearest navigator. Resolve Pulse AI through
              // the app's route factory while keeping it in this session.
              if (settings.name == FinanceInsightRequest.route) {
                return Navigator.of(
                  context,
                  rootNavigator: true,
                ).widget.onGenerateRoute?.call(settings);
              }
              return MaterialPageRoute<void>(
                settings: settings,
                builder: (inner) {
                  final back = BackButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                  );
                  return widget.root(inner, session, back);
                },
              );
            },
          ),
        );
      },
    );
    final sync = financeSyncFor(api);
    if (sync == null) return workspace;
    return ListenableBuilder(
      listenable: sync,
      child: workspace,
      builder: (_, child) => sync.denied
          ? Scaffold(
              appBar: AppBar(title: Text(widget.title)),
              body: SafeArea(
                child: ListView(children: [FinanceSyncBar(api: api)]),
              ),
            )
          : child!,
    );
  }
}

class _Session {
  _Session(this.api, this.info, this.rights, this.identity);
  final OfflineIdentity identity;
  final FinanceApi api;
  final _Json info;
  final PermissionSnapshot rights;
  final _reading = <int, Future<_Json>>{};

  // The card and any form over it share just the in-flight GET for a signal.
  Future<_Json> liveOrder(int id) => _reading.putIfAbsent(id, () async {
    try {
      // Let all subscribers to the same broadcast reach the shared request.
      await Future<void>.delayed(Duration.zero);
      return await api.get('/purchases/$id') as _Json;
    } finally {
      _reading.remove(id);
    }
  });

  bool can(String key) =>
      rights.hasPermission(key) &&
      (info['permissions'] as List?)?.contains(key) == true;
  String get today => info['today'];
}
