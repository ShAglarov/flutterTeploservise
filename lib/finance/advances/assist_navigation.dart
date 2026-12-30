import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/tenant_service.dart';
import 'api.dart';
import 'assist_links.dart';
import 'hub.dart';

/// Parse the same target for a push, a settings entry or a pasted app route.
/// Never turn a malformed card link into a new purchase.
class AdvanceTarget {
  const AdvanceTarget._(this.section, this.ids);
  static const home = AdvanceTarget._(null, {});
  final String? section;
  final Map<String, int> ids;

  static const _sections = {
    'purchases',
    'cash',
    'bank',
    'expense',
    'staff',
    'records',
    'assist',
    'reports',
    'activity',
    'annual',
    'tasks',
    'forms',
    'export',
    'mine',
    'approval',
    'issue',
    'return',
    'reimburse',
    'check',
    'overdue',
    'access',
    'legacy',
    'history',
    'transition',
  };
  static const _ids = {
    'purchase_id',
    'incident_id',
    'record_id',
    'house_id',
    'work_id',
    'organization_id',
    'buyer_id',
    'shift_id',
  };

  static AdvanceTarget? parse(RouteSettings settings) {
    final name = settings.name;
    if (name == null || name.length > 512) return null;
    final raw = name.split('?').first;
    final match = RegExp(
      r'^/finance/advances(?:/([1-9][0-9]{0,9}))?/?$',
    ).firstMatch(raw);
    final uri = Uri.tryParse(name);
    if (match == null || uri == null || uri.hasFragment) return null;
    final map = <String, Object>{};
    if (match[1] != null) map['purchase_id'] = match[1]!;
    try {
      for (final entry in uri.queryParametersAll.entries) {
        if (entry.value.length != 1 || map.containsKey(entry.key)) return null;
        map[entry.key] = entry.value.single;
      }
    } on FormatException {
      return null;
    }
    final args = settings.arguments;
    if (args is int) {
      if (map.containsKey('purchase_id')) return null;
      map['purchase_id'] = args;
    } else if (args is Map) {
      for (final entry in args.entries) {
        if (entry.value == null) continue;
        final key = entry.key;
        if (key is! String ||
            (map.containsKey(key) && '${map[key]}' != '${entry.value}')) {
          return null;
        }
        map[key] = entry.value;
      }
    } else if (args != null) {
      return null;
    }
    final section = map.remove('section');
    if (section != null &&
        (section is! String || !_sections.contains(section))) {
      return null;
    }
    final ids = <String, int>{};
    for (final entry in map.entries) {
      if (!_ids.contains(entry.key) ||
          !RegExp(r'^[1-9][0-9]{0,9}$').hasMatch('${entry.value}')) {
        return null;
      }
      final id = int.parse('${entry.value}');
      if (id > 2147483647) return null;
      ids[entry.key] = id;
    }
    if (section != 'records' &&
        (ids.containsKey('record_id') || ids.containsKey('work_id'))) {
      return null;
    }
    if (ids.containsKey('buyer_id') ||
        ids.containsKey('shift_id') ||
        (ids.containsKey('house_id') && section != 'records')) {
      if (section != null ||
          ids.keys.where((key) => key != 'organization_id').length != 1) {
        return null;
      }
    }
    return AdvanceTarget._(section as String?, ids);
  }

  String? get filter => section == null
      ? const [
          'house_id',
          'buyer_id',
          'shift_id',
        ].where(ids.containsKey).firstOrNull
      : null;
}

class AdvanceDestination extends ConsumerStatefulWidget {
  const AdvanceDestination(this.target, {super.key});
  final AdvanceTarget target;
  @override
  ConsumerState<AdvanceDestination> createState() => _DestinationState();
}

class _DestinationState extends ConsumerState<AdvanceDestination> {
  late final int? org = ref.read(currentOrganizationProvider);
  late final int session = ref.read(tenantSessionProvider);
  @override
  Widget build(BuildContext context) {
    final target = widget.target;
    final ids = target.ids;
    final currentOrg = ref.watch(currentOrganizationProvider);
    final currentSession = ref.watch(tenantSessionProvider);
    if (org == null ||
        org != currentOrg ||
        session != currentSession ||
        (ids['organization_id'] ?? org) != org) {
      return Scaffold(
        appBar: AppBar(title: const Text(advanceTitle)),
        body: const Center(
          child: Text('Сеанс изменился. Откройте раздел заново.'),
        ),
      );
    }
    if (target.filter case final key?) {
      final api = ref.watch(advanceApiProvider);
      return _Related(
        key: ObjectKey(api),
        api: api,
        org: org!,
        field: key,
        id: ids[key]!,
      );
    }
    // AdvanceHub checks live advance.* rights (including RSO) and reloads
    // the target card. Never pass this path through the UK accounting guard.
    return AdvanceHub(
      purchaseId: ids['purchase_id'],
      section: target.section,
      incidentId: ids['incident_id'],
      recordId: ids['record_id'],
      houseId: ids['house_id'],
      workId: ids['work_id'],
    );
  }
}

class _Related extends StatefulWidget {
  const _Related({
    required super.key,
    required this.api,
    required this.org,
    required this.field,
    required this.id,
  });
  final AdvanceApi api;
  final int org, id;
  final String field;
  @override
  State<_Related> createState() => _RelatedState();
}

class _RelatedState extends State<_Related> {
  late Future<dynamic> page = _load();
  int offset = 0;
  Future<dynamic> _load() => widget.api.post('/assist/query', {
    'mode': 'search',
    widget.field: widget.id,
    'limit': 20,
    'offset': offset,
  });
  void _go(int delta) {
    setState(() {
      offset += delta;
      page = _load();
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(switch (widget.field) {
        'buyer_id' => 'Заявки сотрудника',
        'house_id' => 'Заявки по дому',
        _ => 'Подотчёт за смену',
      }),
    ),
    body: SafeArea(
      child: FutureBuilder<dynamic>(
        future: page,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final data = snapshot.data;
          if (data is! Map ||
              data['organization_id'] != widget.org ||
              data['items'] is! List) {
            return Center(
              child: TextButton(
                onPressed: () => _go(0),
                child: const Text('Проверить доступ и повторить'),
              ),
            );
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text('${data['organization']} · ${data['period']}'),
              const SizedBox(height: 8),
              Text(data['text']),
              for (final row in (data['items'] as List).whereType<Map>())
                ListTile(
                  title: Text(row['title']),
                  subtitle: Text(row['hint']),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    await Navigator.pushNamed(
                      context,
                      '$advancePath/${row['purchase_id']}',
                    );
                    if (mounted) _go(0);
                  },
                ),
              Wrap(
                children: [
                  if (offset > 0)
                    TextButton(
                      onPressed: () => _go(-20),
                      child: const Text('Назад'),
                    ),
                  if (offset + 20 < data['total'])
                    TextButton(
                      onPressed: () => _go(20),
                      child: const Text('Дальше'),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    ),
  );
}
