import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';

import '../../services/permission_service.dart';
import '../../widgets/private_document_viewer.dart';
import '../finance_api.dart';
import '../finance_sync.dart';
import 'presentation.dart';

part 'document_drafts.dart';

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

class _PurchaseDocumentsState extends ConsumerState<PurchaseDocuments>
    with FinanceLiveState<PurchaseDocuments> {
  ValueNotifier<_Json?>? _editing;

  @override
  void didUpdateWidget(PurchaseDocuments oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.purchase['version'] != _order['version']) _opened.clear();
    final live = _editing;
    if (live == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && identical(live, _editing)) {
        live.value =
            _order['id'] == oldWidget.purchase['id'] &&
                _order['documents'] != null
            ? _order
            : null;
      }
    });
  }

  bool get _online => mounted && _access(ref, _api) && !financeIsOffline(_api);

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
    if (!_online) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _FileRoute(
          _api,
          PrivateDocumentViewerScreen(
            title: title,
            filename: filename,
            mimeType: mime,
            loadBytes: () async {
              if (!_online) throw StateError(_onlineOnly);
              final bytes = await _api.bytes(path, query: query);
              if (!_online) throw StateError(_onlineOnly);
              if (mark != null) setState(() => _opened.add(mark));
              return bytes;
            },
          ),
        ),
      ),
    );
  }

  Future<void> _save(Future<void> Function() action) async {
    if (_busy || !_online) return;
    final version = _order['version'];
    setState(() {
      _error = null;
      _busy = true;
    });
    try {
      if (financeSyncFor(_api) != null) {
        final latest = await _api.get('/purchases/${_order['id']}');
        if (!_online) throw const _FileError(_onlineOnly);
        if (latest['id'] != _order['id'] ||
            latest['version'] != version ||
            version != _order['version'] ||
            latest['documents'] == null ||
            !(latest['upload_kinds'] as List).contains('act')) {
          throw const _FileError(_changed);
        }
      }
      await action();
      if (mounted) await widget.onChanged();
    } catch (error) {
      if (mounted) setState(() => _error = _message(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _generate() => _save(() async {
    final doc = await _api.post('$_root/form', {'version': _order['version']});
    if (!mounted) return;
    if (doc is! Map || doc['id'] is! int) {
      throw const _FileError(
        'Сервер не подтвердил создание формы. Проверьте карточку.',
      );
    }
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
        scrollable: true,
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
    if (!mounted || yes != true) return;
    if (!_online || version != _order['version']) {
      setState(() => _error = !_online ? _onlineOnly : _changed);
      return;
    }
    await _save(() async {
      final result = await _api.post('$_root/$id/verify', {
        'version': version,
        'matches_order': true,
      });
      if (result is! Map || result['id'] is! int) {
        throw const _FileError(
          'Сервер не подтвердил проверку акта. Обновите карточку.',
        );
      }
    });
  }

  Future<void> _upload() async {
    if (!_access(ref, _api) || _editing != null) return;
    final live = _editing = ValueNotifier<_Json?>(_order);
    final page = _Upload(_api, _root, _order, _kinds, _docs, live);
    try {
      final saved = await Navigator.of(
        context,
      ).push(MaterialPageRoute<bool>(builder: (_) => page));
      if (mounted && saved == true && _access(ref, _api)) {
        await widget.onChanged();
      }
    } finally {
      _editing = null;
      live.dispose();
    }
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
    final opened = pages
        .asMap()
        .keys
        .where((i) => _opened.contains((id, i)))
        .length;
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
        if (verify)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                Text('Просмотрено файлов · $opened из ${pages.length}'),
                LinearProgressIndicator(
                  value: pages.isEmpty ? 0 : opened / pages.length,
                  borderRadius: BorderRadius.circular(4),
                ),
              ],
            ),
          ),
        for (final (i, page) in pages.indexed)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              _opened.contains((id, i))
                  ? Icons.check_circle_outline_rounded
                  : page['mime'] == 'application/pdf'
                  ? Icons.picture_as_pdf_outlined
                  : Icons.image_outlined,
              semanticLabel: _opened.contains((id, i))
                  ? 'Просмотрен'
                  : 'Открыть файл',
            ),
            title: Text('${i + 1}. ${page['name']}'),
            enabled: _online,
            trailing: !_online || page['rotation'] == 0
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
            const Text(
              'Откройте каждый файл и проверьте подписи и читаемость.',
            ),
          FilledButton.tonalIcon(
            onPressed: openedAll && !_busy && _online
                ? () => _verify(id)
                : null,
            icon: const Icon(Icons.fact_check_outlined),
            label: const Text('Проверить акт'),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    watchFinance(_api, () => setState(() {}));
    if (!_authorized(ref, _api) || _order['documents'] == null) {
      return const SizedBox.shrink();
    }
    final sync = financeSyncFor(_api);
    if (sync == null) return _content(context);
    return ListenableBuilder(
      listenable: sync,
      builder: (_, _) =>
          sync.denied ? const SizedBox.shrink() : _content(context),
    );
  }

  Widget _content(BuildContext context) {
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
            const PurchaseHeading(
              'Закрытые документы',
              icon: Icons.folder_open_outlined,
            ),
            const PurchaseNote(
              'Копии доступны только уполномоченным сотрудникам. Жильцы их не видят. Электронная подпись не проверяется.',
              icon: Icons.lock_outline,
            ),
            if (!_online) const Text(_onlineOnly),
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
                onPressed: _busy || !_online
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
                onPressed: _busy || !_online ? null : _generate,
                icon: const Icon(Icons.description_outlined),
                label: const Text('Составить акт для печати'),
              ),
            if (_kinds.contains('act') &&
                _order['has_act'] != true &&
                !_docs.any((d) => d['current'] == true && d['kind'] == 'act'))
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
                      enabled: _online,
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

class _Upload extends ConsumerStatefulWidget {
  const _Upload(
    this.api,
    this.root,
    this.order,
    this.kinds,
    this.docs,
    this.live,
  );

  final ValueNotifier<_Json?> live;
  final FinanceApi api;
  final String root;
  final _Json order;
  final List<String> kinds;
  final List<_Json> docs;

  @override
  ConsumerState<_Upload> createState() => _UploadState();
}

class _UploadState extends ConsumerState<_Upload>
    with FinanceLiveState<_Upload> {
  final _pages = <_Page>[];
  late String _kind = widget.kinds.contains('act') ? 'act' : widget.kinds.first;
  late DateTime _dateOfDocument = DateTime.parse(
    widget.order['document_today'],
  );
  late final _number = TextEditingController(
    text: _kind == 'act' ? _formNumber : '',
  );
  final _reason = TextEditingController();
  String? _error;
  bool _busy = false;
  bool _stale = false;
  bool _local = false;
  bool _incompatible = false;
  bool _posted = false;
  String? _notice;
  late int _version = widget.order['version'];
  late List<_Json> _docs = widget.docs;
  FinanceSync? get _sync => financeSyncFor(widget.api);
  bool get _allowed =>
      mounted && _access(ref, widget.api) && widget.live.value != null;
  bool get _online => _allowed && !financeIsOffline(widget.api);
  String get _draftKey => "ui/purchases/${widget.order['id']}/documents";
  String get _day => _dateOfDocument.toIso8601String().substring(0, 10);

  String get _formNumber =>
      _docs
          .where((d) => d['current'] && d['kind'] == 'act_form')
          .map((d) => d['number'] as String)
          .firstOrNull ??
      '';

  bool get _replace =>
      _kind != 'clarification' &&
      _docs.any((d) => d['current'] && d['kind'] == _kind);

  @override
  void dispose() {
    widget.live.removeListener(_onOrder);
    _reason.dispose();
    _number.dispose();
    super.dispose();
  }

  String? _token;

  @override
  void initState() {
    super.initState();
    widget.live.addListener(_onOrder);
    if (_sync != null) _restore();
  }

  void _onOrder() {
    if (!mounted) return;
    final order = widget.live.value;
    setState(() {
      if (order == null ||
          order['version'] != _version ||
          order['revision'] != widget.order['revision'] ||
          order['status'] != widget.order['status']) {
        _stale = true;
      }
    });
  }

  Future<void> _restore() async {
    if (!_allowed) return;
    _busy = true;
    try {
      final draft = await _sync!.readDraft(_draftKey);
      if (!_allowed || draft == null) return;
      _local = true;
      _token = draft['token'] as String?;
      if (draft['id'] != widget.order['id'] ||
          draft['revision'] != widget.order['revision'] ||
          draft['status'] != widget.order['status'] ||
          !widget.kinds.contains(draft['kind'])) {
        throw const _FileError(
          'Черновик относится к другому этапу или редакции. Удалите его перед новым сохранением.',
        );
      }
      final pages = (draft['pages'] as List)
          .map((data) => _Page.restore(data))
          .toList();
      final day = DateTime.parse(draft['dated_on']);
      if (pages.isEmpty ||
          day.isBefore(DateTime(1900)) ||
          day.isAfter(DateTime.parse(widget.order['document_today']))) {
        throw const _FileError('Проверьте дату и листы черновика.');
      }
      _version = draft['version'];
      _stale = _stale || _version != widget.live.value!['version'];
      _kind = draft['kind'];
      _dateOfDocument = day;
      _number.text = draft['number'];
      _reason.text = draft['reason'];
      _pages.addAll(pages);
      _notice =
          'Открыт локальный черновик. Отправьте его вручную после проверки.';
    } catch (error) {
      _incompatible = _local;
      _error = error is _FileError
          ? error.text
          : 'Не удалось прочитать локальный черновик. Проверьте доступ к хранилищу.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _draft({bool remove = false}) async {
    final sync = _sync;
    if (sync == null || !_allowed || _busy) return;
    if (!remove && _incompatible) {
      setState(() => _error = 'Сначала удалите черновик предыдущей редакции.');
      return;
    }
    if (!remove && _pages.isEmpty) {
      setState(() => _error = 'Добавьте листы для сохранения черновика.');
      return;
    }
    setState(() {
      _busy = true;
      _notice = _error = null;
    });
    try {
      final current = await sync.readDraft(_draftKey);
      if (!_allowed) return;
      if (current?['token'] != _token) {
        throw const _FileError(
          'Черновик изменён в другой форме. Откройте его заново.',
        );
      }
      if (remove) {
        await sync.deleteDraft(_draftKey);
        _token = null;
        _local = false;
        _incompatible = false;
        _notice = 'Локальная копия удалена. Листы остались в открытой форме.';
      } else {
        final token = const Uuid().v4();
        await sync.saveDraft(_draftKey, {
          'token': token,
          'id': widget.order['id'],
          'revision': widget.order['revision'],
          'version': _version,
          'status': widget.order['status'],
          'kind': _kind,
          'number': _number.text,
          'dated_on': _day,
          'reason': _reason.text,
          'pages': [for (final page in _pages) page.pack()],
        });
        _token = token;
        _local = true;
        _notice =
            'Черновик сохранён на устройстве. Автоматической отправки нет.';
      }
    } catch (error) {
      _error = error is _FileError
          ? error.text
          : remove
          ? 'Не удалось удалить локальный черновик.'
          : 'Не удалось сохранить черновик на устройстве. Не закрывайте форму.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<_Json> _current() async {
    if (!_online) throw const _FileError(_onlineOnly);
    if (_sync == null) return widget.order;
    final order =
        await widget.api.get('/purchases/${widget.order['id']}') as _Json;
    if (!_online) throw const _FileError(_onlineOnly);
    if (order['id'] != widget.order['id'] ||
        order['revision'] != widget.order['revision'] ||
        order['status'] != widget.order['status'] ||
        order['documents'] == null ||
        !(order['upload_kinds'] as List).contains(_kind)) {
      _stale = true;
      throw const _FileError(
        'Стадия закупки или доступ к документу изменились. Откройте карточку заново.',
      );
    }
    return order;
  }

  Future<void> _review() async {
    if (_busy || !_online) return;
    setState(() => _busy = true);
    try {
      final order = await _current();
      if (!mounted) return;
      final accept = await showDialog<bool>(
        context: context,
        useRootNavigator: false,
        builder: (context) => AlertDialog(
          title: Text("Закупка № ${order['id']} · версия ${order['version']}"),
          scrollable: true,
          content: Text(
            "${order['title'] ?? ''} · ${order['status_label'] ?? ''} "
            "${order['total_cents'] is int ? formatMoney(order['total_cents']) : ''}. "
            "Документов в карточке — ${(order['documents'] as List).length}. "
            "Проверьте, что выбранные листы относятся к этой версии.",
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Назад'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Продолжить подготовку'),
            ),
          ],
        ),
      );
      if (!_online || accept != true) return;
      if (widget.live.value!['version'] > order['version']) {
        throw const _FileError(_changed);
      }
      _version = order['version'];
      _docs = (order['documents'] as List).cast<_Json>();
      _stale = false;
      _error = null;
      _notice = 'Проверьте данные и отправьте документ вручную.';
    } catch (error) {
      if (mounted) _error = _message(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _append(String name, Uint8List? bytes) {
    try {
      _pages.add(_Page.checked(name, bytes));
    } on _FileError catch (e) {
      _error = e.text;
    }
  }

  Future<void> _pick([ImageSource? source]) async {
    if (_busy || !_allowed) return;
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
        if (!_allowed || image == null) return;
        final bytes = await image.readAsBytes();
        if (_allowed) _append(image.name, bytes);
      } else {
        final picked = await FilePicker.pickFiles(
          allowMultiple: true,
          type: FileType.custom,
          allowedExtensions: const ['pdf', 'png', 'jpg', 'jpeg'],
          withData: true,
        );
        if (!_allowed || picked == null) return;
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
      builder: (_) => _FileRoute(
        widget.api,
        page.pdf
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
        local: true,
      ),
    ),
  );

  Future<void> _submit() async {
    if (_busy || !_online || _stale || _posted) return;
    if (_number.text.trim().isEmpty ||
        _pages.isEmpty ||
        _replace && _reason.text.trim().isEmpty) {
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
    try {
      final order = await _current();
      if (!_online) return;
      if (_stale || order['version'] != _version) {
        _stale = true;
        throw const _FileError(_changed);
      }
      // Never reuse a finalized multipart stream or queue a private document.
      final form = FormData.fromMap({
        'version': _version,
        'kind': _kind,
        'number': _number.text.trim(),
        'dated_on': _day,
        if (_replace) 'reason': _reason.text.trim(),
        'rotations': _pages.map((p) => p.turns * 90).join(','),
      });
      for (final page in _pages) {
        _Page.checked(page.name, page.bytes, page.turns);
        form.files.add(
          MapEntry(
            'files',
            MultipartFile.fromBytes(page.bytes, filename: page.name),
          ),
        );
      }
      final result = await widget.api.post(widget.root, form);
      if (!mounted) return;
      if (result is! Map || result['id'] is! int) {
        throw const _FileError(
          'Сервер не подтвердил загрузку. Проверьте карточку.',
        );
      }
      _posted = true;
      final sync = _sync;
      if (_local &&
          !_incompatible &&
          sync != null &&
          _allowed &&
          _token != null) {
        final draft = await sync.readDraft(_draftKey);
        if (!_allowed) return;
        if (draft?['token'] == _token) await sync.deleteDraft(_draftKey);
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _stale =
            _stale ||
            error is DioException && error.response?.statusCode == 409;
        _error = _posted
            ? 'Документ загружен, но удалить локальный черновик не удалось. Не отправляйте его повторно.'
            : _message(error);
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _fileAction(
    String tooltip,
    String label,
    IconData icon,
    VoidCallback? onPressed,
  ) => Tooltip(
    message: tooltip,
    child: OutlinedButton.icon(
      icon: Icon(icon, size: 18),
      label: Text(label),
      onPressed: onPressed,
    ),
  );

  Widget _entry(int i, _Page page) => Card(
    margin: const EdgeInsets.symmetric(vertical: 6),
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
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
          child: Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              _fileAction(
                'Переместить выше',
                'Выше',
                Icons.arrow_upward,
                i == 0 || _busy
                    ? null
                    : () => setState(
                        () => _pages.insert(i - 1, _pages.removeAt(i)),
                      ),
              ),
              _fileAction(
                'Переместить ниже',
                'Ниже',
                Icons.arrow_downward,
                i == _pages.length - 1 || _busy
                    ? null
                    : () => setState(
                        () => _pages.insert(i + 1, _pages.removeAt(i)),
                      ),
              ),
              if (!page.pdf)
                _fileAction(
                  'Повернуть снимок',
                  'Повернуть',
                  Icons.rotate_right,
                  _busy
                      ? null
                      : () => setState(() => page.turns = (page.turns + 1) % 4),
                ),
              _fileAction(
                'Убрать из загрузки',
                'Убрать',
                Icons.delete_outline,
                _busy ? null : () => setState(() => _pages.removeAt(i)),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    watchFinance(widget.api, () => setState(() {}));
    final sync = _sync;
    final allowed = _authorized(ref, widget.api);
    if (sync == null) return _body(context, allowed);
    return ListenableBuilder(
      listenable: sync,
      builder: (_, _) => _body(context, allowed),
    );
  }

  Widget _documentFields(bool mobile) => ListView(
    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
    padding: const EdgeInsets.all(16),
    children: [
      FinanceSyncBar(
        api: widget.api,
        keys: ['/purchases/${widget.order['id']}'],
      ),
      if (!_online)
        const PurchaseNote(
          'Без сети можно подготовить и сохранить листы. Отправка доступна только вручную при подключении.',
        ),
      if (_stale) const PurchaseNote(_changed, warning: true),
      const SizedBox(height: 8),
      const PurchaseHeading('Реквизиты', icon: Icons.description_outlined),
      const SizedBox(height: 14),
      DropdownButtonFormField<String>(
        key: ValueKey('kind-$_kind'),
        initialValue: _kind,
        isExpanded: true,
        isDense: false,
        itemHeight: null,
        decoration: const InputDecoration(
          labelText: 'Вид документа',
          contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        ),
        items: [
          for (final k in widget.kinds)
            DropdownMenuItem(value: k, child: Text(_labels[k] ?? 'Документ')),
        ],
        onChanged: _busy
            ? null
            : (kind) {
                if (kind == null) return;
                setState(() {
                  _kind = kind;
                  _number.text = kind == 'act' ? _formNumber : '';
                  _reason.clear();
                });
              },
      ),
      const SizedBox(height: 10),
      if (_kind == 'act')
        Text(
          'Приложите копию подписанного документа «${_actTitle(widget.order)}». Пустая форма не подойдёт.',
        ),
      if (_kind == 'repair')
        const Text(
          'Приложите подтверждение выполненного ремонта. Загрузка не изменит сумму покупки и статус инцидента.',
        ),
      if (_kind == 'receipt')
        const Text(
          'Убедитесь, что на чеке видны сумма, продавец и дата оплаты.',
        ),
      const SizedBox(height: 12),
      TextField(
        controller: _number,
        enabled: !_busy,
        maxLength: 100,
        decoration: const InputDecoration(
          labelText: 'Номер документа',
          helperText: 'Если нет номера, укажите «б/н».',
          helperMaxLines: 5,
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
                  lastDate: DateTime.parse(widget.order['document_today']),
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
            helperMaxLines: 5,
          ),
          controller: _reason,
        ),
      const SizedBox(height: 16),
      PurchaseHeading(
        _pages.isEmpty ? 'Файлы' : 'Файлы · ${_pages.length}',
        icon: Icons.attach_file,
      ),
      const SizedBox(height: 8),
      const Text(
        'PDF, JPEG и PNG до 15 МБ каждый. Нажмите на файл для просмотра.',
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 10,
        runSpacing: 8,
        children: [
          if (mobile) ...[
            OutlinedButton.icon(
              icon: const Icon(Icons.camera_alt_outlined),
              label: const Text('Снять документ'),
              onPressed: _busy ? null : () => _pick(ImageSource.camera),
            ),
            OutlinedButton.icon(
              icon: const Icon(Icons.photo_library_outlined),
              label: const Text('Выбрать фото'),
              onPressed: _busy ? null : () => _pick(ImageSource.gallery),
            ),
          ],
          OutlinedButton.icon(
            icon: const Icon(Icons.attach_file),
            label: const Text('Выбрать файлы'),
            onPressed: _busy ? null : () => _pick(),
          ),
        ],
      ),
      const SizedBox(height: 8),
      for (final (i, page) in _pages.indexed) _entry(i, page),
      if (_sync != null && !_posted) ...[
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: _busy ? null : () => _draft(),
          icon: const Icon(Icons.save_outlined),
          label: const Text('Сохранить черновик на устройстве'),
        ),
        if (_local)
          TextButton(
            onPressed: _busy ? null : () => _draft(remove: true),
            child: const Text('Удалить локальный черновик'),
          ),
      ],
    ],
  );

  Widget _footer(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        if (_busy && ModalRoute.isCurrentOf(context) != false)
          const LinearProgressIndicator(),
        if (_notice != null) PurchaseNote(_notice!),
        if (_error != null) PurchaseNote(_error!, warning: true),
        FilledButton(
          onPressed: _busy
              ? null
              : _posted
              ? () => Navigator.of(context).pop(true)
              : !_online
              ? null
              : _stale
              ? _review
              : _submit,
          child: PurchaseButtonLabel(
            _posted
                ? Icons.open_in_new_rounded
                : _stale
                ? Icons.refresh_rounded
                : Icons.upload_outlined,
            _posted
                ? 'Открыть карточку'
                : _stale
                ? 'Проверить изменения'
                : _replace
                ? 'Сохранить новую версию'
                : 'Загрузить документ',
          ),
        ),
      ],
    ),
  );

  Widget _body(BuildContext context, bool allowed) {
    if (!allowed || !_allowed) {
      return Scaffold(
        appBar: AppBar(),
        body: ListView(
          children: [
            FinanceSyncBar(api: widget.api),
            const Text(
              'Доступ к документам изменился. Откройте карточку заново.',
            ),
          ],
        ),
      );
    }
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
            child: LayoutBuilder(
              builder: (context, box) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: _documentFields(mobile)),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: box.maxHeight * .42),
                    child: _footer(context),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
