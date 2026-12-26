import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/gis_executor_service.dart';
import '../utils/app_theme.dart';
import '../utils/error_message_mapper.dart';
import '../widgets/ios_ui.dart';

/// Справочник исполнителей ГИС ЖКХ.
class GisExecutorsScreen extends ConsumerWidget {
  const GisExecutorsScreen({super.key});

  Color _secondaryTextColor(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark ? const Color(0xFFC7C7CC) : const Color(0xFF484850);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(gisExecutorsProvider);
    final hasItems = async.asData?.value.isNotEmpty == true;
    final cs = Theme.of(context).colorScheme;
    final secondaryColor = _secondaryTextColor(context);
    final accent = AppTheme.accent(context);
    final isNarrow = MediaQuery.sizeOf(context).width < 360;
    return Scaffold(
      appBar: AppBar(title: const Text('Исполнители ГИС ЖКХ')),
      floatingActionButton: hasItems
          ? FloatingActionButton.extended(
              onPressed: () => _edit(context, null),
              elevation: 0,
              hoverElevation: 0,
              highlightElevation: 0,
              disabledElevation: 0,
              focusElevation: 2,
              focusColor: Colors.white.withAlpha(64),
              icon: const Icon(Icons.person_add_rounded),
              label: const Text('Добавить'),
            )
          : null,
      body: SizedBox.expand(
        child: IosAdaptiveBody(
          maxWidth: 780,
          child: async.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: IosEmptyState(
                    icon: Icons.error_outline_rounded,
                    iconColor: AppTheme.red(context),
                    title: 'Не удалось загрузить',
                    subtitle: ErrorMessageMapper.map(e),
                    subtitleColor: secondaryColor,
                    action: FilledButton.icon(
                      onPressed: () => ref.invalidate(gisExecutorsProvider),
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('Повторить'),
                    ),
                  ),
                ),
              ),
            ),
            data: (list) => RefreshIndicator(
              onRefresh: () async => ref.refresh(gisExecutorsProvider.future),
              child: list.isEmpty
                  ? LayoutBuilder(
                      builder: (context, constraints) {
                        final short = constraints.maxHeight < 340;
                        final vPad = short ? 12.0 : 20.0;
                        const guidHint =
                            'Добавьте исполнителей — их идентификаторы (GUID) берутся в личном кабинете ГИС ЖКХ в разделе с пользователями организации.';
                        return SingleChildScrollView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: EdgeInsets.symmetric(
                            horizontal: isNarrow ? 12 : 16,
                            vertical: vPad,
                          ),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minHeight: (constraints.maxHeight - vPad * 2)
                                  .clamp(0.0, double.infinity),
                            ),
                            child: Center(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 420,
                                ),
                                child: IosGlassCard(
                                  padding: EdgeInsets.all(short ? 16 : 20),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.center,
                                        children: [
                                          IosSquircleIcon(
                                            icon: Icons.people_outline_rounded,
                                            color: accent,
                                            size: 44,
                                            iconSize: 22,
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Text(
                                              'Справочник пуст',
                                              style: TextStyle(
                                                color: cs.onSurface,
                                                fontSize: 18,
                                                fontWeight: FontWeight.w700,
                                                letterSpacing: -0.3,
                                                height: 1.24,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      SizedBox(height: short ? 10 : 12),
                                      Text(
                                        guidHint.replaceAll(' — ', '\u00A0— '),
                                        semanticsLabel: guidHint,
                                        textAlign: TextAlign.start,
                                        style: TextStyle(
                                          color: secondaryColor,
                                          fontSize: 14,
                                          height: 1.46,
                                        ),
                                      ),
                                      SizedBox(height: short ? 14 : 18),
                                      FilledButton.icon(
                                        onPressed: () => _edit(context, null),
                                        style: FilledButton.styleFrom(
                                          minimumSize: const Size(
                                            double.infinity,
                                            46,
                                          ),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 18,
                                            vertical: 12,
                                          ),
                                        ),
                                        icon: const Icon(
                                          Icons.person_add_rounded,
                                          size: 18,
                                        ),
                                        label: const Text('Добавить'),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
                      itemCount: list.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (ctx, i) => _tile(ctx, ref, list[i]),
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _tile(BuildContext context, WidgetRef ref, GisExecutor ex) {
    final cs = Theme.of(context).colorScheme;
    final accent = AppTheme.accent(context);
    final green = AppTheme.green(context);
    final orange = AppTheme.orange(context);
    final red = AppTheme.red(context);

    return Opacity(
      opacity: ex.isActive ? 1.0 : 0.65,
      child: IosGlassCard(
        tintColor: ex.isDefault ? green : null,
        onTap: () => _edit(context, ex),
        padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            IosSquircleIcon(
              icon: Icons.person_rounded,
              color: ex.isActive ? accent : Colors.blueGrey,
              size: 38,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        ex.fullName,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                          color: cs.onSurface,
                        ),
                      ),
                      if (ex.isDefault)
                        IosStatusPill(label: 'По умолчанию', color: green),
                    ],
                  ),
                  if ((ex.position ?? '').isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(ex.position!,
                        style: TextStyle(
                            fontSize: 12.5,
                            color: cs.onSurface.withAlpha(185))),
                  ],
                  if ((ex.roles ?? '').isNotEmpty)
                    Text(ex.roles!,
                        style: TextStyle(
                            fontSize: 11.5,
                            color: cs.onSurface.withAlpha(140))),
                  if ((ex.email ?? '').isNotEmpty)
                    Text(ex.email!,
                        style: TextStyle(
                            fontSize: 11.5,
                            color: cs.onSurface.withAlpha(155))),
                  const SizedBox(height: 3),
                  Text('ID: ${ex.gisGuid}',
                      style: TextStyle(
                          fontSize: 10.5,
                          fontFamily: 'monospace',
                          color: cs.onSurface.withAlpha(125))),
                  if (!ex.isActive) ...[
                    const SizedBox(height: 6),
                    IosStatusPill(label: 'Скрыт из выбора', color: orange),
                  ],
                ],
              ),
            ),
            PopupMenuButton<String>(
              icon: Icon(Icons.more_horiz_rounded,
                  color: cs.onSurface.withAlpha(150)),
              onSelected: (action) async {
                if (action == 'edit') {
                  _edit(context, ex);
                } else if (action == 'default') {
                  await _apply(
                      context,
                      ref,
                      () => ref
                          .read(gisExecutorServiceProvider)
                          .update(ex.id, {'is_default': true},
                              ifUnmodifiedSince: ex.version));
                } else if (action == 'toggle') {
                  await _apply(
                      context,
                      ref,
                      () => ref
                          .read(gisExecutorServiceProvider)
                          .update(ex.id, {'is_active': !ex.isActive},
                              ifUnmodifiedSince: ex.version));
                } else if (action == 'delete') {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (c) => AlertDialog(
                      title: const Text('Удалить исполнителя?'),
                      content: Text(
                        '«${ex.fullName}» исчезнет из справочника. Уже '
                        'выгруженные ответы не изменятся — в них уехал '
                        'идентификатор, а не ссылка на эту запись.\n\n'
                        'Если человек просто уволился, лучше «Скрыть из '
                        'выбора»: история останется читаемой.',
                        style: const TextStyle(fontSize: 13),
                      ),
                      actions: [
                        TextButton(
                            onPressed: () => Navigator.pop(c, false),
                            child: const Text('Отмена')),
                        FilledButton(
                          style: FilledButton.styleFrom(backgroundColor: red),
                          onPressed: () => Navigator.pop(c, true),
                          child: const Text('Удалить'),
                        ),
                      ],
                    ),
                  );
                  if (ok == true && context.mounted) {
                    await _apply(
                        context,
                        ref,
                        () => ref
                            .read(gisExecutorServiceProvider)
                            .delete(ex.id));
                  }
                }
              },
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'edit', child: Text('Изменить')),
                if (!ex.isDefault)
                  const PopupMenuItem(
                      value: 'default', child: Text('Сделать по умолчанию')),
                PopupMenuItem(
                    value: 'toggle',
                    child: Text(
                        ex.isActive ? 'Скрыть из выбора' : 'Вернуть в выбор')),
                const PopupMenuItem(value: 'delete', child: Text('Удалить')),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _apply(
    BuildContext context,
    WidgetRef ref,
    Future<void> Function() action,
  ) async {
    try {
      await action();
      ref.invalidate(gisExecutorsProvider);
    } on DioException catch (e) {
      if (context.mounted) {
        if (e.response?.statusCode == 409) ref.invalidate(gisExecutorsProvider);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(ErrorMessageMapper.map(e)),
          backgroundColor: AppTheme.red(context),
        ));
      }
    }
  }

  Future<void> _edit(BuildContext context, GisExecutor? existing) =>
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _ExecutorDialog(existing: existing),
      );
}

class _ExecutorDialog extends ConsumerStatefulWidget {
  const _ExecutorDialog({required this.existing});
  final GisExecutor? existing;

  @override
  ConsumerState<_ExecutorDialog> createState() => _ExecutorDialogState();
}

class _ExecutorDialogState extends ConsumerState<_ExecutorDialog> {
  static final _guidFormat = RegExp(
    r'^[0-9a-fA-F]{8}-(?:[0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}$',
  );
  final _form = GlobalKey<FormState>();
  final _scroll = ScrollController();
  late final name = TextEditingController(text: widget.existing?.fullName);
  late final guid = TextEditingController(text: widget.existing?.gisGuid);
  late final position = TextEditingController(text: widget.existing?.position);
  late final roles = TextEditingController(text: widget.existing?.roles);
  late final email = TextEditingController(text: widget.existing?.email);
  late final status = TextEditingController(
    text: widget.existing?.status ?? 'Зарегистрирован',
  );
  late bool isDefault = widget.existing?.isDefault ?? false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    for (final controller in [name, guid, position, roles, email, status]) {
      controller.dispose();
    }
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!_form.currentState!.validate()) {
      setState(() => _error = null);
      _scroll.jumpTo(0);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    final existing = widget.existing;
    final executor = GisExecutor(
      id: existing?.id ?? 0,
      gisGuid: guid.text.trim(),
      fullName: name.text.trim(),
      position: position.text.trim(),
      roles: roles.text.trim(),
      email: email.text.trim(),
      status: status.text.trim(),
      isDefault: isDefault,
      isActive: existing?.isActive ?? true,
    );
    try {
      final service = ref.read(gisExecutorServiceProvider);
      if (existing == null) {
        await service.create(executor);
      } else {
        await service.update(
          existing.id,
          executor.toJson(),
          ifUnmodifiedSince: existing.version,
        );
      }
    } catch (e) {
      if (!mounted) return;
      if (e is DioException && e.response?.statusCode == 409) {
        ref.invalidate(gisExecutorsProvider);
      }
      setState(() {
        _saving = false;
        _error = ErrorMessageMapper.map(e);
      });
      _scroll.jumpTo(0);
      return;
    }
    if (!mounted) return;
    ref.invalidate(gisExecutorsProvider);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AlertDialog(
      title: Text(
        widget.existing == null ? 'Новый исполнитель' : 'Исполнитель',
      ),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          controller: _scroll,
          child: AbsorbPointer(
            absorbing: _saving,
            child: Form(
              key: _form,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        _error!,
                        style: TextStyle(color: AppTheme.red(context)),
                      ),
                    ),
                  TextFormField(
                    controller: name,
                    validator: (value) =>
                        (value ?? '').trim().isEmpty ? 'Укажите ФИО' : null,
                    decoration: const InputDecoration(
                      labelText: 'ФИО *',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: guid,
                    validator: (value) =>
                        _guidFormat.hasMatch((value ?? '').trim())
                        ? null
                        : 'Укажите GUID из ГИС ЖКХ (36 символов)',
                    decoration: const InputDecoration(
                      labelText: 'Идентификатор в ГИС ЖКХ *',
                      errorMaxLines: 3,
                      hintText: '6309ddc8-558c-42f7-ae66-bd62aa47a321',
                      helperText:
                          'GUID из личного кабинета портала, 36 символов',
                      helperMaxLines: 2,
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: position,
                    decoration: const InputDecoration(
                      labelText: 'Должность',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: roles,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Роли в ГИС ЖКХ',
                      hintText:
                          'Администратор организации, Уполномоченный '
                          'специалист организации',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: email,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'Адрес электронной почты',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: status,
                    decoration: const InputDecoration(
                      labelText: 'Статус',
                      hintText: 'Зарегистрирован',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 4),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: isDefault,
                    onChanged: (v) => setState(() => isDefault = v),
                    title: const Text(
                      'Подставлять в новые обращения',
                      style: TextStyle(fontSize: 13.5),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Отмена'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Сохранение…' : 'Сохранить'),
        ),
      ],
    ),
  );
}
