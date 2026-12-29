part of 'screens.dart';

// Храним только вручную сохранённые поля незаконченной формы. Здесь нет
// банковских файлов, готового HTTP-запроса или команды для очереди оплат.
String _draftKey(_Row row, String form) =>
    'ui/receipts/payment/${row['id']}/$form';

class _PaymentDraft extends StatefulWidget {
  const _PaymentDraft(
    this.api,
    this.row,
    this.form, {
    required this.fields,
    required this.restore,
  });
  final FinanceApi api;
  final _Row row;
  final String form;
  final _Row Function() fields;
  final void Function(_Row value) restore;

  @override
  State<_PaymentDraft> createState() => _PaymentDraftState();
}

class _PaymentDraftState extends State<_PaymentDraft> {
  late final storage = financeSyncFor(widget.api);
  late final key = _draftKey(widget.row, widget.form);
  _Row? saved;
  String? notice;
  String? error;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _read() => _run(() async {
    saved = await storage!.readDraft(key);
  });

  Future<void> _run(Future<void> Function() task) async {
    if (busy || storage == null || storage!.denied) return;
    setState(() {
      busy = true;
      error = notice = null;
    });
    try {
      await task();
    } catch (e) {
      error = 'Ошибка работы с черновиком. ${financeError(e)}';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _save() => _run(() async {
    final value = {'version': widget.row['version'], ...widget.fields()};
    await storage!.saveDraft(key, value);
    saved = value;
    notice =
        'Черновик сохранён на устройстве. После подключения проверьте и подтвердите действие.';
  });

  Future<void> _delete() => _run(() async {
    await storage!.deleteDraft(key);
    saved = null;
    notice = 'Черновик удалён.';
  });

  @override
  Widget build(BuildContext context) {
    final sync = storage;
    if (sync == null) return const SizedBox.shrink();
    final stale = _EditingStatus.stale(context);
    return ListenableBuilder(
      listenable: sync,
      builder: (context, _) {
        if (sync.denied ||
            (!sync.offline &&
                saved == null &&
                error == null &&
                notice == null)) {
          return const SizedBox.shrink();
        }
        final outdated =
            saved != null && saved!['version'] != widget.row['version'];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (outdated)
              const _Warning('Черновик относится к предыдущей версии оплаты.'),
            if (widget.form == 'bank')
              const Text(
                'Копия банка в черновик не входит. Прикрепите файл перед отправкой.',
              ),
            Wrap(
              children: [
                if (saved != null && !outdated && !stale)
                  TextButton(
                    onPressed: busy ? null : () => widget.restore(saved!),
                    child: const Text('Восстановить черновик'),
                  ),
                if (!stale)
                  TextButton(
                    onPressed: busy ? null : _save,
                    child: const Text('Сохранить черновик'),
                  ),
                if (saved != null)
                  TextButton(
                    onPressed: busy ? null : _delete,
                    child: const Text('Удалить черновик'),
                  ),
              ],
            ),
            if (notice != null) Text(notice!),
            if (error != null) _Warning(error!, onRetry: _read),
          ],
        );
      },
    );
  }
}

Future<void> _finishPayment(
  BuildContext context,
  FinanceApi api,
  _Row row,
  String form,
) async {
  if (!context.mounted) return;
  final sync = financeSyncFor(api);
  if (sync != null && !sync.denied) {
    try {
      await sync.deleteDraft(_draftKey(row, form));
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Сервер подтвердил действие. Не удалось удалить локальный черновик.',
          ),
        ),
      );
    }
  }
  if (context.mounted && ModalRoute.isCurrentOf(context) == true) {
    Navigator.pop(context);
  }
}
