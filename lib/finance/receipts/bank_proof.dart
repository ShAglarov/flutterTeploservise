part of 'screens.dart';

const _proofMimes = {
  'pdf': 'application/pdf',
  'jpg': 'image/jpeg',
  'png': 'image/png',
};
const _proofMaxBytes = 5 * 1024 * 1024;
const _proofNotice =
    'Документ передаётся на банковскую сверку. Загрузка не меняет остатки. '
    'Деньги будут учтены только после подтверждения в банке.';

final bankProofPickerProvider = Provider<Future<PlatformFile?> Function()>(
  (ref) => () async {
    final selection = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png'],
      withReadStream: true,
    );
    return selection?.files.singleOrNull;
  },
);

bool _canViewProof(PermissionSnapshot access) =>
    access.hasPermission('finance.cashier') ||
    access.hasPermission('finance.reconcile');

class _BankProofCard extends ConsumerWidget {
  const _BankProofCard(this.api, this.row, this.reload);
  final FinanceApi api;
  final _Row row;
  final VoidCallback reload;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final access = ref.watch(permissionStateProvider);
    if (!_canViewProof(access)) return const SizedBox.shrink();
    final proof = row['bank_proof'] as _Row?;
    final name = row['bank_name'] as String?;
    final attach =
        access.hasPermission('finance.cashier') &&
        row['can_attach_bank_proof'] == true &&
        proof == null;
    final id = row['id'];
    final extension = _proofMimes.entries
        .where((e) => e.value == proof?['mime'])
        .firstOrNull
        ?.key;
    if (proof == null && !attach && (name == null || name.isEmpty)) {
      return const SizedBox.shrink();
    }
    return _Panel(
      tone: ReceiptTone.bank,
      spacing: 10,
      children: [
        if (name != null && name.isNotEmpty)
          ReceiptLabel('Банк · $name', tone: ReceiptTone.bank),
        if (attach)
          const Text(
            'Есть подтверждение из банка? Прикрепите его к этой оплате для сверки.',
          ),
        if (attach)
          OutlinedButton.icon(
            icon: const Icon(Icons.attach_file),
            label: const Text('Приложить подтверждение зачисления'),
            onPressed: () async {
              await _open(context, api, _BankProofForm(api, row));
              if (context.mounted) reload();
            },
          ),
        if (proof != null) ...[
          _heading(context, 'Подтверждение зачисления'),
          if (proof['bank_name'] != null && proof['bank_name'] != name)
            Text('Банк в документе · ${proof['bank_name']}'),
          _amount(
            '№ ${proof['reference']} от ${_stamp(proof['credited_on'])}',
            proof['amount_cents'],
          ),
          Text('Получатель · ${proof['recipient']}'),
          if (row['candidate_status'] == 'pending' ||
              row['candidate_status'] == 'conflict' && row['entry_id'] == null)
            const Text(_proofNotice),
          if (extension != null)
            OutlinedButton.icon(
              icon: const Icon(Icons.description_outlined),
              label: const Text('Открыть подтверждение'),
              onPressed: () => _open(
                context,
                api,
                Consumer(
                  builder: (_, ref, _) {
                    if (!_canViewProof(ref.watch(permissionStateProvider))) {
                      return _unavailable();
                    }
                    return PrivateDocumentViewerScreen(
                      title: 'Подтверждение оплаты № $id',
                      filename: 'bank.$extension',
                      mimeType: proof['mime'],
                      loadBytes: () =>
                          api.bytes('$_paymentPath/$id/bank-proof'),
                    );
                  },
                ),
              ),
            ),
        ],
      ],
    );
  }
}

class _BankProofForm extends ConsumerStatefulWidget {
  const _BankProofForm(this.api, this.row);
  final FinanceApi api;
  final _Row row;

  @override
  ConsumerState<_BankProofForm> createState() => _BankProofFormState();
}

class _BankProofFormState extends ConsumerState<_BankProofForm> {
  final reference = TextEditingController();
  final recipient = TextEditingController();
  late DateTime day = DateTime.parse(widget.row['payment_date']);
  ({String extension, Uint8List bytes})? file;
  String? error;
  bool picking = false;
  bool sent = false;

  bool get active =>
      mounted &&
      identical(widget.api, ref.read(financeApiProvider)) &&
      ref.read(permissionStateProvider).hasPermission('finance.cashier');

  @override
  void dispose() {
    reference.dispose();
    recipient.dispose();
    super.dispose();
  }

  Future<void> _select() async {
    if (picking || sent || !active) return;
    setState(() {
      picking = true;
      error = null;
    });
    try {
      final picked = await ref.read(bankProofPickerProvider)();
      if (picked == null || !active) return;
      final ext = picked.extension?.toLowerCase();
      final type = ext == 'jpeg' ? 'jpg' : ext;
      if (type == null || !_proofMimes.containsKey(type)) {
        throw const FormatException('Поддерживаются только PDF, JPG и PNG.');
      }
      const tooLarge = FormatException('Выберите файл размером до 5 МБ.');
      if (picked.size > _proofMaxBytes) throw tooLarge;
      // Ограничиваем и реальный поток, размер в метаданных бывает неизвестен.
      final source =
          picked.readStream ??
          (picked.bytes != null
              ? Stream<List<int>>.value(picked.bytes!)
              : picked.xFile.openRead());
      final buffer = BytesBuilder(copy: false);
      var overflow = false;
      await source
          .takeWhile((chunk) {
            overflow = chunk.length + buffer.length > _proofMaxBytes;
            return active && !overflow;
          })
          .forEach(buffer.add);
      if (!active) return;
      if (overflow) throw tooLarge;
      if (buffer.isEmpty) throw const FormatException('Выбран пустой файл.');
      file = (extension: type, bytes: buffer.takeBytes());
    } catch (e) {
      if (!active) return;
      file = null;
      error = e is FormatException
          ? e.message
          : 'Не удалось прочитать документ.';
    } finally {
      if (mounted) setState(() => picking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(permissionStateProvider).hasPermission('finance.cashier')) {
      return _unavailable();
    }
    final api = widget.api;
    final row = widget.row;
    final id = row['id'];
    final date = day.toIso8601String().substring(0, 10);
    final number = reference.text.trim();
    final payee = recipient.text.trim();
    final copy = file;
    return _Page(
      api: api,
      editPayment: row,
      title: 'Подтверждение оплаты № $id',
      readKeys: const ['/context'],
      load: () => api.get('/context'),
      loadFresh: () => api.getFresh('/context'),
      content: (data, _) {
        final today = DateTime.parse(data['today']);
        final future = day.isAfter(today);
        final ready =
            !sent &&
            !picking &&
            copy != null &&
            !future &&
            number.isNotEmpty &&
            number.runes.length <= 100 &&
            payee.isNotEmpty &&
            payee.runes.length <= 160;
        return _Fields(
          children: [
            FinanceSyncBar(api: api, keys: const ['/context']),
            _Panel(
              tone: ReceiptTone.bank,
              children: [
                ReceiptLabel(
                  row['bank_name'] ?? 'Безналичная оплата',
                  tone: ReceiptTone.bank,
                ),
                _total(context, row['amount_cents']),
                if (row['candidate_id'] != null)
                  Text('Банковская сверка № ${row['candidate_id']}'),
                const Text(_proofNotice),
              ],
            ),
            const Text(
              'Перенесите реквизиты из подтверждения банка. Сверьте сумму и дату зачисления.',
            ),
            TextField(
              controller: reference,
              enabled: !sent,
              maxLength: 100,
              onChanged: (_) => setState(() {}),
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Номер документа',
                hintText: 'Например, А-42',
              ),
            ),
            TextField(
              controller: recipient,
              enabled: !sent,
              maxLength: 160,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Получатель',
                hintText: 'Название организации',
                hintMaxLines: 3,
              ),
            ),
            OutlinedButton.icon(
              icon: const Icon(Icons.event),
              label: Text('Дата зачисления · ${_stamp(date)}'),
              onPressed: sent
                  ? null
                  : () async {
                      final first = DateTime(1900);
                      final selected = await showDatePicker(
                        context: context,
                        firstDate: first,
                        lastDate: today,
                        currentDate: today,
                        initialDate: future || day.isBefore(first)
                            ? today
                            : day,
                        builder: (_, child) => _inSession(api, child!),
                      );
                      if (active && selected != null) {
                        setState(() => day = selected);
                      }
                    },
            ),
            if (future)
              const _Warning('Дата зачисления не может быть в будущем.'),
            const ReceiptHint(
              'Прикрепите одну копию PDF, JPG или PNG до 5 МБ. После отправки заменить её нельзя.',
              icon: Icons.lock_outline,
              tone: ReceiptTone.bank,
            ),
            if (copy != null)
              ReceiptLabel(
                'Выбран документ ${copy.extension.toUpperCase()}',
                tone: ReceiptTone.cash,
                icon: Icons.task_alt,
              ),
            if (error != null) _Warning(error!),
            OutlinedButton.icon(
              onPressed: picking || sent ? null : _select,
              icon: const Icon(Icons.attach_file),
              label: Text(
                picking
                    ? 'Проверяем файл…'
                    : copy == null
                    ? 'Выбрать файл'
                    : 'Выбрать другой файл',
              ),
            ),
            _PaymentDraft(
              api,
              row,
              'bank',
              fields: () => {
                'number': reference.text,
                'recipient': recipient.text,
                'day': date,
              },
              restore: (values) => setState(() {
                reference.text = values['number'] ?? '';
                recipient.text = values['recipient'] ?? '';
                day = DateTime.tryParse(values['day'] ?? '') ?? day;
                file = null;
              }),
            ),
            _Submit(
              api,
              'Передать на сверку',
              enabled: ready,
              check: () => Navigator.pop(context),
              summary: [
                'Оплата № $id · ${formatMoney(row['amount_cents'])}',
                if (row['bank_name'] != null) row['bank_name'],
                '№ $number от ${_stamp(date)} · $payee',
                _proofNotice,
                'Заменить копию после отправки нельзя.',
              ].join('\n'),
              submit: () async {
                if (!active || sent || copy == null) return;
                // При потере ответа перечитаем чек до новой попытки загрузки.
                setState(() => sent = true);
                await api.post(
                  '$_paymentPath/$id/bank-proof',
                  FormData.fromMap({
                    'version': row['version'],
                    'reference': number,
                    'credited_on': date,
                    'recipient': payee,
                    'file': MultipartFile.fromBytes(
                      copy.bytes,
                      filename: 'bank.${copy.extension}',
                      contentType: DioMediaType.parse(
                        _proofMimes[copy.extension]!,
                      ),
                    ),
                  }),
                );
                if (context.mounted) {
                  await _finishPayment(context, api, row, 'bank');
                }
              },
            ),
          ],
        );
      },
    );
  }
}
