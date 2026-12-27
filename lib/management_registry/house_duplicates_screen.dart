import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../models/permission_key.dart';
import '../providers/connectivity_provider.dart';
import '../services/permission_service.dart';
import '../widgets/ios_ui.dart';
import 'house_merge_dialog.dart';
import 'map_navigation.dart';
import 'map_registry.dart';
import 'registry_service.dart';

final _numbers = NumberFormat.decimalPattern('ru_RU')
  ..maximumFractionDigits = 6;
String _text(Object? value) => value?.toString().trim() ?? '';
String _normalize(String value) => value
    .toLowerCase()
    .replaceAll('ё', 'е')
    .replaceAll(RegExp(r'[^а-яa-z0-9]+'), ' ')
    .trim();

enum _Status {
  review('Проверить изменения', Icons.update_rounded, 'Проверить данные'),
  candidate(
    'Возможные дубли',
    Icons.compare_arrows_rounded,
    'Сравнить карточки',
  ),
  linked('Связаны', Icons.link_rounded, 'Выбрать данные'),
  blocked('Объединение недоступно', Icons.block_rounded, null),
  merged('Объединены', Icons.check_circle_outline, 'Изменить выбор'),
  dismissed('Разные дома', Icons.call_split_rounded, null);

  const _Status(this.label, this.icon, this.action);
  final String label;
  final IconData icon;
  final String? action;
}

class _Pair {
  _Pair(this.row)
    : status = _Status.values.byName(row['status'] as String),
      cards = (row['cards'] as List).cast<RegistryData>() {
    if (cards.length != 2 || first == second || first <= 0 || second <= 0) {
      throw const FormatException();
    }
  }

  final RegistryData row;
  final List<RegistryData> cards;
  final _Status status;
  int get first => cards.first['id'] as int;
  int get second => cards.last['id'] as int;
  bool get local => row['local_only'] == true;
  bool get classify =>
      local &&
      _text(row['token']).isNotEmpty &&
      const {
        _Status.candidate,
        _Status.blocked,
        _Status.dismissed,
      }.contains(status);
  late final String search = _normalize(
    [
      for (final card in cards)
        for (final key in ['name', 'gis_number', 'cadastre', 'company'])
          _text(card[key]),
    ].join(' '),
  );
}

class HouseDuplicatesScreen extends ConsumerWidget {
  const HouseDuplicatesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rights = ref.watch(permissionStateProvider);
    final offline = ref.watch(isOfflineProvider);
    if (!readsRegistryMap(rights) || offline) {
      return Scaffold(
        appBar: AppBar(title: const Text('Дубли домов')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              offline
                  ? 'Нет связи с сервером. Загрузим список при подключении.'
                  : 'Нужны права на просмотр домов и управляющих компаний.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }
    // Discard the old list, filters and active query on any account change.
    final service = ref.watch(registryServiceProvider);
    return _Directory(
      key: ObjectKey(service),
      service: service,
      canEdit: rights.hasPermission(PermissionKey.savedLocationUpdate),
    );
  }
}

class _Directory extends ConsumerStatefulWidget {
  const _Directory({super.key, required this.service, required this.canEdit});
  final RegistryService service;
  final bool canEdit;

  @override
  ConsumerState<_Directory> createState() => _DirectoryState();
}

class _DirectoryState extends ConsumerState<_Directory> {
  final search = TextEditingController();
  final scroll = ScrollController();
  List<_Pair> pairs = [];
  int scanned = 0;
  _Status? status;
  bool loading = false;
  bool editing = false;
  String? failure;
  String? outcome;

  bool get active =>
      mounted &&
      identical(widget.service, ref.read(registryServiceProvider)) &&
      readsRegistryMap(ref.read(permissionStateProvider)) &&
      !ref.read(isOfflineProvider);

  bool get mayEdit =>
      active &&
      ref
          .read(permissionStateProvider)
          .hasPermission(PermissionKey.savedLocationUpdate);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    search.dispose();
    scroll.dispose();
    super.dispose();
  }

  Future<void> _load({String? message}) async {
    if (!active || loading) return;
    setState(() {
      loading = true;
      failure = null;
      outcome = message;
    });
    try {
      final result = await widget.service.houseDuplicates();
      if (!active) return;
      final rows = (result['items'] as List)
          .cast<RegistryData>()
          .map(_Pair.new)
          .toList();
      // Keep the server's ordering within each status.
      pairs = [
        for (final s in _Status.values) ...rows.where((p) => p.status == s),
      ];
      scanned = result['scanned'] as int;
    } catch (e) {
      if (!active) return;
      failure = e is DioException && e.response?.statusCode == 403
          ? 'Нет доступа к проверке дублей в этой организации.'
          : 'Не удалось загрузить список домов. Проверьте соединение и повторите попытку.';
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<bool> _confirm(_Pair pair, bool dismiss) async {
    final service = widget.service;
    return await showDialog<bool>(
          context: context,
          builder: (context) => Consumer(
            builder: (_, ref, _) {
              final rights = ref.watch(permissionStateProvider);
              if (!mounted ||
                  !identical(service, ref.watch(registryServiceProvider)) ||
                  !readsRegistryMap(rights) ||
                  !rights.hasPermission(PermissionKey.savedLocationUpdate) ||
                  ref.watch(isOfflineProvider)) {
                return AlertDialog(
                  content: const Text(
                    'Проверьте подключение, организацию и свои права.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Закрыть'),
                    ),
                  ],
                );
              }
              return AlertDialog(
                insetPadding: const EdgeInsets.all(14),
                title: Text(
                  dismiss ? 'Это разные дома?' : 'Вернуть пару на проверку?',
                ),
                content: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final card in pair.cards) ...[
                        Text(_text(card['name'])),
                        if (_text(card['gis_number']).isNotEmpty)
                          Text('ГИС № ${card['gis_number']}'),
                        const SizedBox(height: 12),
                      ],
                      Text(
                        dismiss
                            ? 'Пара перейдёт в «Разные дома». Обе карточки сохранятся. Вы сможете вернуть пару на проверку.'
                            : 'Обе карточки останутся без изменений. Вы снова сможете проверить эту пару.',
                      ),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Отмена'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: Text(dismiss ? 'Да, разные дома' : 'Вернуть'),
                  ),
                ],
              );
            },
          ),
        ) ==
        true;
  }

  Future<void> _act(_Pair pair, {bool classify = false}) async {
    if (loading || editing || !mayEdit || !pairs.contains(pair)) return;
    if (classify ? !pair.classify : pair.status.action == null) return;
    setState(() => editing = true);
    String? message;
    try {
      if (classify) {
        final dismiss = pair.status != _Status.dismissed;
        if (!await _confirm(pair, dismiss) || !mayEdit) return;
        await widget.service.classifyHouseDuplicate(
          pair.first,
          pair.second,
          token: pair.row['token'] as String,
          dismiss: dismiss,
        );
        message = dismiss
            ? 'Пара перенесена в «Разные дома»'
            : 'Пара возвращена на проверку';
      } else {
        final saved = await showHouseMergeDialog(
          context,
          pair.first,
          peerId: pair.local ? pair.second : null,
        );
        if (saved) message = 'Данные дома обновлены';
      }
    } catch (e) {
      message = switch (e is DioException ? e.response?.statusCode : null) {
        409 => 'Карточки изменились. Проверьте обновлённую пару.',
        403 => 'У вас больше нет прав на изменение карточек.',
        _ => 'Не удалось подтвердить результат. Проверьте статус пары.',
      };
    } finally {
      if (mounted && active) {
        setState(() => editing = false);
        if (message != null) await _load(message: message);
      }
    }
  }

  void _filter(_Status? next, {bool clear = false}) {
    if (scroll.hasClients) scroll.jumpTo(0);
    setState(() {
      status = next;
      outcome = null;
      if (clear) search.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final terms = _normalize(search.text).split(' ');
    final found = search.text.trim().isEmpty
        ? pairs
        : pairs.where((p) => terms.every(p.search.contains)).toList();
    final selected = status == null
        ? found
        : found.where((p) => p.status == status).toList();
    final canOpen = ref.watch(registryMapTargetProvider).show != null;
    final canEdit = widget.canEdit && !editing && !loading;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Дубли домов'),
        actions: [
          IconButton(
            tooltip: 'Обновить список',
            onPressed: editing || loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: IosAdaptiveBody(
        maxWidth: 980,
        child: SafeArea(
          top: false,
          child: CustomScrollView(
            controller: scroll,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              if (loading || failure != null)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (loading)
                            const CircularProgressIndicator.adaptive()
                          else
                            Icon(
                              Icons.cloud_off_outlined,
                              size: 36,
                              color: colors.onSurfaceVariant,
                            ),
                          const SizedBox(height: 14),
                          Text(
                            failure ??
                                'Сравниваем многоквартирные дома вашей организации',
                            textAlign: TextAlign.center,
                          ),
                          if (!loading)
                            TextButton(
                              onPressed: _load,
                              child: const Text('Повторить'),
                            ),
                        ],
                      ),
                    ),
                  ),
                )
              else ...[
                SliverToBoxAdapter(child: _toolbar(found)),
                if (selected.isEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        children: [
                          Icon(
                            pairs.isEmpty
                                ? Icons.done_all_rounded
                                : Icons.search_off_rounded,
                            size: 38,
                            color: colors.onSurfaceVariant,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            pairs.isEmpty
                                ? scanned == 0
                                      ? 'В организации пока нет многоквартирных домов'
                                      : 'Похожих пар домов не найдено'
                                : 'Нет пар по этим условиям',
                            textAlign: TextAlign.center,
                          ),
                          if (pairs.isNotEmpty)
                            TextButton(
                              onPressed: () => _filter(null, clear: true),
                              child: const Text('Сбросить фильтры'),
                            ),
                        ],
                      ),
                    ),
                  )
                else
                  SliverList.builder(
                    itemCount: selected.length,
                    itemBuilder: (_, i) {
                      final pair = selected[i];
                      return _Comparison(
                        pair: pair,
                        onOpen: canOpen
                            ? (id) => openRegistryLocation(context, ref, id)
                            : null,
                        edit: canEdit && pair.status.action != null
                            ? () => _act(pair)
                            : null,
                        classify: canEdit && pair.classify
                            ? () => _act(pair, classify: true)
                            : null,
                      );
                    },
                  ),
                const SliverToBoxAdapter(child: SizedBox(height: 20)),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _toolbar(List<_Pair> found) {
    final theme = Theme.of(context);
    final field = TextField(
      controller: search,
      onChanged: (_) => setState(() => outcome = null),
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        isDense: true,
        prefixIcon: const Icon(Icons.search_rounded),
        hintText: 'Адрес, № ГИС или УК',
        border: const OutlineInputBorder(),
        suffixIcon: search.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Очистить поиск',
                icon: const Icon(Icons.close),
                onPressed: () => _filter(status, clear: true),
              ),
      ),
    );
    final filter = DropdownButtonFormField<String>(
      key: ValueKey(status),
      initialValue: status?.name ?? 'all',
      isExpanded: true,
      decoration: const InputDecoration(
        isDense: true,
        border: OutlineInputBorder(),
        labelText: 'Статус пары',
      ),
      items: [
        DropdownMenuItem(
          value: 'all',
          child: Text('Все пары · ${found.length}'),
        ),
        for (final s in _Status.values)
          DropdownMenuItem(
            value: s.name,
            child: Text(
              '${s.label} · ${found.where((p) => p.status == s).length}',
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: (v) =>
          _filter(v == null || v == 'all' ? null : _Status.values.byName(v)),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Проверено МКД · ${_numbers.format(scanned)}',
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 3),
          Text(
            'Сравниваем многоквартирные дома вашей организации',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (!widget.canEdit)
            const Text(
              'Только просмотр. Для изменений нужны права на редактирование домов.',
            ),
          if (outcome != null)
            Semantics(
              liveRegion: true,
              child: Row(
                children: [
                  Expanded(
                    child: Text(outcome!, style: theme.textTheme.titleSmall),
                  ),
                  IconButton(
                    tooltip: 'Скрыть сообщение',
                    onPressed: () => setState(() => outcome = null),
                    icon: const Icon(Icons.close, size: 18),
                  ),
                ],
              ),
            ),
          if (pairs.isNotEmpty) ...[
            const SizedBox(height: 14),
            LayoutBuilder(
              builder: (_, box) {
                if (box.maxWidth < 565 ||
                    MediaQuery.textScalerOf(context).scale(14) > 18) {
                  return Column(
                    children: [field, const SizedBox(height: 12), filter],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: field),
                    const SizedBox(width: 12),
                    SizedBox(width: 275, child: filter),
                  ],
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _Comparison extends StatelessWidget {
  const _Comparison({
    required this.pair,
    this.onOpen,
    this.edit,
    this.classify,
  });
  final _Pair pair;
  final ValueChanged<int>? onOpen;
  final VoidCallback? edit, classify;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final row = pair.row;
    final status = pair.status;
    final tone = switch (status) {
      _Status.blocked || _Status.review => colors.error,
      _Status.dismissed => colors.onSurfaceVariant,
      _Status.merged => colors.tertiary,
      _ => colors.primary,
    };
    final reason = _text(row['reason']);
    final warning = _text(row['warning']);
    final area = row['area'];
    final details = [
      if (area is num && row['primary_id'] != null)
        'Выбрано · ${_numbers.format(area)} м²',
      if (row['differences'] is int && row['differences'] > 0)
        'Различий в данных · ${row['differences']}',
    ].join('   •   ');
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(status.icon, size: 19, color: tone),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    status.label,
                    style: theme.textTheme.titleSmall?.copyWith(color: tone),
                  ),
                ),
              ],
            ),
            if (reason.isNotEmpty) ...[const SizedBox(height: 5), Text(reason)],
            const SizedBox(height: 10),
            LayoutBuilder(
              builder: (_, box) {
                final first = _source(context, pair.cards.first);
                final second = _source(context, pair.cards.last);
                if (box.maxWidth < 540 ||
                    MediaQuery.textScalerOf(context).scale(14) > 18) {
                  return Column(
                    children: [first, const Divider(height: 16), second],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: first),
                    const SizedBox(width: 16),
                    Expanded(child: second),
                  ],
                );
              },
            ),
            if (details.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(details),
            ],
            if (warning.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                warning,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.error,
                ),
              ),
            ],
            if (edit != null || classify != null) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                children: [
                  if (edit != null)
                    FilledButton.tonal(
                      onPressed: edit,
                      child: Text(status.action!),
                    ),
                  if (classify != null)
                    TextButton(
                      onPressed: classify,
                      child: Text(
                        status == _Status.dismissed
                            ? 'Вернуть на проверку'
                            : 'Разные дома',
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _source(BuildContext context, RegistryData card) {
    final theme = Theme.of(context);
    final number = _text(card['gis_number']);
    final area = card['area'];
    final company = _text(card['company']);
    final cadastre = _text(card['cadastre']);
    final id = card['id'] as int;
    final meta = [
      if (number.isNotEmpty) 'ГИС № $number',
      if (area is num) '${_numbers.format(area)} м²',
    ];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (id == pair.row['primary_id'])
                Text(
                  'Основная карточка',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.primary,
                  ),
                ),
              Text(_text(card['name']), style: theme.textTheme.titleSmall),
              if (meta.isNotEmpty)
                Text(meta.join(' · '), style: theme.textTheme.bodySmall),
              if (cadastre.isNotEmpty)
                Text('Кадастр · $cadastre', style: theme.textTheme.bodySmall),
              if (company.isNotEmpty)
                Text(company, style: theme.textTheme.bodySmall),
            ],
          ),
        ),
        if (onOpen != null)
          IconButton(
            tooltip: 'Открыть на карте',
            onPressed: () => onOpen!(id),
            icon: const Icon(Icons.map_outlined, size: 20),
          ),
      ],
    );
  }
}
