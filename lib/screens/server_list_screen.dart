import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import '../services/server_manager.dart';
import '../utils/app_theme.dart';
import '../widgets/cashier_financial_guard.dart';
import '../widgets/ios_ui.dart';
import 'add_server_screen.dart';

class ServerPickerSheet extends StatelessWidget {
  const ServerPickerSheet({super.key});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      // Заголовку и действию внизу нужно место даже в альбомном окне.
      final h = constraints.maxHeight;
      Widget panel(ScrollController? controller) => ClipRRect(
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppTheme.sheetCornerRadius),
        ),
        child: ServerListScreen(scrollController: controller),
      );
      if (h < 450) {
        return FractionallySizedBox(heightFactor: 0.98, child: panel(null));
      }
      return DraggableScrollableSheet(
        initialChildSize: (410 / h).clamp(0.55, 0.9),
        minChildSize: (310 / h).clamp(0.35, 0.9),
        maxChildSize: 0.9,
        expand: false,
        builder: (_, controller) => panel(controller),
      );
    });
  }
}

class ServerListScreen extends ConsumerWidget {
  final ScrollController? scrollController;

  const ServerListScreen({super.key, this.scrollController});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final serverState =
        ref.watch(serverStateProvider).value ?? ref.read(serverManagerProvider).state;
    final servers = serverState.servers;
    final activeId = serverState.activeServer?.id;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final secondaryText =
        isDark ? const Color(0xFFD1D1D6) : const Color(0xFF3A3A44);
    final shortHeight = MediaQuery.sizeOf(context).height < 450;
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 16;
    final headerSubtitle = shortHeight
        ? null
        : servers.isEmpty
        ? 'Добавьте сервер организации'
        : 'Выберите сервер или откройте меню действий справа';

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: Column(
          children: [
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(
                  child: Container(
                    margin: const EdgeInsets.only(top: 10, bottom: 6),
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: onSurface.withAlpha(75),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 12, 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      IosSquircleIcon(
                        icon: Icons.dns_rounded,
                        color: AppTheme.accent(context),
                        size: 36,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Выбор сервера',
                              maxLines: largeText ? 2 : 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: onSurface,
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.25,
                              ),
                            ),
                            if (headerSubtitle != null) ...[
                              const SizedBox(height: 2),
                              Text(
                                headerSubtitle,
                                maxLines: largeText ? 3 : 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: secondaryText,
                                  fontSize: 12.5,
                                  height: 1.3,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 4),
                      IosCircleIconButton(
                        icon: Icons.close_rounded,
                        tooltip: 'Закрыть',
                        size: 36,
                        iconSize: 18,
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                ),
                Divider(
                  height: 0.75,
                  thickness: 0.75,
                  color: AppTheme.glassBorder(context),
                ),
              ],
            ),

            // Server list or empty state
            Expanded(
              child: servers.isEmpty
                  ? SingleChildScrollView(
                      controller: scrollController,
                      child: IosEmptyState(
                        icon: Icons.dns_rounded,
                        iconColor: AppTheme.accent(context),
                        title: 'Нет сохранённых серверов',
                        subtitle:
                            'Добавьте сервер теплоснабжающей организации для начала работы',
                      ),
                    )
                  : ListView.builder(
                      controller: scrollController,
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      itemCount: servers.length,
                      itemBuilder: (context, index) {
                        final server = servers[index];
                        final isActive = server.id == activeId;
                        return _ServerTile(
                          server: server,
                          isActive: isActive,
                          onTap: () async {
                            if (!isActive) {
                              final allowed = await CashierFinancialGuard
                                  .confirmOrganizationSwitch(context, ref);
                              if (!allowed || !context.mounted) return;
                            }
                            try {
                              await ref.read(serverManagerProvider).selectServer(server.id);
                              if (context.mounted) Navigator.pop(context);
                            } on ServerStorageException {
                              if (context.mounted) _storageError(context);
                            }
                          },
                          onDelete: () => _confirmDelete(context, ref, server),
                          onEdit: () => _openEditServer(context, server),
                        );
                      },
                    ),
            ),

            // Add button
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minWidth: double.infinity,
                  minHeight: 50,
                ),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(double.infinity, 50),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                  ),
                  onPressed: () => _openAddServer(context),
                  icon: const Icon(Icons.add_circle_rounded, size: 20),
                  label: const Text('Добавить сервер'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openAddServer(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AddServerScreen()),
    );
  }

  void _openEditServer(BuildContext context, ServerEntry server) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AddServerScreen(editingServer: server),
      ),
    );
  }

  void _confirmDelete(BuildContext context, WidgetRef ref, ServerEntry server) {
    showDialog(
      context: context,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        final cs = theme.colorScheme;
        final isDark = theme.brightness == Brightness.dark;
        final secondaryText =
            isDark ? const Color(0xFFD1D1D6) : const Color(0xFF3A3A44);
        final deleteRed =
            isDark ? AppTheme.red(ctx) : const Color(0xFFD32F2F);
        return AlertDialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 16,
          ),
          titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
          contentPadding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
          actionsPadding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
          actionsAlignment: MainAxisAlignment.end,
          actionsOverflowAlignment: OverflowBarAlignment.end,
          actionsOverflowButtonSpacing: 10,
          title: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              IosSquircleIcon(
                icon: Icons.delete_outline_rounded,
                color: deleteRed,
                size: 36,
                iconSize: 19,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Удалить сервер?',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    height: 1.25,
                    color: cs.onSurface,
                  ),
                ),
              ),
            ],
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.white.withAlpha(14)
                          : Colors.black.withAlpha(8),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isDark
                            ? Colors.white.withAlpha(24)
                            : Colors.black.withAlpha(18),
                      ),
                    ),
                    child: Text(
                      server.name,
                      softWrap: true,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        height: 1.3,
                        color: cs.onSurface,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Сервер будет удалён из списка.',
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.4,
                      color: secondaryText,
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(96, 44),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
              ),
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Отмена'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: deleteRed,
                foregroundColor: Colors.white,
                minimumSize: const Size(104, 44),
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 10,
                ),
              ),
              onPressed: () async {
                try {
                  await ref.read(serverManagerProvider).deleteServer(server.id);
                  if (ctx.mounted) Navigator.pop(ctx);
                } on ServerStorageException {
                  if (ctx.mounted) _storageError(ctx);
                }
              },
              child: const Text('Удалить'),
            ),
          ],
        );
      },
    );
  }
}

void _storageError(BuildContext context) {
  showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      content: const Text(ServerStorageException.message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Закрыть')),
      ],
    ),
  );
}

class _ServerTile extends StatelessWidget {
  final ServerEntry server;
  final bool isActive;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  final VoidCallback onEdit;

  const _ServerTile({
    required this.server,
    required this.isActive,
    required this.onTap,
    required this.onDelete,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final colorScheme = theme.colorScheme;
    final accent = AppTheme.accent(context);
    final green = AppTheme.green(context);
    final activeGreen =
        isDark ? const Color(0xFF4CD964) : const Color(0xFF147A38);
    final secondaryText =
        isDark ? const Color(0xFFD1D1D6) : const Color(0xFF3A3A44);
    final menuIconColor =
        isDark ? const Color(0xFFE5E5EA) : const Color(0xFF2C2C34);

    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < 440;
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppTheme.cardCornerRadius),
            child: Slidable(
              key: ValueKey(server.id),
              endActionPane: ActionPane(
                motion: const BehindMotion(),
                extentRatio: 0.48,
                children: [
                  CustomSlidableAction(
                    onPressed: (_) => onEdit(),
                    backgroundColor: AppTheme.orange(context),
                    foregroundColor: Colors.white,
                    child: const Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.edit_rounded, size: 21),
                        SizedBox(height: 3),
                        Text('Изменить', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                  CustomSlidableAction(
                    onPressed: (_) => onDelete(),
                    backgroundColor: AppTheme.red(context),
                    foregroundColor: Colors.white,
                    child: const Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.delete_rounded, size: 21),
                        SizedBox(height: 3),
                        Text('Удалить', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ],
              ),
              child: IosGlassCard(
                tintColor: isActive ? green : null,
                onTap: onTap,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                child: Row(
                  children: [
                    if (!narrow) ...[
                      IosSquircleIcon(
                        icon: Icons.dns_rounded,
                        color: isActive ? green : accent,
                        size: 38,
                      ),
                      const SizedBox(width: 13),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            server.name,
                            style: TextStyle(
                              color: colorScheme.onSurface,
                              fontSize: 15.5,
                              fontWeight: FontWeight.w600,
                              letterSpacing: -0.2,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            server.displayURL,
                            softWrap: true,
                            style: TextStyle(
                              color: secondaryText,
                              fontSize: 13,
                              height: 1.3,
                            ),
                          ),
                          if (isActive && narrow) ...[
                            const SizedBox(height: 6),
                            IosStatusPill(
                              label: 'Активен',
                              color: activeGreen,
                              showDot: true,
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (isActive && !narrow) ...[
                      const SizedBox(width: 8),
                      IosStatusPill(
                        label: 'Активен',
                        color: activeGreen,
                        showDot: true,
                      ),
                    ],
                    const SizedBox(width: 6),
                    IosCirclePopupMenuButton<String>(
                      key: ValueKey('server_actions_${server.id}'),
                      icon: Icons.more_horiz_rounded,
                      tooltip: 'Действия с сервером',
                      iconColor: menuIconColor,
                      size: 44,
                      iconSize: 20,
                      onSelected: (action) {
                        if (action == 'edit') onEdit();
                        if (action == 'delete') onDelete();
                      },
                      itemBuilder: (ctx) {
                        final itemDark = Theme.of(ctx).brightness == Brightness.dark;
                        final editColor = itemDark
                            ? AppTheme.orange(ctx)
                            : const Color(0xFFB85D00);
                        final deleteColor = itemDark
                            ? const Color(0xFFFF6961)
                            : const Color(0xFFC62828);
                        return [
                          PopupMenuItem(
                            value: 'edit',
                            child: Row(
                              children: [
                                Icon(Icons.edit_rounded, size: 18, color: editColor),
                                const SizedBox(width: 10),
                                Flexible(
                                  child: Text(
                                    'Изменить',
                                    softWrap: true,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w500,
                                      color: Theme.of(ctx).colorScheme.onSurface,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          PopupMenuItem(
                            value: 'delete',
                            child: Row(
                              children: [
                                Icon(
                                  Icons.delete_outline_rounded,
                                  size: 18,
                                  color: deleteColor,
                                ),
                                const SizedBox(width: 10),
                                Flexible(
                                  child: Text(
                                    'Удалить',
                                    softWrap: true,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w500,
                                      color: deleteColor,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ];
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
