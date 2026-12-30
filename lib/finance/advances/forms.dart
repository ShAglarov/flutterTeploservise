import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../screens/org_requisites_screen.dart';
import '../../services/tenant_service.dart';
import '../../widgets/private_document_viewer.dart';
import 'api.dart';
import 'form_status.dart';

typedef _Map = Map<String, dynamic>;

List<_Map> _rows(dynamic value) =>
    (value as List? ?? const []).whereType<_Map>().toList();

/// Called from a specific order or report. Only server-authorized rows are shown.
Future<void> openAdvanceForms(
  BuildContext context,
  AdvanceScope scope, {
  String? kind,
  String? ref,
}) async {
  final session = TenantService.sessionGeneration;
  await Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (context) => _Session(
        session: session,
        child: Scaffold(
          appBar: AppBar(title: const Text('Документы')),
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: FormsSection(scope: scope, kind: kind, ref: ref),
            ),
          ),
        ),
      ),
    ),
  );
}

class _Session extends ConsumerWidget {
  const _Session({required this.session, required this.child});
  final int session;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(tenantSessionProvider) == session) return child;
    return const Scaffold(
      body: Center(child: Text('Сеанс изменился. Откройте документы заново.')),
    );
  }
}

class FormsSection extends StatefulWidget {
  const FormsSection({super.key, required this.scope, this.kind, this.ref});
  final AdvanceScope scope;
  final String? kind;
  final String? ref;

  @override
  State<FormsSection> createState() => _FormsSectionState();
}

class _FormsSectionState extends State<FormsSection> {
  AdvanceScope get scope => widget.scope;
  int? get id => scope.purchase?['id'] as int?;
  String get base => '/forms/$id';
  List<_Map> rows = [];
  List<_Map> versions = [];
  List<_Map> originals = [];
  int? version;
  int generation = 0;
  bool loading = true;
  bool busy = false;
  String? error;
  String query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(FormsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget.scope;
    if (old.api != scope.api ||
        old.purchase?['id'] != id ||
        old.purchase?['version'] != scope.purchase?['version'] ||
        old.contextData['organization_id'] !=
            scope.contextData['organization_id'] ||
        old.contextData['user_id'] != scope.contextData['user_id'] ||
        old.contextData['rights'].toString() !=
            scope.contextData['rights'].toString() ||
        oldWidget.kind != widget.kind ||
        oldWidget.ref != widget.ref) {
      query = '';
      _load();
    }
  }

  String _message(Object e) => e is AdvanceException
      ? e.message
      : 'Не удалось получить документ. Проверьте соединение и повторите.';

  Future<void> _load() async {
    final token = ++generation;
    setState(() {
      loading = true;
      error = null;
      rows = [];
      versions = [];
      originals = [];
      busy = false;
    });
    try {
      final result =
          await scope.api.get(id == null ? '' : '$base/list') as _Map;
      if (!mounted || token != generation) return;
      rows = id == null
          ? _rows(result['purchases'])
          : _rows(result['forms'])
                .where(
                  (r) =>
                      (widget.kind == null || widget.kind == r['kind']) &&
                      (widget.ref == null || widget.ref == r['ref']),
                )
                .toList();
      versions = _rows(result['versions']);
      originals = _rows(result['originals']);
      version = result['version'] as int?;
    } catch (e) {
      if (!mounted || token != generation) return;
      error = _message(e);
    }
    if (mounted && token == generation) setState(() => loading = false);
  }

  Future<void> _act(Future<void> Function() fn) async {
    if (busy) return;
    final token = generation;
    setState(() => busy = true);
    try {
      await fn();
    } catch (e) {
      if (mounted && token == generation) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(_message(e))));
      }
    } finally {
      if (mounted && token == generation) setState(() => busy = false);
    }
  }

  Future<void> _preview(_Map row, {bool details = false}) async {
    final session = TenantService.sessionGeneration;
    final api = scope.api;
    final path = '$base/${row['kind']}/pdf';
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => _Session(
          session: session,
          child: PrivateDocumentViewerScreen(
            title: row['title'],
            filename: "${row['filename']}.pdf",
            mimeType: 'application/pdf',
            loadBytes: () => api.bytes(
              path,
              query: {'ref': row['ref'], if (details) 'requisites': true},
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _archive(_Map row, String fmt) async {
    await scope.command(
      'forms.archive',
      {'kind': row['kind'], 'ref': row['ref'], 'fmt': fmt},
      purchaseId: id,
      version: version,
    );
    if (!mounted) return;
    await _load();
  }

  Future<void> _revise(_Map row, _Map previous) async {
    final token = generation;
    final file = await scope.upload('form');
    if (!mounted || token != generation || file == null) return;
    final pair = {'file_id': file, 'base_id': previous['file_id']};
    final result = await scope.api.get('$base/compare', query: pair) as _Map;
    if (!mounted || token != generation) return;
    final session = TenantService.sessionGeneration;
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => _Session(session: session, child: _Compare(result)),
    );
    if (!mounted || token != generation || reason == null) return;
    await scope.command(
      'forms.revise',
      {
        ...pair,
        'kind': row['kind'],
        'ref': row['ref'],
        'fmt': 'docx',
        'sha256': result['sha256'],
        'reason': reason,
        'checked': true,
      },
      purchaseId: id,
      version: version,
    );
    if (mounted) await _load();
  }

  Future<void> _source(String section) async {
    await Navigator.of(
      context,
    ).pushNamed('/finance/advances/$id', arguments: {'section': section});
    if (mounted) await _load();
  }

  Future<void> _requisites() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => const OrgRequisitesScreen()),
    );
    if (mounted) await _load();
  }

  Widget _document(_Map row) {
    final history = versions
        .where((v) => v['kind'] == row['kind'] && v['ref'] == row['ref'])
        .toList();
    final lastWord = history.where((v) => v['fmt'] == 'docx').firstOrNull;
    final missing = (row['missing'] as List? ?? const []).join(', ');
    final ref = row['ref'] as String;
    final code = row['kind'] as String;
    final section = switch (code) {
      'pko' || 'rko' => 'cash',
      'ao1' => 'expense',
      'transfer_request' => 'staff',
      'proxy' => 'activity',
      _ => 'purchases',
    };
    return ExpansionTile(
      key: ValueKey('$id-$code-$ref'),
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: 12),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      initiallyExpanded: widget.kind != null || rows.length == 1,
      title: Text(row['title']),
      subtitle: missing.isNotEmpty
          ? const Text('Предварительный бланк')
          : history.isEmpty
          ? null
          : Text('Редакций в архиве — ${history.length}'),
      children: [
        if (missing.isNotEmpty) ...[
          Text('Нужно заполнить или проверить — $missing.'),
          Wrap(
            children: [
              TextButton(
                onPressed: busy ? null : () => _act(() => _source(section)),
                child: const Text('К исходным данным'),
              ),
              if (scope.can('advance.manage'))
                TextButton(
                  onPressed: busy ? null : () => _act(_requisites),
                  child: const Text('Реквизиты организации'),
                ),
            ],
          ),
        ],
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            FilledButton.tonalIcon(
              onPressed: busy ? null : () => _act(() => _preview(row)),
              icon: const Icon(Icons.print_outlined),
              label: const Text('Просмотр и печать'),
            ),
            for (final fmt in ['pdf', 'docx'])
              OutlinedButton.icon(
                onPressed: busy
                    ? null
                    : () => _act(
                        () => scope.api.save(
                          '$base/$code/$fmt',
                          "${row['filename']}.$fmt",
                          query: {'ref': ref},
                        ),
                      ),
                icon: const Icon(Icons.download_outlined),
                label: Text(fmt == 'pdf' ? 'PDF' : 'Word'),
              ),
          ],
        ),
        if (row['bank_details'] == true)
          TextButton(
            onPressed: busy
                ? null
                : () => _act(() => _preview(row, details: true)),
            child: const Text('Открыть с проверенными реквизитами'),
          ),
        for (final file in originals.where(
          (f) => f['kind'] == code && f['ref'] == ref,
        ))
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.verified_outlined),
            title: const Text('Скачать исходный файл'),
            subtitle: Text(
              [
                if (file['signer'] != null) file['signer'],
                if (file['signed_on'] != null) file['signed_on'],
                if (file['storage'] != null) file['storage'],
              ].join(', '),
            ),
            onTap: busy
                ? null
                : () => _act(
                    () => scope.api.save(
                      "/files/${file['file_id']}",
                      file['filename'],
                    ),
                  ),
          ),
        if (row['can_archive'] == true)
          Wrap(
            children: [
              for (final fmt in ['pdf', 'docx'])
                TextButton.icon(
                  onPressed: busy ? null : () => _act(() => _archive(row, fmt)),
                  icon: const Icon(Icons.archive_outlined),
                  label: Text(fmt == 'pdf' ? 'В архив PDF' : 'В архив Word'),
                ),
            ],
          ),
        if (row['can_revise'] == true && lastWord != null)
          TextButton.icon(
            onPressed: busy ? null : () => _act(() => _revise(row, lastWord)),
            icon: const Icon(Icons.difference_outlined),
            label: const Text('Сравнить изменённый Word'),
          ),
        if (history.isNotEmpty)
          Text('Архив редакций', style: Theme.of(context).textTheme.titleSmall),
        for (final v in history)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              "№ ${v['version']}  ${v['fmt'].toString().toUpperCase()}  ${v['date']}",
            ),
            subtitle: Text(
              [
                "${v['actor_name']}, шаблон ${v['template']}, заявка v${v['source_version']}",
                if (v['base_id'] != null) "Правка Word. ${v['reason']}",
              ].join('\n'),
            ),
            trailing: const Icon(Icons.download_outlined),
            onTap: busy
                ? null
                : () => _act(
                    () => scope.api.save(
                      "$base/archive/${v['file_id']}",
                      "${row['filename']}-v${v['version']}.${v['fmt']}",
                    ),
                  ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const LinearProgressIndicator();
    if (error != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(error!),
          TextButton(onPressed: _load, child: const Text('Повторить')),
        ],
      );
    }
    final theme = Theme.of(context).textTheme;
    final filtered = rows.where((r) {
      if (query.isEmpty) return true;
      final data = id == null
          ? [r['id'], r['state']?['number'], r['data']?['purpose']]
          : [r['title'], r['group']];
      return data.join(' ').toLowerCase().contains(query);
    }).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          id == null ? 'Выберите заявку' : 'Формы и редакции',
          style: theme.titleMedium,
        ),
        if (id != null)
          const Text(
            'Печать не меняет расчёты. Сохраните Word в архив, чтобы потом сравнить правки.',
          ),
        if (rows.length > 4)
          TextField(
            key: ValueKey('forms-query-$id'),
            onChanged: (v) => setState(() => query = v.trim().toLowerCase()),
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: id == null ? 'Номер или цель' : 'Название формы',
            ),
          ),
        if (busy && ModalRoute.isCurrentOf(context) == true)
          const LinearProgressIndicator(),
        if (filtered.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              query.isNotEmpty
                  ? 'Ничего не найдено'
                  : id == null
                  ? 'Нет доступных заявок'
                  : 'Для этой заявки пока нет доступных форм.',
            ),
          ),
        if (id == null)
          for (final r in filtered)
            ListTile(
              title: Text(r['data']?['purpose'] ?? 'Заявка'),
              subtitle: Text("№ ${r['state']?['number'] ?? r['id']}"),
              trailing: const Icon(Icons.chevron_right),
              onTap: busy ? null : () => _act(() => scope.open(r['id'] as int)),
            )
        else
          for (final group in filtered.map((r) => r['group']).toSet()) ...[
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(
                group,
                style: theme.titleSmall?.copyWith(
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
            ),
            for (final row in filtered.where((r) => r['group'] == group))
              _document(row),
          ],
      ],
    );
  }
}

class _Compare extends StatefulWidget {
  const _Compare(this.data);
  final _Map data;

  @override
  State<_Compare> createState() => _CompareState();
}

class _CompareState extends State<_Compare> with AdvanceEditor<_Compare> {
  String reason = '';
  bool checked = false;

  @override
  Widget build(BuildContext context) {
    final changes = _rows(widget.data['changes']);
    return AlertDialog(
      scrollable: true,
      title: const Text('Сверка с архивом Word'),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "Изменено абзацев — ${widget.data['count']}. Показаны первые 60 изменений текста и таблиц. "
            "Сверьте также оформление, изображения и колонтитулы в Word.",
          ),
          for (final change in changes) ...[
            const Divider(),
            Text("Было — ${change['before']}"),
            Text("Стало — ${change['after']}"),
          ],
          TextField(
            maxLength: 500,
            decoration: const InputDecoration(labelText: 'Причина изменения'),
            onChanged: (v) => setState(() => reason = v.trim()),
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Изменения проверены. Исходная версия останется в архиве.',
            ),
            value: checked,
            onChanged: (v) => setState(() => checked = v == true),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Отмена'),
        ),
        FilledButton(
          onPressed: !checked || reason.isEmpty
              ? null
              : () => Navigator.pop(context, reason),
          child: const Text('Сохранить новую редакцию'),
        ),
      ],
    );
  }
}
