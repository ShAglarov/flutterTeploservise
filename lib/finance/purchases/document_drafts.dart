part of 'documents.dart';

const _maxBytes = 15 * 1024 * 1024;
const _changed =
    'Закупка изменилась. Проверьте новую версию перед отправкой. Введённые данные сохранены в форме.';
const _onlineOnly =
    'Просмотр файлов с сервера и подтверждение доступны при подключении к сети.';

bool _access(WidgetRef ref, FinanceApi api) =>
    identical(ref.read(financeApiProvider), api) &&
    ref.read(permissionStateProvider).hasPermission('purchase.documents') &&
    financeSyncFor(api)?.denied != true;

bool _authorized(WidgetRef ref, FinanceApi api) =>
    identical(ref.watch(financeApiProvider), api) &&
    ref.watch(permissionStateProvider).hasPermission('purchase.documents') &&
    financeSyncFor(api)?.denied != true;

class _FileError implements Exception {
  const _FileError(this.text);
  final String text;
}

String _message(Object error) =>
    error is _FileError ? error.text : financeError(error);

/// Only bytes deliberately picked by this user go into a session-scoped draft.
/// Never persist server files, a request body or an instruction to submit.
class _Page {
  _Page(this.name, this.bytes, this.pdf);
  final String name;
  final Uint8List bytes;
  final bool pdf;
  int turns = 0;

  factory _Page.checked(String name, Uint8List? bytes, [int turns = 0]) {
    if (bytes == null || bytes.isEmpty || bytes.length > _maxBytes) {
      throw const _FileError(
        'Не удалось прочитать файл. Выберите непустой документ до 15 МБ.',
      );
    }
    bool starts(List<int> magic) =>
        bytes.length >= magic.length &&
        magic.indexed.every((pair) => bytes[pair.$1] == pair.$2);
    final pdf = starts([37, 80, 68, 70, 45]);
    if (!pdf &&
        !starts([255, 216, 255]) &&
        !starts([137, 80, 78, 71, 13, 10, 26, 10])) {
      throw const _FileError(
        'Сохраните документ в формате PDF, JPEG или PNG и выберите его снова.',
      );
    }
    if (turns < 0 || turns > 3 || pdf && turns != 0) {
      throw const _FileError('Проверьте поворот листа.');
    }
    final clean = name
        .split(RegExp(r'[/\\]'))
        .last
        .replaceAll(RegExp(r'[\x00-\x1f]'), '')
        .trim();
    if (clean.isEmpty) throw const _FileError('Укажите имя файла.');
    return _Page(clean, bytes, pdf)..turns = turns;
  }

  factory _Page.restore(_Json fields) {
    final encoded = fields['data'] as String;
    if (encoded.length > _maxBytes ~/ 3 * 4) {
      throw const _FileError('Файл в черновике превышает 15 МБ.');
    }
    return _Page.checked(
      fields['name'],
      base64Decode(encoded),
      fields['turns'],
    );
  }

  _Json pack() => {'name': name, 'data': base64Encode(bytes), 'turns': turns};
}

/// Each route keeps the original API. Permission loss and session changes
/// remove the bytes from the widget tree, including while a viewer is open.
class _FileRoute extends ConsumerStatefulWidget {
  const _FileRoute(this.api, this.child, {this.local = false});

  final FinanceApi api;
  final Widget child;
  final bool local;

  @override
  ConsumerState<_FileRoute> createState() => _FileRouteState();
}

class _FileRouteState extends ConsumerState<_FileRoute>
    with FinanceLiveState<_FileRoute> {
  @override
  Widget build(BuildContext context) {
    watchFinance(widget.api, () => setState(() {}));
    final sync = financeSyncFor(widget.api);
    final access = _authorized(ref, widget.api);
    Widget content() {
      if (!access ||
          sync?.denied == true ||
          !widget.local && sync?.offline == true) {
        return Scaffold(
          appBar: AppBar(title: const Text('Документ')),
          body: ListView(
            children: [
              FinanceSyncBar(api: widget.api),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  !access || sync?.denied == true
                      ? 'Доступ к документам изменился.'
                      : _onlineOnly,
                ),
              ),
            ],
          ),
        );
      }
      if (sync == null) return widget.child;
      return Material(
        child: SafeArea(
          child: Column(
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height / 3,
                ),
                child: SingleChildScrollView(
                  child: FinanceSyncBar(api: widget.api),
                ),
              ),
              Expanded(child: widget.child),
            ],
          ),
        ),
      );
    }

    return sync == null
        ? content()
        : ListenableBuilder(listenable: sync, builder: (_, _) => content());
  }
}
