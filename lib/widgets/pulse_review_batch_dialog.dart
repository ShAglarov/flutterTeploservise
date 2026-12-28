import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../services/pulse_review_batch.dart';
import '../services/pulse_review_service.dart';
import '../utils/money_format.dart';

class PulseReviewBatchDialog extends StatefulWidget {
  const PulseReviewBatchDialog({
    super.key,
    required this.action,
    required this.service,
    required this.token,
  });

  final PulseReviewBatchAction action;
  final PulseReviewService service;
  final CancelToken token;

  @override
  State<PulseReviewBatchDialog> createState() => _PulseReviewBatchDialogState();
}

class _PulseReviewBatchDialogState extends State<PulseReviewBatchDialog> {
  PulseReviewBatch? _batch;
  String? _error;
  int _processed = 0;
  bool _running = false;
  bool _stop = false;

  bool get _accept => widget.action == PulseReviewBatchAction.accept;

  @override
  void initState() {
    super.initState();
    widget.token.whenCancel.then((_) {
      if (!mounted || ModalRoute.of(context)?.isActive != true) return;
      setState(() {
        _running = false;
        _error =
            'Проверьте подключение и доступ к очереди. Перед повтором обновите список.';
      });
    });
    _prepare();
  }

  Future<void> _prepare() async {
    try {
      final batch = await PulseReviewBatch.prepare(
        widget.service,
        widget.action,
        widget.token,
      );
      if (mounted && !widget.token.isCancelled) {
        setState(() => _batch = batch);
      }
    } catch (error) {
      if (!mounted || widget.token.isCancelled) return;
      setState(() {
        _error = error is PulseReviewQueueChanged
            ? 'Очередь изменилась во время подсчёта. Повторите действие.'
            : PulseReviewService.errorMessage(error);
      });
    }
  }

  Future<void> _apply(PulseReviewBatch batch) async {
    if (_running || widget.token.isCancelled) return;
    setState(() => _running = true);
    try {
      final result = await batch.apply(
        token: widget.token,
        shouldStop: () => !mounted || _stop,
        onProgress: (done) {
          if (mounted) setState(() => _processed = done);
        },
      );
      if (!mounted || widget.token.isCancelled) return;
      final summary = [
        '${_accept ? "Принято" : "Завершено"} ${result.succeeded} из ${batch.count}.',
        if (result.conflicts > 0)
          'Статус изменился или нужна проверка. Пропущено ${result.conflicts}.',
        if (result.failure case final error?)
          'Обработка остановлена. ${PulseReviewService.errorMessage(error)} Проверьте очередь перед повтором.'
        else if (_stop && _processed < batch.count)
          'По вашей просьбе обработка остановлена.',
      ].join(' ');
      // A notification or app lock may have opened another route in the meantime.
      final route = ModalRoute.of<String>(context);
      if (route != null && route.isActive) {
        if (route.isCurrent) {
          Navigator.of(context).pop(summary);
        } else {
          Navigator.of(context).removeRoute(route, summary);
        }
      }
    } on PulseReviewSessionChangedException {
      if (!mounted) return;
      setState(() {
        _running = false;
        _error = 'Сеанс изменился. Откройте очередь заново.';
      });
    }
  }

  String get _title {
    if (_error != null) return 'Действие недоступно';
    if (_batch == null) return 'Проверяем все страницы';
    if (_running) return _accept ? 'Принимаем задания' : 'Завершаем задания';
    if (_batch!.count == 0) {
      return _accept ? 'Нет ожидающих заданий' : 'Нет заданий для завершения';
    }
    return _accept ? 'Принять все ожидающие?' : 'Завершить свои задания?';
  }

  @override
  Widget build(BuildContext context) {
    final batch = _batch;
    final error = _error;
    final confirm = batch != null && batch.count > 0 && error == null;
    return PopScope(
      canPop: !_running,
      child: AlertDialog(
        scrollable: true,
        title: Text(_title),
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        content: SizedBox(
          width: 380,
          child: error != null
              ? Text(error)
              : batch == null
              ? const LinearProgressIndicator()
              : _running
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    LinearProgressIndicator(value: _processed / batch.count),
                    const SizedBox(height: 12),
                    Text('Обработано $_processed из ${batch.count}'),
                    if (_stop) const Text('Ждём ответ по текущему заданию…'),
                  ],
                )
              : _preview(batch),
        ),
        actions: [
          if (_running)
            TextButton(
              key: const Key('pulse_review_bulk_stop'),
              onPressed: _stop ? null : () => setState(() => _stop = true),
              child: const Text('Остановить'),
            )
          else ...[
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(
                error == null && (batch == null || confirm)
                    ? 'Отмена'
                    : 'Закрыть',
              ),
            ),
            if (confirm)
              FilledButton(
                key: const Key('pulse_review_bulk_confirm'),
                onPressed: () => _apply(batch),
                child: Text(
                  '${_accept ? "Принять" : "Завершить"} · ${batch.count}',
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _preview(PulseReviewBatch batch) {
    final tasks = pluralRu(batch.count, 'задание', 'задания', 'заданий');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (batch.count > 0)
          Text(
            _accept
                ? 'Вы возьмёте в работу $tasks со всех страниц очереди.'
                : 'Вы завершите $tasks со всех страниц очереди.',
          )
        else
          Text(
            _accept
                ? 'Все ожидающие задания уже разобраны.'
                : 'Завершить можно только свои задания без открытых проверок угроз.',
          ),
        if (batch.critical > 0) ...[
          const SizedBox(height: 8),
          Text(
            'Критических заданий (P0) — ${batch.critical}.',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ],
        if (batch.otherOperators > 0 || batch.unchecked > 0) ...[
          const SizedBox(height: 12),
          const Text(
            'Останутся в работе',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          if (batch.otherOperators > 0)
            Text('У коллег — ${batch.otherOperators}'),
          if (batch.unchecked > 0)
            Text('У вас с открытыми проверками угроз — ${batch.unchecked}'),
        ],
        if (batch.count > 0) ...[
          const SizedBox(height: 12),
          Text(
            _accept
                ? 'Новые задания останутся в очереди.'
                : 'Режим бота не изменится. Жильцам ничего не отправится.',
          ),
        ],
      ],
    );
  }
}
