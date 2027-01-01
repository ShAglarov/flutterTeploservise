import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/offline_identity.dart';

/// Только этапы и монотонные интервалы текущего владельца. Не собирает
/// запросы, их параметры, содержимое ответов, ошибки и данные платежей.
final accessTimingsProvider = Provider<AccessTimings>((ref) {
  ref.watch(offlineIdentityProvider);
  return AccessTimings();
});

enum AccessStep {
  access('Проверка доступа'),
  repeated('Повторная сверка'),
  permissions('Права'),
  profile('Профиль'),
  request('Запрос'),
  initialRead('Чтение сохранённых прав'),
  store('Сохранение прав'),
  previous('Ожидание предыдущей записи'),
  settings('Настройки'),
  vault('Защищённое хранилище'),
  function('Режим организации'),
  cache('Кэш профиля'),
  owner('Владелец базы'),
  accepted('Подтверждено'),
  deferred('Отложено'),
  expired('Истекло время');

  const AccessStep(this.title);
  final String title;
}

class AccessTimings {
  final _recent = <AccessMeasurement>[];
  int _number = 0;

  AccessMeasurement start(AccessStep kind) {
    final entry = AccessMeasurement._(++_number, kind);
    _recent.insert(0, entry);
    if (_recent.length > 18) _recent.removeLast();
    return entry;
  }

  bool get hadDelay => _recent.any((r) => r.elapsed >= 1500);
  List<String> snapshot() =>
      _recent.map((r) => r._describe()).toList(growable: false);
}

class AccessMeasurement {
  AccessMeasurement._(this.number, this.kind);

  final int number;
  final AccessStep kind;
  final _watch = Stopwatch()..start();
  final _marks = <(AccessStep, int)>[];
  int get elapsed => _watch.elapsedMilliseconds;

  /// Название законченного этапа и время от старта проверки. Параллельные
  /// записи кэша и хранилища могут завершиться в любом порядке.
  void mark(AccessStep step) => _marks.add((step, elapsed));

  void finish([AccessStep? step]) {
    _watch.stop();
    if (step != null) mark(step);
  }

  String _describe() {
    final state = _watch.isRunning ? ' · идёт' : '';
    final marks = _marks.map((m) => '${m.$1.title} ${m.$2}').join(' · ');
    return '#$number ${kind.title} · $elapsed мс$state${marks.isEmpty ? '' : '\n$marks'}';
  }
}
