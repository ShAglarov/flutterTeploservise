/// Узел справочника ГИС. Код определяет место в дереве, UUID — выбор работы.
class HouseWorkNode {
  final String code;
  final String title;
  final String uuid;
  final bool isParent;
  final List<HouseWorkNode> children;

  HouseWorkNode._fromJson(Map<String, dynamic> row)
    : code = row['c'] as String,
      title = row['t'] as String,
      uuid = row['u'] as String,
      isParent = row['p'] == true,
      children = const [];

  HouseWorkNode._branch(HouseWorkNode node, Iterable<HouseWorkNode> children)
    : code = node.code,
      title = node.title,
      uuid = node.uuid,
      isParent = node.isParent,
      children = List.unmodifiable(children);

  String get _path => code.split('.').where((part) => part.isNotEmpty).join('.');
}

/// Общий справочник перечня, плана и фиксации работ дома.
class HouseWorkCatalog {
  final List<HouseWorkNode> roots;

  const HouseWorkCatalog.empty() : roots = const [];
  HouseWorkCatalog._(this.roots);

  factory HouseWorkCatalog.fromResponse(
    Object? data, {
    Set<String>? allowedUuids,
  }) {
    final rows = (data as Map<String, dynamic>)['items'] as List;
    final nodes = rows
        .cast<Map<String, dynamic>>()
        .map(HouseWorkNode._fromJson)
        .toList();

    // Раздел может прийти после работы. Порядок соседей берём из ответа.
    final sections = {
      for (final node in nodes)
        if (node.isParent && node._path.isNotEmpty) node._path: node,
    };
    final branches = <HouseWorkNode?, List<HouseWorkNode>>{};
    for (final node in nodes) {
      final path = node._path;
      final dot = path.lastIndexOf('.');
      final parent = dot < 0 ? null : sections[path.substring(0, dot)];
      (branches[parent] ??= []).add(node);
    }

    // План содержит только UUID работ. Сохраняем путь к каждой доступной
    // работе, но не открываем соседние работы по совпавшему разделу.
    Iterable<HouseWorkNode> build(HouseWorkNode? parent) sync* {
      for (final node in branches[parent] ?? const <HouseWorkNode>[]) {
        if (node.isParent) {
          final branch = HouseWorkNode._branch(node, build(node));
          if (allowedUuids == null || branch.children.isNotEmpty) yield branch;
        } else if (allowedUuids == null || allowedUuids.contains(node.uuid)) {
          yield node;
        }
      }
    }

    return HouseWorkCatalog._(List.unmodifiable(build(null)));
  }

  List<HouseWorkNode> search(String query) {
    final term = query.trim().toLowerCase();
    if (term.isEmpty) return roots;

    List<HouseWorkNode> filter(List<HouseWorkNode> nodes) {
      final matches = <HouseWorkNode>[];
      for (final node in nodes) {
        if (node.children.isNotEmpty) {
          final children = filter(node.children);
          if (children.isNotEmpty) {
            matches.add(HouseWorkNode._branch(node, children));
            continue;
          }
        }
        // По названию раздела показываем всё его доступное содержимое.
        if (node.title.toLowerCase().contains(term) ||
            node.code.toLowerCase().contains(term)) {
          matches.add(node);
        }
      }
      return matches;
    }

    return List.unmodifiable(filter(roots));
  }
}
