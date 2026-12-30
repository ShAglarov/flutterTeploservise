import 'dart:async';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:universal_io/io.dart' show Directory, File, FileSystemException;

import '../../services/file_export_helper.dart';
import '../../utils/platform_info.dart';
import 'api.dart';

const _basis = {
  'movement': 'Движения',
  'request': 'Заявка',
  'issue': 'Выдача',
  'expense': 'Расход',
  'closed': 'Закрытие',
};
const _financial = ['advance.account', 'advance.read', 'advance.approve'];
const _sources = [
  ..._financial,
  'advance.buy',
  'advance.create',
  'advance.cash',
  'advance.bank',
  'advance.material',
  'advance.records',
];

String _size(num value) => value < 1048576
    ? '${(value / 1024).ceil()} КБ'
    : '${(value / 1048576).toStringAsFixed(1).replaceFirst('.', ',')} МБ';

String _day(Object? value, {bool time = false}) {
  final date = DateTime.tryParse('$value');
  if (date == null) return '—';
  return DateFormat(
    time ? 'dd.MM.yyyy HH:mm' : 'dd.MM.yyyy',
  ).format(date.toLocal());
}

class ExportSection extends StatelessWidget {
  const ExportSection({super.key, required this.scope});
  final AdvanceScope scope;

  @override
  Widget build(BuildContext context) {
    if (!scope.can('advance.export') || !_sources.any(scope.can)) {
      return const SizedBox.shrink();
    }
    if (scope.purchase == null && !_financial.any(scope.can)) {
      return const Text(
        'Откройте доступную заявку, чтобы скачать её документы. Для отбора за период нужен доступ к финансовым реестрам.',
      );
    }
    final data = scope.contextData;
    // Dispose all previous metadata and ignore late responses after a session or scope change.
    return _Packages(
      key: ValueKey((
        data['organization_id'],
        data['user_id'],
        scope.purchase?['id'],
        scope.purchase?['version'],
        data['rights'].toString(),
        scope.api,
      )),
      scope: scope,
    );
  }
}

class _Packages extends StatefulWidget {
  const _Packages({super.key, required this.scope});
  final AdvanceScope scope;

  @override
  State<_Packages> createState() => _PackagesState();
}

class _PackagesState extends State<_Packages> with WidgetsBindingObserver {
  int? get _id => widget.scope.purchase?['id'] as int?;
  AdvanceApi get _api => widget.scope.api;
  late DateTimeRange _period;
  String _basisKey = 'movement';
  final _formats = <String>{'pdf'};
  List<AdvanceJson> _jobs = [];
  AdvanceJson? _preview;
  String? _error;
  bool _busy = false;
  bool _checking = false;
  int _epoch = 0;
  Timer? _timer;
  Directory? _shared;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final today =
        DateTime.tryParse('${widget.scope.contextData['today']}') ??
        DateTime.now();
    _period = DateTimeRange(
      start: DateTime(today.year, today.month),
      end: today,
    );
    unawaited(_list());
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_remove(_shared));
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_busy) {
      unawaited(_list());
    } else if (state == AppLifecycleState.paused) {
      _timer?.cancel();
      setState(() {
        _preview = null;
        _jobs = [];
        _epoch++;
      });
    }
  }

  AdvanceJson get _selection => {
    if (_id != null)
      'purchase_id': _id
    else ...{
      'from_date': DateFormat('yyyy-MM-dd').format(_period.start),
      'to_date': DateFormat('yyyy-MM-dd').format(_period.end),
      'basis': _basisKey,
    },
    'formats': _formats.toList(),
  };

  void _edit(VoidCallback change) {
    setState(() {
      change();
      _preview = null;
      _error = null;
    });
  }

  String _message(Object error) {
    if (error is AdvanceException) {
      return switch (error.statusCode) {
        401 || 403 => 'Доступ изменился. Откройте раздел заново.',
        404 =>
          'Нет доступных документов или истёк срок пакета. Проверьте отбор.',
        409 => 'Состав изменился. Проверьте комплект заново.',
        413 => 'Пакет превышает 256 МБ. Сократите период выгрузки.',
        429 => 'Дождитесь сборки или отмените одно из заданий.',
        _ => 'Не удалось получить пакет. Проверьте соединение и повторите.',
      };
    }
    return 'Не удалось выполнить действие. Повторите попытку.';
  }

  Future<void> _list() async {
    _timer?.cancel();
    final epoch = ++_epoch;
    try {
      final result = await _api.get('/export/jobs');
      if (!mounted || epoch != _epoch) return;
      final rows = (result['jobs'] as List).cast<AdvanceJson>();
      setState(() {
        _jobs = rows
            .where((j) => _id == null || j['selection']['purchase_id'] == _id)
            .toList();
      });
      if (_jobs.isNotEmpty) {
        _timer = Timer(Duration(seconds: _jobs.any(_pending) ? 2 : 30), _list);
      }
    } catch (e) {
      if (!mounted || epoch != _epoch) return;
      setState(() {
        _jobs = [];
        _preview = null;
        _error = _message(e);
      });
    }
  }

  bool _pending(AdvanceJson job) =>
      ['queued', 'building'].contains(job['status']);

  Future<void> _run(
    Future<void> Function() task, {
    bool checking = false,
  }) async {
    if (_busy) return;
    _timer?.cancel();
    _epoch++;
    setState(() {
      _busy = true;
      _checking = checking;
      _error = null;
    });
    try {
      await task();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _preview = null;
        _jobs = [];
        _error = _message(e);
      });
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _checking = false;
        });
        if (_error == null) unawaited(_list());
      }
    }
  }

  Future<void> _inspect([AdvanceJson? previous]) => _run(() async {
    if (previous != null) {
      _edit(() {
        _formats
          ..clear()
          ..addAll((previous['formats'] as List).cast<String>());
        if (_id == null) {
          _basisKey = previous['basis'] as String;
          _period = DateTimeRange(
            start: DateTime.parse(previous['from_date']),
            end: DateTime.parse(previous['to_date']),
          );
        }
      });
    }
    final epoch = _epoch;
    final result = await _api.post('/export/preview', _selection);
    if (!mounted || epoch != _epoch) return;
    setState(() => _preview = result as AdvanceJson);
  }, checking: true);

  Future<void> _start() => _run(() async {
    final preview = _preview!;
    final result = await _api.post('/export/jobs', {
      ..._selection,
      'fingerprint': preview['fingerprint'],
      'allow_incomplete': preview['complete'] == false,
    });
    if (!mounted) return;
    setState(() {
      _preview = null;
      _jobs = [
        result as AdvanceJson,
        ..._jobs.where((j) => j['id'] != result['id']),
      ];
    });
  });

  Future<void> _pickPeriod() async {
    final result = await showDateRangePicker(
      context: context,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100, 12, 31),
      initialDateRange: _period,
      helpText: 'Период выгрузки',
      saveText: 'Выбрать',
    );
    if (result != null && mounted) _edit(() => _period = result);
  }

  Future<void> _remove(Directory? folder) async {
    if (folder == null) return;
    try {
      if (await folder.exists()) await folder.delete(recursive: true);
    } on FileSystemException {
      // The OS or a simultaneous scope disposal may have removed it.
      if (await folder.exists()) rethrow;
    }
  }

  Future<void> _download(AdvanceJson job, {bool share = false}) =>
      _run(() async {
        final path = '/export/jobs/${job['id']}/download';
        final name = job['complete'] == false
            ? 'Pulse-неполный.zip'
            : 'Pulse.zip';
        if (!share) {
          await _api.save(path, name);
          return;
        }
        final bytes = await _api.bytes(path);
        if (!mounted || sha256.convert(bytes).toString() != job['sha256']) {
          throw const AdvanceException('Проверьте контрольную сумму.');
        }
        final folder = await (await getTemporaryDirectory()).createTemp(
          'pulse-export-',
        );
        try {
          if (!mounted) return;
          _shared = folder;
          final file = File('${folder.path}/$name');
          await file.writeAsBytes(bytes, flush: true);
          if (!mounted) return;
          await FileExportHelper.exportFile(
            sourceFile: file,
            fileName: name,
            mimeType: 'application/zip',
          );
        } finally {
          _shared = null;
          await _remove(folder);
        }
      });

  Widget _inventory(AdvanceJson preview, ThemeData theme) {
    final docs = (preview['documents'] as List).cast<AdvanceJson>();
    final missing = (preview['missing'] as List).cast<String>();
    final open = preview['open_ids'] as List;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 32),
        Text(
          'Документов — ${preview['count']} · около ${_size(preview['estimated_bytes'])}',
          style: theme.textTheme.titleMedium,
        ),
        if (open.isNotEmpty)
          Text(
            'Открытых авансов на конец периода — ${open.length}. Отдельный реестр XLSX.',
          ),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text('Состав комплекта'),
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final doc in docs)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${doc['title']} · ${doc['format'].toString().toUpperCase()}',
                    ),
                    Text(
                      '${doc['signature']} · заявки ${(doc['purchase_ids'] as List).join(', ')}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
          ],
        ),
        if (missing.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            'Неполный комплект',
            style: theme.textTheme.titleMedium?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
          for (final reason in missing.take(3)) Text('• $reason'),
          if (missing.length > 3)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text('Ещё замечаний — ${missing.length - 3}'),
              expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final reason in missing.skip(3)) Text('• $reason'),
              ],
            ),
          const SizedBox(height: 8),
          const Text('Недостающие документы и данные будут отмечены в описи.'),
        ],
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _busy ? null : _start,
          child: Text(
            missing.isEmpty ? 'Собрать ZIP' : 'Собрать неполный пакет',
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }

  Widget _job(AdvanceJson job, ThemeData theme) {
    final selection = job['selection'] as AdvanceJson;
    final pid = selection['purchase_id'];
    final title = pid != null
        ? 'Заявка № $pid'
        : '${_basis[selection['basis']]} · ${_day(selection['from_date'])} — ${_day(selection['to_date'])}';
    final active = _pending(job);
    final ready = job['status'] == 'ready';
    return Card.outlined(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: theme.textTheme.titleSmall),
            Text(
              '${_day(job['created_at'], time: true)} · ${(selection['formats'] as List).join(' + ').toUpperCase()}',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            if (active) ...[
              Text(
                job['status'] == 'queued'
                    ? 'В очереди'
                    : 'Сборка · ${job['progress']}%',
              ),
              const SizedBox(height: 8),
              LinearProgressIndicator(value: (job['progress'] as num) / 100),
            ] else if (ready) ...[
              Text(
                'Готово · ${_size(job['size'])}',
                style: theme.textTheme.titleMedium,
              ),
              if (job['complete'] == false) const Text('Неполный пакет'),
              Text('Доступен до ${_day(job['expires_at'], time: true)}'),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: const Text('SHA-256'),
                children: [SelectableText(job['sha256'] as String)],
              ),
            ] else
              Text(
                job['status'] == 'cancelled'
                    ? 'Сборка отменена'
                    : 'Сборка не удалась. Проверьте документы и повторите.',
              ),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                if (ready) ...[
                  FilledButton.tonal(
                    onPressed: _busy ? null : () => _download(job),
                    child: const Text('Скачать ZIP'),
                  ),
                  if (AppPlatform.isMobile)
                    OutlinedButton(
                      onPressed: _busy
                          ? null
                          : () => _download(job, share: true),
                      child: const Text('Поделиться'),
                    ),
                ],
                if (active)
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _run(() async {
                            await _api.post(
                              '/export/jobs/${job['id']}/cancel',
                              {},
                            );
                          }),
                    child: const Text('Отменить сборку'),
                  )
                else if (pid != null && _id == null)
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _run(() => widget.scope.open(pid)),
                    child: const Text('К заявке'),
                  )
                else
                  TextButton(
                    onPressed: _busy ? null : () => _inspect(selection),
                    child: const Text('Собрать заново'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _id == null ? 'Выгрузить за период' : 'Скачать комплект',
          style: theme.textTheme.titleLarge,
        ),
        const SizedBox(height: 10),
        if (_id == null) ...[
          OutlinedButton.icon(
            onPressed: _busy ? null : _pickPeriod,
            icon: const Icon(Icons.date_range_outlined),
            label: Text(
              '${_day(_period.start)} — ${_day(_period.end)}',
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 8),
          Text('Отбирать по дате', style: theme.textTheme.titleSmall),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final option in _basis.entries)
                ChoiceChip(
                  label: Text(option.value),
                  selected: _basisKey == option.key,
                  onSelected: _busy
                      ? null
                      : (_) => _edit(() => _basisKey = option.key),
                ),
            ],
          ),
          const Text(
            'Включим связанные основания за другие даты. Незакрытые авансы покажем отдельно.',
          ),
          const SizedBox(height: 16),
        ],
        Text('Рабочие копии', style: theme.textTheme.titleSmall),
        Wrap(
          spacing: 8,
          children: [
            for (final fmt in ['pdf', 'docx'])
              FilterChip(
                label: Text(fmt.toUpperCase()),
                selected: _formats.contains(fmt),
                onSelected: _busy
                    ? null
                    : (selected) {
                        if (!selected && _formats.length == 1) return;
                        _edit(
                          () => selected
                              ? _formats.add(fmt)
                              : _formats.remove(fmt),
                        );
                      },
              ),
          ],
        ),
        const Text(
          'Доступные оригиналы и опись входят в ZIP. Архив удалится через 24 часа.',
        ),
        const SizedBox(height: 12),
        if (_error != null)
          Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
        if (_busy) const LinearProgressIndicator(),
        if (_preview == null)
          FilledButton.tonal(
            onPressed: _busy ? null : _inspect,
            child: Text(
              _checking ? 'Проверяем документы…' : 'Проверить комплект',
            ),
          )
        else
          _inventory(_preview!, theme),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: Text('Мои архивы', style: theme.textTheme.titleMedium),
            ),
            IconButton(
              tooltip: 'Обновить список',
              onPressed: _busy
                  ? null
                  : () {
                      setState(() => _error = null);
                      unawaited(_list());
                    },
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        if (_jobs.isEmpty && _error == null)
          const Text('Доступных архивов пока нет.'),
        for (final job in _jobs) _job(job, theme),
      ],
    );
  }
}
