/// Накопленные страницы одного запроса. Смещение считает серверные строки
/// до исключения повторов, а total и items учитывают локальную очередь.
class OffsetPage<T> {
  const OffsetPage()
    : items = const [],
      total = 0,
      nextOffset = 0,
      stalled = false,
      _localDelta = 0;

  const OffsetPage._(
    this.items,
    this.total,
    this.nextOffset,
    this.stalled,
    this._localDelta,
  );

  final List<T> items;
  final int total;
  final int nextOffset;
  final bool stalled;
  final int _localDelta;

  bool get incomplete => items.length < total;
  bool get canLoadMore => incomplete && !stalled;

  OffsetPage<T> merge(
    List<T> rows, {
    required int? serverTotal,
    required Object? Function(T) idOf,
    required bool reset,
    int localDelta = 0,
  }) {
    // Только первая страница содержит наложенные локальные изменения.
    final delta = reset ? localDelta : _localDelta;
    final offset = reset ? 0 : nextOffset;
    final consumed = reset ? rows.length - delta : rows.length;
    final next = offset + consumed;
    final result = <T>[if (!reset) ...items];
    final before = result.length;
    final seen = {for (final item in result) idOf(item)?.toString()};
    for (final row in rows) {
      // Без устойчивого ID два документа одного ЛС различить нельзя.
      final id = idOf(row)?.toString();
      if (id == null || id.isEmpty || id == '0' || seen.add(id)) {
        result.add(row);
      }
    }
    final count = serverTotal == null ? result.length : serverTotal + delta;
    final blocked =
        result.length < count &&
        (consumed <= 0 ||
            (!reset && result.length == before) ||
            next >= count - delta);
    return OffsetPage._(result, count, next, blocked, delta);
  }

  /// Вставка или удаление внутри уже загруженного окна по событию сервера.
  OffsetPage<T> patched(List<T> updated) {
    final change = updated.length - items.length;
    return OffsetPage._(
      updated,
      total + change,
      (nextOffset + change).clamp(0, 1 << 30),
      stalled,
      _localDelta,
    );
  }
}
