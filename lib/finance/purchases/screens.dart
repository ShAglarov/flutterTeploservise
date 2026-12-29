import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../models/incident_models.dart';
import '../../providers/incident_providers.dart';
import '../../services/permission_service.dart';
import '../finance_api.dart';
import 'documents.dart';

part 'actions.dart';
part 'detail.dart';
part 'editor.dart';
part 'queue.dart';
part 'widgets.dart';

typedef _Json = Map<String, dynamic>;

List<_Json> _rows(dynamic value) => (value as List? ?? const []).cast<_Json>();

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

/// All purchase routes and forms are scoped to one authenticated session.
class PurchasesScreen extends ConsumerStatefulWidget {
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
  ConsumerState<PurchasesScreen> createState() => _PurchasesScreenState();
}

class _PurchasesScreenState extends ConsumerState<PurchasesScreen> {
  final _navigator = GlobalKey<NavigatorState>();
  late final _api = ref.read(financeApiProvider);
  late Future<dynamic> _context = _api.get('/context');

  @override
  Widget build(BuildContext context) {
    final api = ref.watch(financeApiProvider);
    if (!identical(_api, api)) {
      return Scaffold(
        appBar: AppBar(title: const Text('Закупки')),
        body: const Center(
          child: Text('Сеанс или доступ изменился. Откройте закупки заново.'),
        ),
      );
    }
    final rights = ref.watch(permissionStateProvider);
    return FutureBuilder(
      future: _context,
      builder: (context, snapshot) {
        if (!snapshot.hasData ||
            snapshot.connectionState != ConnectionState.done) {
          return Scaffold(
            appBar: AppBar(title: const Text('Закупки')),
            body: _Loading(
              snapshot.error,
              () => setState(() => _context = api.get('/context')),
            ),
          );
        }
        final session = _Session(api, snapshot.data, rights);
        return NavigatorPopHandler<void>(
          onPopWithResult: (_) => _navigator.currentState?.maybePop(),
          child: Navigator(
            key: _navigator,
            onGenerateRoute: (settings) => MaterialPageRoute<void>(
              settings: settings,
              builder: (_) {
                final back = BackButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                );
                if (widget.purchaseId case final id?) {
                  return _Detail(session, id, back: back);
                }
                return _Queue(
                  session,
                  back: back,
                  incidentId: widget.incidentId,
                  create: widget.create,
                );
              },
            ),
          ),
        );
      },
    );
  }
}

class _Session {
  const _Session(this.api, this.info, this.rights);
  final FinanceApi api;
  final _Json info;
  final PermissionSnapshot rights;

  bool can(String key) =>
      rights.hasPermission(key) && (info['permissions'] as List).contains(key);
  String get today => info['today'];
}
