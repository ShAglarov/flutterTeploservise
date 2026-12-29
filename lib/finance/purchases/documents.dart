import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../services/permission_service.dart';
import '../../widgets/private_document_viewer.dart';
import '../finance_api.dart';

typedef _Json = Map<String, dynamic>;

const _labels = {
  'statement': 'Подписанное заявление',
  'offer': 'Предложение поставщика',
  'defect': 'Дефектная ведомость',
  'photo': 'Фото маркировки',
  'act_form': 'Форма акта для печати',
  'act': 'Подписанный акт',
  'receipt': 'Документ об оплате',
  'acceptance': 'Приёмка поставки',
  'repair': 'Акт выполненных работ',
  'clarification': 'Уточняющий документ',
};

String _date(String day) => day.split('-').reversed.join('.');

String _actTitle(_Json order) =>
    order['decision']?['act_template']?['title'] as String? ?? 'Акт на закупку';

/// Lives inside the authenticated PurchasesScreen navigator. No local or public URLs.
class PurchaseDocuments extends ConsumerStatefulWidget {
  const PurchaseDocuments({
    super.key,
    required this.purchase,
    required this.onChanged,
  });

  final Map<String, dynamic> purchase;
  final Future<void> Function() onChanged;

  @override
  ConsumerState<PurchaseDocuments> createState() => _PurchaseDocumentsState();
}

class _PurchaseDocumentsState extends ConsumerState<PurchaseDocuments> {
  late final _api = ref.read(financeApiProvider);
  final _opened = <(int, int)>{};
  bool _busy = false;
  String? _error;

  _Json get _order => widget.purchase;
  String get _root => '/purchases/${_order['id']}/documents';
  List<_Json> get _docs => (_order['documents'] as List).cast<_Json>();
  List<String> get _kinds => (_order['upload_kinds'] as List).cast<String>();

  Future<void> _open(
    String title,
    String filename,
    String mime,
    String path, {
    Map<String, dynamic>? query,
    (int, int)? mark,
  }) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PrivateDocumentViewerScreen(
          title: title,
          filename: filename,
          mimeType: mime,
          loadBytes: () async {
            final bytes = await _api.bytes(path, query: query);
            if (mounted && mark != null) setState(() => _opened.add(mark));
            return bytes;
          },
        ),
      ),
    );
  }

  Future<void> _save(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _error = null;
      _busy = true;
    });
    try {
      await action();
      if (mounted) await widget.onChanged();
    } catch (error) {
      if (mounted) setState(() => _error = financeError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _generate() => _save(() async {
    final doc = await _api.post('$_root/form', {'version': _order['version']});
    if (!mounted) return;
    await _open(
      'Форма для подписания · ${_actTitle(_order)}',
      'act-${doc['id']}.pdf',
      'application/pdf',
      '$_root/${doc['id']}/pages/1',
    );
  });

  Future<void> _verify(int id) async {
    final version = _order['version'];
    final yes = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (context) => AlertDialog(
        title: const Text('Проверка акта'),
        content: const Text(
          'Все листы читаемы, акт подписан и соответствует поручению? '
          'При расхождении закройте окно и запросите новое согласование.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Назад'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Подтвердить акт'),
          ),
        ],
      ),
    );
    if (!mounted || yes != true || version != _order['version']) return;
    await _save(
      () => _api.post('$_root/$id/verify', {
        'version': version,
        'matches_order': true,
      }),
    );
  }

  Future<void> _upload() async {
    final saved = await Navigator.of(context).push(
      MaterialPageRoute<bool>(
        builder: (_) => _Upload(_api, _root, _order, _kinds, _docs),
      ),
    );
    if (mounted && saved == true) await widget.onChanged();
  }

  Widget _document(_Json doc) {
    final pages = (doc['pages'] as List).cast<_Json>();
    final int id = doc['id'];
    final name =
        doc['act_title'] as String? ?? _labels[doc['kind']] ?? 'Документ';
    final status = doc['status'] == 'form' || doc['kind'] == 'act_form'
        ? 'Форма для подписания'
        : 'Копия';
    final verify =
        doc['kind'] == 'act' &&
        doc['current'] == true &&
        doc['verified_at'] == null &&
        _kinds.contains('act');
    final openedAll = pages.asMap().keys.every(
      (i) => _opened.contains((id, i)),
    );
    return ExpansionTile(
      key: ValueKey(id),
      tilePadding: EdgeInsets.zero,
      initiallyExpanded: verify,
      title: Text('$name № ${doc['number']}'),
      subtitle: Text(
        '$status · ${_date(doc['dated_on'])} · Смета ${doc['revision']} · Версия ${doc['version']}\n'
        '${doc['actor_name']}'
        "${doc['in_statement'] == true ? ' · Приложено к заявлению' : ''}"
        "${doc['in_decision'] == true ? ' · При согласовании' : ''}"
        "${doc['verifier_name'] == null ? '' : '\nПроверил(а) ${doc['verifier_name']}'}"
        "${doc['reason'] == '' ? '' : '\nПричина замены — ${doc['reason']}'}",
      ),
      children: [
        for (final (i, page) in pages.indexed)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              page['mime'] == 'application/pdf'
                  ? Icons.picture_as_pdf_outlined
                  : Icons.image_outlined,
            ),
            title: Text('${i + 1}. ${page['name']}'),
            trailing: page['rotation'] == 0
                ? null
                : IconButton(
                    tooltip: 'Открыть исходный снимок без поворота',
                    icon: const Icon(Icons.rotate_left),
                    onPressed: () => _open(
                      '$status · $name',
                      page['name'],
                      page['mime'],
                      '$_root/$id/pages/${i + 1}',
                      query: {'original': true},
                      mark: (id, i),
                    ),
                  ),
            onTap: () => _open(
              '$status · $name',
              page['name'],
              page['mime'],
              '$_root/$id/pages/${i + 1}',
              mark: (id, i),
            ),
          ),
        if (verify) ...[
          if (!openedAll)
            const Text('Откройте каждый файл перед проверкой акта.'),
          FilledButton.tonalIcon(
            onPressed: openedAll && !_busy ? () => _verify(id) : null,
            icon: const Icon(Icons.fact_check_outlined),
            label: const Text('Проверить акт'),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!ref
            .watch(permissionStateProvider)
            .hasPermission('purchase.documents') ||
        !identical(ref.watch(financeApiProvider), _api) ||
        _order['documents'] == null) {
      return const SizedBox.shrink();
    }
    final history = _docs.where((d) => d['current'] == false);
    final draft = const {'draft', 'returned'}.contains(_order['status']);
    final canPrint = draft
        ? _order['setup_error'] == null
        : (_order['revision'] as int) > 0;
    final oldRevisions = <int>{
      for (final event in _order['history'] as List? ?? const [])
        if (event['statement'] != null &&
            (draft || event['revision'] != _order['revision']))
          event['revision'] as int,
    };
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Text(
              'Закрытые документы',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const Text(
              'Эти файлы видны только сотрудникам с доступом. В ответ жильцу они не входят. '
              'Загруженные документы хранятся как копии. Электронная подпись не проверяется.',
            ),
            if (_busy) const LinearProgressIndicator(),
            if (_error != null) ...[
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              TextButton(
                onPressed: widget.onChanged,
                child: const Text('Обновить документы'),
              ),
            ],
            if (canPrint)
              OutlinedButton.icon(
                onPressed: _busy
                    ? null
                    : () => _open(
                        'Заявление',
                        'statement-${_order['id']}.pdf',
                        'application/pdf',
                        '$_root/statement.pdf',
                        query: {'version': _order['version']},
                      ),
                icon: const Icon(Icons.print_outlined),
                label: const Text('Просмотр и печать заявления'),
              ),
            if (_order['can_build_act'] == true)
              OutlinedButton.icon(
                onPressed: _busy ? null : _generate,
                icon: const Icon(Icons.description_outlined),
                label: const Text('Составить акт для печати'),
              ),
            if (_kinds.contains('act') && _order['has_act'] != true)
              Text(
                'Для покупки загрузите подписанный документ «${_actTitle(_order)}» и проверьте все листы.',
              ),
            if (_kinds.isNotEmpty)
              FilledButton.tonalIcon(
                onPressed: _busy ? null : _upload,
                icon: const Icon(Icons.upload_file),
                label: const Text('Загрузить документ'),
              ),
            for (final doc in _docs.where((d) => d['current'] == true))
              _document(doc),
            if (history.isNotEmpty || oldRevisions.isNotEmpty)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(
                  'Предыдущие версии (${history.length + oldRevisions.length})',
                ),
                children: [
                  for (final revision in oldRevisions)
                    ListTile(
                      leading: const Icon(Icons.print_outlined),
                      title: Text('Печать заявления · редакция № $revision'),
                      onTap: () => _open(
                        'Заявление · редакция № $revision',
                        'statement-${_order['id']}-$revision.pdf',
                        'application/pdf',
                        '$_root/statement.pdf',
                        query: {
                          'version': _order['version'],
                          'revision': revision,
                        },
                      ),
                    ),
                  ...history.map(_document),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _Page {
  _Page(this.name, this.bytes, this.pdf);
  final String name;
  final Uint8List bytes;
  final bool pdf;
  int turns = 0;
}

class _Upload extends StatefulWidget {
  const _Upload(this.api, this.root, this.order, this.kinds, this.docs);

  final FinanceApi api;
  final String root;
  final _Json order;
  final List<String> kinds;
  final List<_Json> docs;

  @override
  State<_Upload> createState() => _UploadState();
}

class _UploadState extends State<_Upload> {
  final _pages = <_Page>[];
  late String _kind = widget.kinds.contains('act') ? 'act' : widget.kinds.first;
  late DateTime _dateOfDocument = DateTime.parse(
    widget.order['document_today'],
  );
  late final _number = TextEditingController(
    text: _kind == 'act' ? _formNumber : '',
  );
  String _reason = '';
  String? _error;
  bool _busy = false;
  bool _stale = false;

  String get _formNumber =>
      widget.docs
          .where((d) => d['current'] && d['kind'] == 'act_form')
          .map((d) => d['number'] as String)
          .firstOrNull ??
      '';

  bool get _replace =>
      _kind != 'clarification' &&
      widget.docs.any((d) => d['current'] && d['kind'] == _kind);

  @override
  void dispose() {
    _number.dispose();
    super.dispose();
  }

  void _append(String name, Uint8List? bytes) {
    if (bytes == null || bytes.isEmpty || bytes.length > 15 * 1024 * 1024) {
      _error =
          'Не удалось прочитать файл. Выберите непустой документ до 15 МБ.';
      return;
    }
    bool starts(List<int> magic) =>
        bytes.length >= magic.length &&
        magic.indexed.every((pair) => bytes[pair.$1] == pair.$2);
    final pdf = starts([37, 80, 68, 70, 45]);
    if (!pdf &&
        !starts([255, 216, 255]) &&
        !starts([137, 80, 78, 71, 13, 10, 26, 10])) {
      _error =
          'Сохраните документ в формате PDF, JPEG или PNG и выберите его снова.';
      return;
    }
    _pages.add(_Page(name, bytes, pdf));
  }

  Future<void> _pick([ImageSource? source]) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (source != null) {
        final image = await ImagePicker().pickImage(
          source: source,
          maxWidth: 3072,
          maxHeight: 3072,
          imageQuality: 95,
        );
        if (!mounted || image == null) return;
        final bytes = await image.readAsBytes();
        if (mounted) _append(image.name, bytes);
      } else {
        final picked = await FilePicker.pickFiles(
          allowMultiple: true,
          type: FileType.custom,
          allowedExtensions: const ['pdf', 'png', 'jpg', 'jpeg'],
          withData: true,
        );
        if (!mounted || picked == null) return;
        for (final file in picked.files) {
          _append(file.name, file.bytes);
        }
      }
    } catch (_) {
      if (mounted) {
        _error =
            'Не удалось открыть выбранный файл. Проверьте доступ и повторите.';
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _preview(_Page page) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => page.pdf
          ? PrivateDocumentViewerScreen(
              title: 'Предпросмотр',
              filename: page.name,
              mimeType: 'application/pdf',
              loadBytes: () async => page.bytes,
            )
          : Scaffold(
              appBar: AppBar(title: Text(page.name)),
              body: Center(
                child: InteractiveViewer(
                  maxScale: 8,
                  child: RotatedBox(
                    quarterTurns: page.turns,
                    child: Image.memory(
                      page.bytes,
                      errorBuilder: (_, _, _) =>
                          const Text('Файл повреждён. Замените снимок.'),
                    ),
                  ),
                ),
              ),
            ),
    ),
  );

  Future<void> _submit() async {
    if (_busy) return;
    if (_number.text.trim().isEmpty ||
        _pages.isEmpty ||
        _replace && _reason.trim().isEmpty) {
      setState(
        () => _error =
            'Укажите номер, приложите файлы и заполните причину при замене.',
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    // Rebuild every MultipartFile on retry, preserving the selected pages and order.
    final form = FormData.fromMap({
      'version': widget.order['version'],
      'kind': _kind,
      'number': _number.text.trim(),
      'dated_on': _dateOfDocument.toIso8601String().substring(0, 10),
      if (_replace) 'reason': _reason.trim(),
      'rotations': _pages.map((p) => p.turns * 90).join(','),
    });
    for (final page in _pages) {
      form.files.add(
        MapEntry(
          'files',
          MultipartFile.fromBytes(page.bytes, filename: page.name),
        ),
      );
    }
    try {
      await widget.api.post(widget.root, form);
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _stale = error is DioException && error.response?.statusCode == 409;
        _error = financeError(error);
      });
    }
  }

  Widget _entry(int i, _Page page) => Card(
    child: Column(
      children: [
        ListTile(
          onTap: _busy ? null : () => _preview(page),
          title: Text('${i + 1}. ${page.name}'),
          leading: page.pdf
              ? const Icon(Icons.picture_as_pdf)
              : RotatedBox(
                  quarterTurns: page.turns,
                  child: Image.memory(
                    page.bytes,
                    cacheWidth: 120,
                    width: 52,
                    height: 52,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) =>
                        const Icon(Icons.broken_image_outlined),
                  ),
                ),
        ),
        Wrap(
          children: [
            IconButton(
              tooltip: 'Переместить выше',
              icon: const Icon(Icons.arrow_upward),
              onPressed: i == 0 || _busy
                  ? null
                  : () => setState(
                      () => _pages.insert(i - 1, _pages.removeAt(i)),
                    ),
            ),
            IconButton(
              tooltip: 'Переместить ниже',
              icon: const Icon(Icons.arrow_downward),
              onPressed: i == _pages.length - 1 || _busy
                  ? null
                  : () => setState(
                      () => _pages.insert(i + 1, _pages.removeAt(i)),
                    ),
            ),
            if (!page.pdf)
              IconButton(
                tooltip: 'Повернуть снимок',
                icon: const Icon(Icons.rotate_right),
                onPressed: _busy
                    ? null
                    : () => setState(() => page.turns = (page.turns + 1) % 4),
              ),
            IconButton(
              tooltip: 'Убрать из загрузки',
              icon: const Icon(Icons.delete_outline),
              onPressed: _busy
                  ? null
                  : () => setState(() => _pages.removeAt(i)),
            ),
          ],
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final mobile =
        kIsWeb ||
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.android;
    return Scaffold(
      appBar: AppBar(title: const Text('Закрытый документ')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                DropdownButtonFormField<String>(
                  initialValue: _kind,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Вид документа'),
                  items: [
                    for (final k in widget.kinds)
                      DropdownMenuItem(
                        value: k,
                        child: Text(_labels[k] ?? 'Документ'),
                      ),
                  ],
                  onChanged: _busy
                      ? null
                      : (kind) {
                          if (kind == null) return;
                          setState(() {
                            _kind = kind;
                            _number.text = kind == 'act' ? _formNumber : '';
                            _reason = '';
                          });
                        },
                ),
                if (_kind == 'act')
                  Text(
                    'Приложите копию подписанного документа «${_actTitle(widget.order)}». Пустая форма не подойдёт.',
                  ),
                if (_kind == 'repair')
                  const Text(
                    'Приложите подтверждение выполненного ремонта. Загрузка не изменит сумму покупки и статус инцидента.',
                  ),
                TextField(
                  controller: _number,
                  enabled: !_busy,
                  maxLength: 100,
                  decoration: const InputDecoration(
                    labelText: 'Номер документа',
                    helperText: 'Если нет номера, укажите «б/н».',
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: _busy
                      ? null
                      : () async {
                          final day = await showDatePicker(
                            context: context,
                            useRootNavigator: false,
                            firstDate: DateTime(1900),
                            initialDate: _dateOfDocument,
                            lastDate: DateTime.parse(
                              widget.order['document_today'],
                            ),
                          );
                          if (mounted && day != null) {
                            setState(() => _dateOfDocument = day);
                          }
                        },
                  icon: const Icon(Icons.today),
                  label: Text(
                    'Дата документа · ${_date(_dateOfDocument.toIso8601String().substring(0, 10))}',
                  ),
                ),
                if (_replace)
                  TextField(
                    key: ValueKey(_kind),
                    enabled: !_busy,
                    maxLength: 1000,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Причина замены',
                      helperText: 'Прежняя версия останется в истории.',
                    ),
                    onChanged: (value) => _reason = value,
                  ),
                const SizedBox(height: 16),
                const Text(
                  'PDF, JPEG и PNG до 15 МБ каждый. Нажмите на файл для просмотра.',
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    if (mobile) ...[
                      TextButton.icon(
                        icon: const Icon(Icons.camera_alt_outlined),
                        label: const Text('Снять документ'),
                        onPressed: _busy
                            ? null
                            : () => _pick(ImageSource.camera),
                      ),
                      TextButton.icon(
                        icon: const Icon(Icons.photo_library_outlined),
                        label: const Text('Выбрать фото'),
                        onPressed: _busy
                            ? null
                            : () => _pick(ImageSource.gallery),
                      ),
                    ],
                    TextButton.icon(
                      icon: const Icon(Icons.attach_file),
                      label: const Text('Выбрать файлы'),
                      onPressed: _busy ? null : () => _pick(),
                    ),
                  ],
                ),
                for (final (i, page) in _pages.indexed) _entry(i, page),
                if (_busy) const LinearProgressIndicator(),
                if (_error != null)
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _busy
                      ? null
                      : _stale
                      ? () => Navigator.of(context).pop(true)
                      : _submit,
                  child: Text(
                    _stale
                        ? 'Обновить карточку'
                        : _replace
                        ? 'Сохранить новую версию'
                        : 'Загрузить документ',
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
