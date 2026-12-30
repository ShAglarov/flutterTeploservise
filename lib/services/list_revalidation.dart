import 'package:dio/dio.dart';

import '../utils/app_logger.dart';

/// Одноразовая подписка одного владельца на один GET. Отдельный экземпляр
/// на каждый запрос изолирует даже два экрана с одинаковыми фильтрами.
/// Отменяется при следующей загрузке, применении события или закрытии.
class ListRevalidation {
  static const _key = 'pulse_list_revalidation';

  Options options([Options? base]) =>
      (base ?? Options()).copyWith(extra: {...?base?.extra, _key: this});

  static ListRevalidation? of(RequestOptions options) =>
      options.extra[_key] as ListRevalidation?;

  bool _cancelled = false;
  bool get cancelled => _cancelled;
  bool get waiting => _current != null;

  /// Разница между видимым и серверным числом строк первой страницы.
  int localDelta = 0;

  bool Function()? _current;
  void Function(Response<dynamic>)? _listener;
  Response<dynamic>? _fresh;

  /// Интерсептор регистрирует проверку снимка до отправки фонового GET.
  void start(bool Function() current) {
    if (!_cancelled) _current = current;
  }

  /// Экран может сначала ждать данные другого справочника. До listen
  /// буферизуем только один ответ и снова проверяем контекст при выдаче.
  void publish(Response<dynamic> response) {
    if (_cancelled || _current == null) return;
    _fresh = response;
    _deliver();
  }

  void listen(void Function(Response<dynamic>) onFresh) {
    if (_cancelled || _current == null) return;
    _listener = onFresh;
    _deliver();
  }

  void apply(
    Response<dynamic> initial,
    void Function(Response<dynamic>) accept,
  ) {
    accept(initial);
    listen(accept);
  }

  void _deliver() {
    final response = _fresh;
    final listener = _listener;
    if (response == null || listener == null) return;
    try {
      if (_current!()) listener(response);
    } catch (error) {
      // Ошибка разбора обновления не отменяет первый показ и успешный HTTP.
      logDebug('Не удалось применить обновление списка: $error');
    } finally {
      cancel();
    }
  }

  void cancel() {
    _cancelled = true;
    _current = null;
    _listener = null;
    _fresh = null;
  }
}
